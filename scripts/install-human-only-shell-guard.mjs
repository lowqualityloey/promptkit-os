#!/usr/bin/env node
// PromptKit OS opt-in Claude Code host adapter for the human-only shell guard
// (issue #883). It manages exactly one PreToolUse Bash hook in a project
// settings file. Nothing invokes it by default.

import { existsSync, lstatSync, mkdirSync, readFileSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const MODULE_MARKER = 'check-human-only-shell-guard.mjs';
const DEFAULT_SETTINGS = path.join('.claude', 'settings.json');
const GUARD_COMMAND = 'if [ -n "$CLAUDE_PROJECT_DIR" ]; then pk_root="$CLAUDE_PROJECT_DIR"; else pk_root="$(pwd)"; fi; pk_guard="$pk_root/.promptkit/scripts/check-human-only-shell-guard.mjs"; if [ ! -f "$pk_guard" ]; then pk_guard="$pk_root/scripts/check-human-only-shell-guard.mjs"; fi; if ! command -v node >/dev/null 2>&1; then printf "%s\\n" "PromptKit human-only shell guard: Node.js is unavailable in the hook environment, so ordinary Bash calls are blocked. Restore node on PATH and run the installer with --remove; if node cannot be restored, remove the guard entry manually from .claude/settings.json." >&2; exit 2; fi; node "$pk_guard" --root "$pk_root" || exit 2';
const CANONICAL_ENTRY = {
  matcher: 'Bash',
  hooks: [{ type: 'command', command: GUARD_COMMAND }],
};

class InstallerError extends Error {}

function emit(status, detail) {
  process.stdout.write('human-only-shell-guard-install|' + status + (detail ? '|' + detail : '') + '\n');
}

function fail(message) {
  const text = String(message || 'unknown error').replace(/\s+/g, ' ').trim();
  process.stderr.write('PROMPTKIT HUMAN-ONLY SHELL GUARD INSTALLER ERROR\n' + text + '\n');
  emit('ERROR', text.replace(/\|/g, '\\|'));
  process.exit(2);
}

function parseArgs(argv) {
  const opts = { root: process.cwd(), settings: DEFAULT_SETTINGS, action: null, help: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--help' || arg === '-h') opts.help = true;
    else if (arg === '--root') { if (!argv[i + 1]) throw new InstallerError('--root requires a directory'); opts.root = argv[++i]; }
    else if (arg.startsWith('--root=')) opts.root = arg.slice('--root='.length);
    else if (arg === '--settings') { if (!argv[i + 1]) throw new InstallerError('--settings requires a relative path'); opts.settings = argv[++i]; }
    else if (arg.startsWith('--settings=')) opts.settings = arg.slice('--settings='.length);
    else if (arg === '--install' || arg === '--check' || arg === '--remove') {
      if (opts.action) throw new InstallerError('choose exactly one of --install, --check or --remove');
      opts.action = arg.slice(2);
    } else throw new InstallerError('unknown argument: ' + arg);
  }
  return opts;
}

function usage() {
  process.stdout.write('usage: install-human-only-shell-guard.mjs --root <dir> --install|--check|--remove [--settings <relative-path>]\n');
}


function validateRoot(root) {
  const resolved = path.resolve(root);
  if (!existsSync(resolved)) throw new InstallerError('--root directory does not exist: ' + resolved);
  let info;
  try { info = statSync(resolved); } catch { throw new InstallerError('could not inspect --root directory: ' + resolved); }
  if (!info.isDirectory()) throw new InstallerError('--root is not a directory: ' + resolved);
  return resolved;
}

function safeTarget(root, relative) {
  if (!relative || path.isAbsolute(relative)) throw new InstallerError('settings path must be relative to --root');
  const rootAbs = path.resolve(root);
  const target = path.resolve(rootAbs, relative);
  if (target !== rootAbs && !target.startsWith(rootAbs + path.sep)) throw new InstallerError('settings path escapes --root');
  let current = rootAbs;
  const parts = path.relative(rootAbs, target).split(path.sep);
  for (const part of parts) {
    current = path.join(current, part);
    try {
      const info = lstatSync(current);
      if (info.isSymbolicLink()) throw new InstallerError('refusing a settings path that contains a symlink');
    } catch (error) {
      if (error instanceof InstallerError) throw error;
      if (error.code !== 'ENOENT') throw new InstallerError('could not inspect settings path: ' + current);
    }
  }
  return target;
}

function validateShape(data) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new InstallerError('settings must be a JSON object');
  if (!Object.prototype.hasOwnProperty.call(data, 'hooks')) return;
  const hooks = data.hooks;
  if (!hooks || typeof hooks !== 'object' || Array.isArray(hooks)) throw new InstallerError('settings hooks must be a JSON object');
  if (!Object.prototype.hasOwnProperty.call(hooks, 'PreToolUse')) return;
  const groups = hooks.PreToolUse;
  if (!Array.isArray(groups)) throw new InstallerError('settings hooks.PreToolUse must be an array');
  for (const group of groups) {
    if (!group || typeof group !== 'object' || Array.isArray(group)) throw new InstallerError('settings hooks.PreToolUse entries must be objects');
    if (!Object.prototype.hasOwnProperty.call(group, 'hooks')) continue;
    if (!Array.isArray(group.hooks)) throw new InstallerError('settings hook group hooks must be an array');
    for (const hook of group.hooks) {
      if (!hook || typeof hook !== 'object' || Array.isArray(hook)) throw new InstallerError('settings hook entries must be objects');
      if (Object.prototype.hasOwnProperty.call(hook, 'command') && typeof hook.command !== 'string') {
        throw new InstallerError('settings hook command must be a string');
      }
    }
  }
}

function readSettings(target) {
  if (!existsSync(target)) return { exists: false, data: {} };
  let info;
  try {
    info = statSync(target);
  } catch {
    throw new InstallerError('could not inspect settings file');
  }
  if (!info.isFile()) throw new InstallerError('settings path is not a regular file');
  let text;
  try {
    text = readFileSync(target, 'utf8');
  } catch {
    throw new InstallerError('could not read settings file');
  }
  if (!text.trim()) throw new InstallerError('settings file is empty');
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    throw new InstallerError('settings file is not valid JSON');
  }
  validateShape(data);
  return { exists: true, data };
}

function findManaged(data) {
  const found = [];
  const hooks = data.hooks;
  if (!hooks || !Array.isArray(hooks.PreToolUse)) return found;
  for (let groupIndex = 0; groupIndex < hooks.PreToolUse.length; groupIndex++) {
    const group = hooks.PreToolUse[groupIndex];
    if (!group || !Array.isArray(group.hooks)) continue;
    for (let hookIndex = 0; hookIndex < group.hooks.length; hookIndex++) {
      const hook = group.hooks[hookIndex];
      if (hook && typeof hook.command === 'string' && hook.command.indexOf(MODULE_MARKER) !== -1) {
        found.push({ groupIndex, hookIndex, group, hook });
      }
    }
  }
  return found;
}

function isCanonical(group) {
  return JSON.stringify(group) === JSON.stringify(CANONICAL_ENTRY);
}

function ensureHooks(data) {
  if (!data.hooks || typeof data.hooks !== 'object' || Array.isArray(data.hooks)) data.hooks = {};
  if (!Array.isArray(data.hooks.PreToolUse)) data.hooks.PreToolUse = [];
}

function writeSettings(target, data) {
  mkdirSync(path.dirname(target), { recursive: true });
  let mode = 0o644;
  if (existsSync(target)) {
    try { mode = statSync(target).mode & 0o777; } catch { mode = 0o644; }
  }
  writeFileSync(target, JSON.stringify(data, null, 2) + '\n', { mode });
}

function display(target, root) {
  return path.relative(path.resolve(root), target) || target;
}

function installAction(target, root) {
  const settings = readSettings(target);
  const data = settings.data;
  const found = findManaged(data);
  if (found.length > 1) throw new InstallerError('settings contain more than one managed human-only shell guard entry');
  if (found.length === 1) {
    if (isCanonical(found[0].group)) {
      emit('UNCHANGED', display(target, root));
      return 0;
    }
    throw new InstallerError('managed hook has local edits; run --remove after reviewing it, then --install again');
  }
  ensureHooks(data);
  data.hooks.PreToolUse.push(CANONICAL_ENTRY);
  writeSettings(target, data);
  emit(settings.exists ? 'UPDATED' : 'INSTALLED', display(target, root));
  return 0;
}

function checkAction(target, root) {
  if (!existsSync(target)) {
    emit('ABSENT', display(target, root));
    return 1;
  }
  const settings = readSettings(target);
  const found = findManaged(settings.data);
  if (found.length === 0) {
    emit('DRIFT', 'missing|' + display(target, root));
    return 1;
  }
  if (found.length > 1) {
    emit('DRIFT', 'duplicate|' + display(target, root));
    return 1;
  }
  if (!isCanonical(found[0].group)) {
    emit('DRIFT', 'modified|' + display(target, root));
    return 1;
  }
  emit('CURRENT', display(target, root));
  return 0;
}

function removeAction(target, root) {
  if (!existsSync(target)) {
    emit('ABSENT', display(target, root));
    return 0;
  }
  const settings = readSettings(target);
  const data = settings.data;
  const found = findManaged(data);
  if (found.length === 0) {
    emit('ABSENT', display(target, root));
    return 0;
  }
  if (found.length > 1) throw new InstallerError('settings contain more than one managed human-only shell guard entry; refusing to remove them');
  const entry = found[0];
  if (!isCanonical(entry.group)) {
    throw new InstallerError('managed hook was edited; refusing to remove work this installer did not write');
  }
  const groups = data.hooks.PreToolUse;
  entry.group.hooks.splice(entry.hookIndex, 1);
  if (entry.group.hooks.length === 0) groups.splice(entry.groupIndex, 1);
  if (groups.length === 0) delete data.hooks.PreToolUse;
  if (Object.keys(data.hooks).length === 0) delete data.hooks;
  if (Object.keys(data).length === 0) {
    unlinkSync(target);
    emit('REMOVED', display(target, root));
    return 0;
  }
  writeSettings(target, data);
  emit('REMOVED', display(target, root));
  return 0;
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) { usage(); return 0; }
  if (!opts.action) throw new InstallerError('choose one of --install, --check or --remove');
  const root = validateRoot(opts.root);
  const target = safeTarget(root, opts.settings);
  if (opts.action === 'install') return installAction(target, root);
  if (opts.action === 'check') return checkAction(target, root);
  return removeAction(target, root);
}

try {
  process.exitCode = main();
} catch (error) {
  fail(error && error.message ? error.message : error);
}
