#!/usr/bin/env node
// PromptKit OS - opt-in consumer enforcement hook pack (T2 pilot, issue #856).
//
// This module is the single implementation of the managed-block installer.
// scripts/install-enforcement-hook.sh and scripts/install-enforcement-hook.ps1
// are thin forwarders, so the Bash and PowerShell front doors cannot drift.
//
// Nothing installs this hook by default. init.sh, init.ps1 and the npm courier
// never call it (T1 invariant I3: the installer installs no enforcement). A
// clone that never asks for the hook has no hook at all.
//
// The installed artifact is one managed region inside the repository's
// pre-commit hook, delimited by the marker pair below. The region is a pure
// function of the pack id: no timestamp, no absolute path, and no version
// string appears inside it, so a second identical run is byte-identical and
// staleness is detected by re-rendering rather than by stamping a version.
//
// Exit codes: 0 success, 1 drift detected by --check, 2 error or refusal.
// A refusal is deliberate: --remove will not delete a region a human edited.

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const EXIT_OK = 0;
const EXIT_DRIFT = 1;
const EXIT_ERROR = 2;

const PACK = 'CONSUMER_ENFORCEMENT';
const START = '# >>> PROMPTKIT_' + PACK + ' >>>';
const END = '# <<< PROMPTKIT_' + PACK + ' <<<';
const HOOK_NAME = 'pre-commit';
const SIDECAR_SUFFIX = '.promptkit-enforcement-orig';

const USAGE = [
  'Usage: install-enforcement-hook.mjs --root <dir> (--with-hooks | --remove | --check)',
  '',
  'Installs, removes, or drift-checks the opt-in PromptKit OS consumer',
  'enforcement hook. The hook runs the consumer checker at commit time and',
  'blocks the commit when the checker exits non-zero.',
  '',
  'Options:',
  '  --root <dir>    project root (default: the current directory)',
  '  --with-hooks    install the managed block into the pre-commit hook',
  '  --remove        restore the pre-existing hook byte-for-byte and mode-for-mode',
  '  --check         report drift without writing; exit 1 when the region differs',
  '  -h, --help      show this help',
  '',
  'Exit codes: 0 success, 1 drift (--check), 2 error or refusal.',
].join('\n');

// The managed region. POSIX sh only: git runs hooks with /bin/sh.
// The checker's exit 2 is treated as blocking, matching docs/ENFORCEMENT.md
// section 5a where the installed line ends "|| exit 1".
function renderBody() {
  return [
    START,
    '# PromptKit OS consumer enforcement (opt-in). Remove with:',
    '#   scripts/install-enforcement-hook.sh --remove',
    '# Exit 0 passes; 1 blocks on a violation; 2 blocks because the checker',
    '# could not decide. A block is not a change: this runs at commit time and',
    '# never rewrites the index.',
    'pk_root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 1',
    '# The module is invoked directly rather than through the .sh forwarder: a',
    '# consumer archive preserves the tracked file mode, and the forwarder is not',
    '# executable there. node is required either way, so this adds no dependency',
    '# and keeps one implementation (T1 invariant I5).',
    'pk_module=""',
    'for pk_candidate in "$pk_root/scripts/check-consumer-enforcement.mjs" "$pk_root/.promptkit/scripts/check-consumer-enforcement.mjs"; do',
    '    if [ -f "$pk_candidate" ]; then pk_module="$pk_candidate"; break; fi',
    'done',
    'if [ -z "$pk_module" ]; then',
    '    echo "promptkit: consumer enforcement checker not found; blocking (fail-closed)" >&2',
    '    exit 1',
    'fi',
    'if ! command -v node >/dev/null 2>&1; then',
    '    echo "promptkit: node is required by the consumer enforcement checker; blocking (fail-closed)" >&2',
    '    exit 1',
    'fi',
    'node "$pk_module" --root "$pk_root" || exit 1',
    END,
  ].join('\n');
}

function emit(key, value) {
  process.stdout.write('enforcement-hook|' + key + '|' + value + '\n');
}

function fail(message) {
  emit('ERROR', message);
  process.stderr.write('install-enforcement-hook: ' + message + '\n');
  return EXIT_ERROR;
}

function readOrNull(file) {
  try {
    return fs.readFileSync(file, 'utf8');
  } catch (err) {
    return null;
  }
}

function modeOf(file) {
  try {
    return fs.statSync(file).mode & 0o777;
  } catch (err) {
    return null;
  }
}

// Git silently skips a pre-commit hook that is not executable, which would
// turn the check into a no-op. Installing always makes the hook executable and
// preserves the other permission bits; --remove restores the recorded mode.
function makeExecutable(file) {
  const mode = modeOf(file);
  fs.chmodSync(file, (mode === null ? 0o644 : mode) | 0o111);
}

// Returns the [start, end) character span of the managed region, or null.
function regionSpan(text) {
  const startAt = text.indexOf(START);
  const endAt = text.indexOf(END);
  if (startAt === -1 || endAt === -1 || endAt < startAt) return null;
  return { start: startAt, end: endAt + END.length };
}

function stripRegion(text) {
  const span = regionSpan(text);
  if (span === null) return text;
  let head = text.slice(0, span.start);
  let tail = text.slice(span.end);
  // The installer inserts the region followed by a newline; removing it must
  // also remove that newline so the file returns to its original bytes.
  if (tail.startsWith('\n')) tail = tail.slice(1);
  return head + tail;
}

function hooksDir(root) {
  const result = spawnSync(
    'git',
    ['-C', root, 'rev-parse', '--path-format=absolute', '--git-path', 'hooks'],
    { encoding: 'utf8' },
  );
  if (result.status !== 0) return null;
  const out = (result.stdout || '').trim();
  return out === '' ? null : out;
}

function install(root) {
  const dir = hooksDir(root);
  if (dir === null) return fail('not a git repository: ' + root);
  fs.mkdirSync(dir, { recursive: true });
  const hook = path.join(dir, HOOK_NAME);
  const sidecar = hook + SIDECAR_SUFFIX;
  const body = renderBody();
  const existing = readOrNull(hook);

  if (existing === null) {
    fs.writeFileSync(hook, '#!/bin/sh\n' + body + '\n');
    makeExecutable(hook);
    emit('INSTALLED', hook);
    return EXIT_OK;
  }

  const span = regionSpan(existing);

  // Preserve the true original once, and only when the hook is foreign. A hook
  // that already carries our region is ours: snapshotting it would make
  // --remove restore the installed file instead of the original.
  if (span === null && !fs.existsSync(sidecar)) {
    fs.writeFileSync(sidecar, existing);
    const mode = modeOf(hook);
    if (mode !== null) fs.chmodSync(sidecar, mode);
  }

  if (span !== null) {
    const current = existing.slice(span.start, span.end);
    if (current === body) {
      emit('UNCHANGED', hook);
      return EXIT_OK;
    }
    const next = existing.slice(0, span.start) + body + existing.slice(span.end);
    fs.writeFileSync(hook, next);
    makeExecutable(hook);
    emit('UPDATED', hook);
    return EXIT_OK;
  }

  // Insert immediately after the shebang so the check fires before a
  // pre-existing "exit 0" further down the file.
  let insertAt = 0;
  if (existing.startsWith('#!')) {
    const nl = existing.indexOf('\n');
    insertAt = nl === -1 ? existing.length : nl + 1;
  }
  const next = existing.slice(0, insertAt) + body + '\n' + existing.slice(insertAt);
  fs.writeFileSync(hook, next);
  makeExecutable(hook);
  emit('INSTALLED', hook);
  return EXIT_OK;
}

function remove(root) {
  const dir = hooksDir(root);
  if (dir === null) return fail('not a git repository: ' + root);
  const hook = path.join(dir, HOOK_NAME);
  const sidecar = hook + SIDECAR_SUFFIX;
  const existing = readOrNull(hook);
  if (existing === null) {
    emit('ABSENT', hook);
    return EXIT_OK;
  }
  const span = regionSpan(existing);
  if (span === null) {
    emit('ABSENT', hook);
    return EXIT_OK;
  }

  // Non-destructive on conflict: a human edit inside the managed region is
  // refused rather than deleted.
  const current = existing.slice(span.start, span.end);
  if (current !== renderBody()) {
    emit('REFUSED', 'managed region was edited; remove it by hand or reinstall first');
    return EXIT_ERROR;
  }

  if (fs.existsSync(sidecar)) {
    const original = fs.readFileSync(sidecar);
    const mode = modeOf(sidecar);
    fs.writeFileSync(hook, original);
    if (mode !== null) fs.chmodSync(hook, mode);
    fs.unlinkSync(sidecar);
    emit('REMOVED', hook);
    return EXIT_OK;
  }

  const stripped = stripRegion(existing);
  const remainder = stripped.replace(/^#![^\n]*\n?/, '').trim();
  if (remainder === '') {
    fs.unlinkSync(hook);
    emit('REMOVED', hook);
    return EXIT_OK;
  }
  const mode = modeOf(hook);
  fs.writeFileSync(hook, stripped);
  if (mode !== null) fs.chmodSync(hook, mode);
  emit('REMOVED', hook);
  return EXIT_OK;
}

function check(root) {
  const dir = hooksDir(root);
  if (dir === null) return fail('not a git repository: ' + root);
  const hook = path.join(dir, HOOK_NAME);
  const existing = readOrNull(hook);
  if (existing === null) {
    emit('ABSENT', hook);
    return EXIT_DRIFT;
  }
  const span = regionSpan(existing);
  if (span === null) {
    emit('ABSENT', hook);
    return EXIT_DRIFT;
  }
  if (existing.slice(span.start, span.end) !== renderBody()) {
    emit('DRIFT', hook);
    return EXIT_DRIFT;
  }
  emit('CURRENT', hook);
  return EXIT_OK;
}

function main(argv) {
  let root = process.cwd();
  let action = null;
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--help' || arg === '-h') {
      process.stdout.write(USAGE + '\n');
      return EXIT_OK;
    }
    if (arg === '--root' || arg === '-Root' || arg === '-root') {
      const value = argv[i + 1];
      if (!value) return fail(arg + ' requires a directory');
      root = value;
      i += 1;
      continue;
    }
    const inline = /^(?:--root=|-Root=|-root=)(.*)$/.exec(arg);
    if (inline) {
      root = inline[1];
      if (!root) return fail('--root requires a directory');
      continue;
    }
    // The PowerShell forwarder passes its arguments through verbatim, so the
    // module accepts the PowerShell spellings as well as the POSIX ones.
    if (arg === '--with-hooks' || arg === '--install' || arg === '-WithHooks' || arg === '-Install') {
      action = 'install';
      continue;
    }
    if (arg === '--remove' || arg === '-Remove') {
      action = 'remove';
      continue;
    }
    if (arg === '--check' || arg === '-Check') {
      action = 'check';
      continue;
    }
    return fail('unknown argument: ' + arg);
  }

  if (action === null) return fail('one of --with-hooks, --remove, or --check is required');

  let resolved;
  try {
    resolved = fs.realpathSync(root);
  } catch (err) {
    return fail('root not found: ' + root);
  }
  if (!fs.statSync(resolved).isDirectory()) return fail('root is not a directory: ' + root);

  if (action === 'install') return install(resolved);
  if (action === 'remove') return remove(resolved);
  return check(resolved);
}

let code = EXIT_ERROR;
try {
  code = main(process.argv.slice(2));
} catch (err) {
  const message = err && err.message ? err.message : String(err);
  code = fail('unexpected failure: ' + message);
}
process.exitCode = code;
