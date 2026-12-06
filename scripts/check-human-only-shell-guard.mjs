#!/usr/bin/env node
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, statSync } from 'node:fs';
import path from 'node:path';

const MAX_STDIN_BYTES = 1024 * 1024;
const MAX_DEPTH = 8;
const MAX_NODES = 200;
const WRAPPERS = new Set(['env', 'sudo', 'command', 'builtin', 'exec', 'nohup', 'time', 'nice', 'ionice', 'stdbuf', 'timeout', 'setsid', 'unbuffer', 'chrt', 'taskset']);
const SHELLS = new Set(['bash', 'sh', 'zsh', 'dash', 'ksh', 'fish']);
const CREATION_TAG_FLAGS = new Set(['-a', '--annotate', '-s', '--sign', '-m', '--message', '-F', '--file', '-u', '--local-user', '-f', '--force', '-d', '--delete', '-e', '--edit', '--cleanup']);
const TAG_VALUE_FLAGS = new Set(['--contains', '--no-contains', '--points-at', '--merged', '--no-merged', '--sort', '--format', '--column']);

class GuardError extends Error {}
class Blocked extends Error {
  constructor(rule, detail) {
    super(rule);
    this.rule = rule;
    this.detail = detail || '';
  }
}

function emit(status, detail) {
  process.stdout.write('human-only-shell-guard|' + status + (detail ? '|' + detail : '') + '\n');
}

function fail(message) {
  const text = String(message || 'unknown error').replace(/\s+/g, ' ').trim();
  process.stderr.write('PROMPTKIT HUMAN-ONLY SHELL GUARD ERROR\n' + text + '\n');
  emit('ERROR', text.replace(/\|/g, '\\|'));
  process.exit(2);
}

function usage() {
  process.stdout.write('usage: check-human-only-shell-guard.mjs [--root <dir>] [--config <path>] < hook-payload.json\n');
}

function parseArgs(argv) {
  const opts = { root: process.cwd(), config: null, help: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--help' || arg === '-h') {
      opts.help = true;
    } else if (arg === '--root') {
      if (!argv[i + 1]) throw new GuardError('--root requires a directory');
      opts.root = argv[++i];
    } else if (arg.startsWith('--root=')) {
      opts.root = arg.slice('--root='.length);
    } else if (arg === '--config') {
      if (!argv[i + 1]) throw new GuardError('--config requires a path');
      opts.config = argv[++i];
    } else if (arg.startsWith('--config=')) {
      opts.config = arg.slice('--config='.length);
    } else {
      throw new GuardError('unknown argument: ' + arg);
    }
  }
  return opts;
}


function validateRoot(root) {
  const resolved = path.resolve(root);
  if (!existsSync(resolved)) throw new GuardError('--root directory does not exist: ' + resolved);
  let info;
  try { info = statSync(resolved); } catch { throw new GuardError('could not inspect --root directory: ' + resolved); }
  if (!info.isDirectory()) throw new GuardError('--root is not a directory: ' + resolved);
  return resolved;
}

function readPayload() {
  let raw = '';
  try {
    raw = readFileSync(0, 'utf8');
  } catch {
    throw new GuardError('could not read the hook payload from stdin');
  }
  if (Buffer.byteLength(raw, 'utf8') > MAX_STDIN_BYTES) {
    throw new GuardError('hook payload exceeds the 1 MiB limit');
  }
  if (!raw.trim()) throw new GuardError('hook payload is empty');
  let parsed;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new GuardError('hook payload is not valid JSON');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new GuardError('hook payload must be a JSON object');
  }
  return parsed;
}

function extractCommand(payload) {
  if (payload.hook_event_name && payload.hook_event_name !== 'PreToolUse') {
    return { skip: 'event=' + payload.hook_event_name };
  }
  let command = null;
  if (payload.tool_input !== undefined) {
    if (!payload.tool_input || typeof payload.tool_input !== 'object' || Array.isArray(payload.tool_input)) {
      throw new GuardError('tool_input must be a JSON object');
    }
    if (payload.tool_input.command !== undefined) {
      if (typeof payload.tool_input.command !== 'string') throw new GuardError('tool_input.command must be a string');
      command = payload.tool_input.command;
    }
  }
  if (command === null && payload.command !== undefined) {
    if (typeof payload.command !== 'string') throw new GuardError('command must be a string');
    command = payload.command;
  }
  if (command === null) {
    if (payload.tool_name === 'Bash') throw new GuardError('Bash PreToolUse payload has no tool_input.command');
    throw new GuardError('hook payload has no shell command');
  }
  if (!command.trim()) throw new GuardError('shell command is empty');
  return { command };
}

function basename(token) {
  const parts = token.split(/[\\/]/);
  let name = parts[parts.length - 1].toLowerCase();
  if (name.endsWith('.exe')) name = name.slice(0, -4);
  return name;
}

function splitSegments(input) {
  const segments = [];
  const substitutions = [];
  let current = '';
  let state = 'plain';
  let i = 0;

  function push() {
    const value = current.trim();
    if (value) segments.push(value);
    current = '';
  }

  function readParen(start) {
    let depth = 1;
    let j = start;
    let quote = null;
    while (j < input.length) {
      const ch = input[j];
      if (quote === 'single') {
        if (ch === "'") quote = null;
        j++;
        continue;
      }
      if (quote === 'double') {
        if (ch === '\\') { j += 2; continue; }
        if (ch === '"') { quote = null; j++; continue; }
        j++;
        continue;
      }
      if (ch === "'") { quote = 'single'; j++; continue; }
      if (ch === '"') { quote = 'double'; j++; continue; }
      if (ch === '\\') { j += 2; continue; }
      if (ch === '(') { depth++; j++; continue; }
      if (ch === ')') {
        depth--;
        if (depth === 0) return { content: input.slice(start, j), end: j };
        j++;
        continue;
      }
      j++;
    }
    throw new GuardError('unbalanced command substitution');
  }

  function readBacktick(start) {
    let j = start;
    let content = '';
    while (j < input.length) {
      const ch = input[j];
      if (ch === '\\') { content += ch; if (j + 1 < input.length) content += input[j + 1]; j += 2; continue; }
      if (ch === '`') return { content, end: j };
      content += ch;
      j++;
    }
    throw new GuardError('unbalanced backtick substitution');
  }

  while (i < input.length) {
    const ch = input[i];
    if (state === 'single') {
      current += ch;
      if (ch === "'") state = 'plain';
      i++;
      continue;
    }
    if (state === 'double') {
      if (ch === '\\') { current += ch; if (i + 1 < input.length) current += input[i + 1]; i += 2; continue; }
      if (ch === '"') { current += ch; state = 'plain'; i++; continue; }
      if (ch === '$' && input[i + 1] === '(') {
        const found = readParen(i + 2);
        substitutions.push(found.content);
        current += input.slice(i, found.end + 1);
        i = found.end + 1;
        continue;
      }
      if (ch === '`') {
        const found = readBacktick(i + 1);
        substitutions.push(found.content);
        current += input.slice(i, found.end + 1);
        i = found.end + 1;
        continue;
      }
      current += ch;
      i++;
      continue;
    }
    if (ch === "'") { state = 'single'; current += ch; i++; continue; }
    if (ch === '"') { state = 'double'; current += ch; i++; continue; }
    if (ch === '\\') { current += ch; if (i + 1 < input.length) current += input[i + 1]; i += 2; continue; }
    if (ch === '$' && input[i + 1] === '(') {
      const found = readParen(i + 2);
      substitutions.push(found.content);
      current += input.slice(i, found.end + 1);
      i = found.end + 1;
      continue;
    }
    if (ch === '`') {
      const found = readBacktick(i + 1);
      substitutions.push(found.content);
      current += input.slice(i, found.end + 1);
      i = found.end + 1;
      continue;
    }
    if (ch === ';' || ch === '\n') { push(); i++; continue; }
    if ((ch === '&' && input[i + 1] === '&') || (ch === '|' && input[i + 1] === '|')) { push(); i += 2; continue; }
    if (ch === '|' || ch === '&') { push(); i++; continue; }
    if (ch === '(' || ch === ')') { push(); i++; continue; }
    if (ch === '#') {
      const previous = current.length ? current[current.length - 1] : ' ';
      if (!current.trim() || /\s/.test(previous)) {
        while (i < input.length && input[i] !== '\n') i++;
        continue;
      }
    }
    current += ch;
    i++;
  }
  if (state !== 'plain') throw new GuardError('unbalanced quotes in command');
  push();
  return { segments, substitutions };
}

function tokenize(segment) {
  const tokens = [];
  let current = '';
  let has = false;
  let i = 0;
  while (i < segment.length) {
    const ch = segment[i];
    if (/\s/.test(ch)) {
      if (has) { tokens.push(current); current = ''; has = false; }
      i++;
      continue;
    }
    if (ch === "'") {
      i++;
      while (i < segment.length && segment[i] !== "'") { current += segment[i]; i++; }
      if (i >= segment.length) throw new GuardError('unbalanced single quote');
      i++;
      has = true;
      continue;
    }
    if (ch === '"') {
      i++;
      while (i < segment.length && segment[i] !== '"') {
        if (segment[i] === '\\' && i + 1 < segment.length) {
          const next = segment[i + 1];
          if (next === '"' || next === '\\' || next === '$' || next === '`') { current += next; i += 2; continue; }
          current += segment[i];
          i++;
          continue;
        }
        current += segment[i];
        i++;
      }
      if (i >= segment.length) throw new GuardError('unbalanced double quote');
      i++;
      has = true;
      continue;
    }
    if (ch === '\\') {
      if (i + 1 < segment.length) current += segment[i + 1];
      i += 2;
      has = true;
      continue;
    }
    current += ch;
    i++;
    has = true;
  }
  if (has) tokens.push(current);
  return tokens;
}

function stripWrappers(tokens) {
  const queue = tokens.slice();
  let guard = 0;
  while (queue.length && guard++ < 24) {
    while (queue.length && /^[A-Za-z_][A-Za-z0-9_]*=/.test(queue[0])) queue.shift();
    if (!queue.length) return queue;
    const name = basename(queue[0]);
    if (!WRAPPERS.has(name)) break;
    queue.shift();
    if (name === 'env') {
      while (queue.length && queue[0].startsWith('-')) {
        const opt = queue.shift();
        if (opt === '-u' || opt === '--unset') queue.shift();
      }
      while (queue.length && /^[A-Za-z_][A-Za-z0-9_]*=/.test(queue[0])) queue.shift();
      continue;
    }
    if (name === 'sudo') {
      while (queue.length && queue[0].startsWith('-')) {
        const opt = queue.shift();
        if (['-u', '-g', '-C', '-h', '-p', '-U', '-r', '-t', '-T'].includes(opt)) queue.shift();
      }
      continue;
    }
    if (name === 'nice') {
      while (queue.length && queue[0].startsWith('-')) {
        const opt = queue.shift();
        if (opt === '-n') queue.shift();
      }
      if (queue.length && /^[0-9]+$/.test(queue[0])) queue.shift();
      continue;
    }
    if (name === 'ionice') {
      while (queue.length && queue[0].startsWith('-')) {
        const opt = queue.shift();
        if (['-c', '-n', '-p'].includes(opt)) queue.shift();
      }
      continue;
    }
    if (name === 'stdbuf') {
      while (queue.length && queue[0].startsWith('-')) {
        const opt = queue.shift();
        if (['-i', '-o', '-e'].includes(opt)) queue.shift();
      }
      continue;
    }

    if (name === 'timeout') {
      while (queue.length && queue[0].startsWith('-')) {
        const opt = queue.shift();
        if (['-s', '--signal', '-k', '--kill-after'].includes(opt)) queue.shift();
      }
      if (queue[0] === '--') queue.shift();
      if (queue.length) queue.shift();
      continue;
    }
    if (name === 'setsid' || name === 'unbuffer') {
      while (queue.length && queue[0].startsWith('-')) queue.shift();
      continue;
    }
    if (name === 'chrt') {
      while (queue.length && queue[0].startsWith('-')) queue.shift();
      if (queue.length && /^[0-9]+$/.test(queue[0])) queue.shift();
      continue;
    }
    if (name === 'taskset') {
      while (queue.length && queue[0].startsWith('-')) queue.shift();
      if (queue.length) queue.shift();
      continue;
    }
    while (queue.length && queue[0].startsWith('-')) queue.shift();
  }
  return queue;
}

function matchesConfig(tokens, prefixes) {
  for (const prefix of prefixes) {
    if (!prefix.length || prefix.length > tokens.length) continue;
    let matched = true;
    for (let i = 0; i < prefix.length; i++) {
      if (tokens[i] !== prefix[i]) { matched = false; break; }
    }
    if (matched) return prefix.join(' ');
  }
  return null;
}

function loadConfig(root, explicit) {
  const relativeDefault = path.join('.promptkit', 'human-only-commands.json');
  const target = explicit ? path.resolve(root, explicit) : path.resolve(root, relativeDefault);
  if (!explicit && !existsSync(target)) return [];
  if (!existsSync(target)) throw new GuardError('configured command policy not found: ' + target);
  let text;
  try {
    text = readFileSync(target, 'utf8');
  } catch {
    throw new GuardError('could not read configured command policy: ' + target);
  }
  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch {
    throw new GuardError('configured command policy is not valid JSON: ' + target);
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new GuardError('configured command policy must be a JSON object: ' + target);
  }
  const allowed = new Set(['deploy', 'rollback', 'productionMigration']);
  const prefixes = [];
  for (const key of Object.keys(parsed)) {
    if (!allowed.has(key)) throw new GuardError('unknown configured command policy key: ' + key);
    const value = parsed[key];
    if (!Array.isArray(value)) throw new GuardError('configured command policy value must be an array: ' + key);
    for (const entry of value) {
      if (typeof entry !== 'string' || !entry.trim()) throw new GuardError('configured command policy entries must be non-empty strings: ' + key);
      prefixes.push(entry.trim().split(/\s+/));
    }
  }
  return prefixes;
}

function findShellScript(args) {
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '-c' || /^-[A-Za-z]*c[A-Za-z]*$/.test(arg)) return args[i + 1] || '';
    if (/^-(command|c)$/i.test(arg) || arg === '--command') return args[i + 1] || '';
    if (arg.startsWith('--command=')) return arg.slice('--command='.length);
  }
  return null;
}

function inspectGitTag(args) {
  let list = false;
  let verify = false;
  const positionals = [];
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (CREATION_TAG_FLAGS.has(arg) || arg.startsWith('--message=') || arg.startsWith('--file=') || arg.startsWith('--local-user=') || arg.startsWith('--cleanup=')) {
      throw new Blocked('git tag write', arg);
    }
    if (arg === '-l' || arg === '--list') { list = true; continue; }
    if (arg === '-v' || arg === '--verify') { verify = true; continue; }
    if (arg === '-n') { if (args[i + 1] && /^[0-9]+$/.test(args[i + 1])) i++; continue; }
    if (/^-n[0-9]+$/.test(arg)) continue;
    if (TAG_VALUE_FLAGS.has(arg)) { i++; continue; }
    if (/^--(contains|no-contains|points-at|merged|no-merged|sort|format|column)=/.test(arg)) continue;
    if (arg === '--ignore-case' || arg === '-i' || arg === '--no-column' || arg === '--omit-empty' || arg === '--help' || arg.startsWith('--color')) continue;
    if (arg.startsWith('-')) throw new Blocked('git tag opaque option', arg);
    positionals.push(arg);
  }
  if (list || verify) return;
  if (positionals.length) throw new Blocked('git tag write', positionals[0]);
}

function isReleaseRef(value) {
  let ref = value;
  if (ref.startsWith('+')) ref = ref.slice(1);
  if (!ref) return false;
  if (ref === 'tag' || ref.indexOf('refs/tags/') !== -1) return true;
  return /^v?[0-9]+(?:\.[0-9]+)*(?:[-+].*)?$/.test(ref);
}

function hasGitMetadata(cwd) {
  let current = path.resolve(cwd);
  for (;;) {
    if (existsSync(path.join(current, '.git'))) return true;
    const parent = path.dirname(current);
    if (parent === current) return false;
    current = parent;
  }
}

function localGitRefs(cwd) {
  const probe = spawnSync('git', ['-C', cwd, 'rev-parse', '--git-dir'], {
    encoding: 'utf8', windowsHide: true, timeout: 5000, maxBuffer: 8 * 1024 * 1024,
  });
  if (probe.error || probe.status !== 0) {
    if (!hasGitMetadata(cwd)) return null;
    const probeReason = probe.error ? probe.error.message : (String(probe.stderr || '').trim() || ('exit ' + probe.status));
    throw new GuardError('could not inspect local git refs under ' + cwd + ': ' + probeReason);
  }
  const shown = spawnSync('git', ['-C', cwd, 'show-ref', '--heads', '--tags'], {
    encoding: 'utf8', windowsHide: true, timeout: 5000, maxBuffer: 8 * 1024 * 1024,
  });
  if (shown.error || shown.signal || (shown.status !== 0 && shown.status !== 1)) {
    const reason = shown.error ? shown.error.message : (String(shown.stderr || '').trim() || ('exit ' + shown.status));
    throw new GuardError('could not inspect local git refs under ' + cwd + ': ' + reason);
  }
  if (shown.status === 1 && !String(shown.stdout || '').trim()) {
    return { tags: new Set(), branches: new Set() };
  }
  if (shown.status !== 0) {
    throw new GuardError('could not inspect local git refs under ' + cwd);
  }
  const tags = new Set();
  const branches = new Set();
  for (const line of String(shown.stdout || '').split(/\r?\n/)) {
    const match = /^[0-9a-f]+ refs\/(heads|tags)\/(.+)$/.exec(line.trim());
    if (!match) continue;
    if (match[1] === 'tags') tags.add(match[2]);
    else branches.add(match[2]);
  }
  return { tags, branches };
}

function pushedRef(value) {
  let ref = value;
  if (ref.startsWith('+')) ref = ref.slice(1);
  if (!ref || ref === 'HEAD' || /^[0-9a-f]{40}$/.test(ref)) return null;
  if (ref.startsWith('refs/heads/')) return { kind: 'branch', name: ref.slice('refs/heads/'.length) };
  if (ref.startsWith('refs/tags/')) return { kind: 'tag', name: ref.slice('refs/tags/'.length) };
  if (ref.startsWith('refs/remotes/')) return { kind: 'other', name: ref.slice('refs/remotes/'.length) };
  return { kind: 'plain', name: ref };
}

function inspectLocalTagPush(refspecs, cwd) {
  const refs = localGitRefs(cwd);
  if (!refs) return;
  for (const refspec of refspecs) {
    for (const side of refspec.split(':')) {
      const ref = pushedRef(side);
      if (!ref) continue;
      if (ref.kind === 'tag') throw new Blocked('tag ref push', refspec);
      if (ref.kind !== 'plain') continue;
      if (refs.tags.has(ref.name)) {
        throw new Blocked('non-semver or ambiguous tag push', refspec);
      }
    }
  }
}

function inspectGitPush(args, cwd) {
  const positionals = [];
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--tags' || arg === '--follow-tags' || arg === '--mirror' || arg === '--delete' || arg === '-d') {
      throw new Blocked('release or tag push', arg);
    }
    if (['--repo', '--push-option', '-o', '--receive-pack', '--exec'].includes(arg)) { i++; continue; }
    if (arg.startsWith('-')) continue;
    positionals.push(arg);
  }
  for (const ref of positionals) {
    for (const side of ref.split(':')) {
      if (isReleaseRef(side)) throw new Blocked('release or tag push', ref);
    }
  }
  const refspecs = positionals.slice(1);
  if (refspecs.length) inspectLocalTagPush(refspecs, cwd);
}

function inspectGitUpdateRef(args) {
  if (args.includes('--stdin')) throw new Blocked('opaque tag ref update', '--stdin');
  for (const arg of args) {
    if (arg.indexOf('refs/tags/') !== -1) throw new Blocked('tag ref update', arg);
  }
}

function inspectGit(args, root) {
  let i = 0;
  let cwd = root;
  while (i < args.length) {
    const arg = args[i];
    if (arg === '--version' || arg === '--help') return;
    if (arg === '-C') {
      if (!args[i + 1]) throw new GuardError('git global option requires a value: ' + arg);
      cwd = path.resolve(cwd, args[i + 1]);
      i += 2;
      continue;
    }
    if (arg.startsWith('-C') && arg.length > 2) {
      cwd = path.resolve(cwd, arg.slice(2));
      i++;
      continue;
    }
    if (['-c', '--git-dir', '--work-tree', '--namespace', '--config-env', '--exec-path'].includes(arg)) {
      if (!args[i + 1]) throw new GuardError('git global option requires a value: ' + arg);
      i += 2;
      continue;
    }
    if (arg.startsWith('--git-dir=') || arg.startsWith('--work-tree=') || arg.startsWith('--namespace=') || arg.startsWith('--config-env=') || arg.startsWith('--exec-path=') || (arg.startsWith('-c') && arg.length > 2)) { i++; continue; }
    if (arg === '--no-pager' || arg === '--paginate' || arg === '-P' || arg === '-p' || arg === '--no-optional-locks' || arg === '--bare' || arg === '--literal-pathspecs') { i++; continue; }
    break;
  }
  const sub = args[i];
  if (!sub) return;
  const rest = args.slice(i + 1);
  if (sub === 'tag') return inspectGitTag(rest);
  if (sub === 'push') return inspectGitPush(rest, cwd);
  if (sub === 'update-ref') return inspectGitUpdateRef(rest);
}

function inspectGhRelease(args) {
  if (args.includes('--help') || args.includes('-h')) return;
  let i = 0;
  while (i < args.length && args[i].startsWith('-')) {
    const opt = args[i];
    if (['-R', '--repo', '--hostname'].includes(opt)) i += 2;
    else i++;
  }
  const sub = args[i];
  if (!sub) return;
  const write = new Set(['create', 'edit', 'delete', 'upload', 'delete-asset']);
  if (write.has(sub)) throw new Blocked('gh release write', sub);
  const read = new Set(['view', 'list', 'download', 'verify']);
  if (read.has(sub)) return;
  throw new Blocked('unknown gh release subcommand', sub);
}

function inspectGhApi(args) {
  let method = 'GET';
  let fields = 0;
  let target = null;
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '-X' || arg === '--method') { method = (args[++i] || '').toUpperCase(); continue; }
    if (/^-X./.test(arg)) { method = arg.slice(2).toUpperCase(); continue; }
    if (arg.startsWith('--method=')) { method = arg.slice('--method='.length).toUpperCase(); continue; }
    if (arg === '-f' || arg === '--field' || arg === '-F' || arg === '--raw-field' || arg === '--input') { fields++; i++; continue; }
    if (arg.startsWith('--field=') || arg.startsWith('--raw-field=') || arg.startsWith('--input=') || /^-[fF].+/.test(arg)) { fields++; continue; }
    if (arg.startsWith('-')) continue;
    if (!target) target = arg;
  }
  if (!target) return;
  const joined = args.join(' ');
  if (target === 'graphql') {
    if (method !== 'GET') throw new Blocked('gh api graphql write', method);
    if (/mutation/i.test(joined) || !/query/i.test(joined) || joined.indexOf('@') !== -1) {
      throw new Blocked('opaque gh api graphql request', target);
    }
    return;
  }
  if (/(?:^|\/)actions\/workflows\/[^/]+\/dispatches(?:\/|$)/.test(target)) {
    if (method === 'GET' && fields === 0) return;
    throw new Blocked('gh api Actions workflow dispatch write', method + ' ' + target);
  }
  if (target.indexOf('releases') !== -1 || target.indexOf('git/refs') !== -1 || target.indexOf('git/tags') !== -1 || target.indexOf('deployments') !== -1) {
    if (method === 'GET' && fields === 0) return;
    throw new Blocked('gh api release or tag write', method + ' ' + target);
  }
}

function inspectGhWorkflow(args) {
  let i = 0;
  while (i < args.length && args[i].startsWith('-')) {
    if (['-R', '--repo', '--hostname'].includes(args[i])) i += 2;
    else i++;
  }
  const action = args[i];
  if (!action) return;
  if (action === '--help' || action === '-h') return;
  const write = new Set(['run', 'enable', 'disable']);
  if (write.has(action)) throw new Blocked('gh workflow write', action);
  const read = new Set(['list', 'view']);
  if (read.has(action)) return;
  throw new Blocked('unknown gh workflow subcommand', action);
}

function inspectGh(args) {
  let i = 0;
  while (i < args.length) {
    const arg = args[i];
    if (arg === '--version' || arg === '--help') return;
    if (['-R', '--repo', '--hostname', '--config'].includes(arg)) { i += 2; continue; }
    if (arg.startsWith('--repo=') || arg.startsWith('--hostname=') || arg.startsWith('--config=')) { i++; continue; }
    break;
  }
  const sub = args[i];
  if (!sub) return;
  const rest = args.slice(i + 1);
  if (sub === 'release') return inspectGhRelease(rest);
  if (sub === 'api') return inspectGhApi(rest);
  if (sub === 'workflow') return inspectGhWorkflow(rest);
}

function inspectSimple(segment, depth, config, root) {
  const tokens = tokenize(segment);
  if (!tokens.length) return;
  const stripped = stripWrappers(tokens);
  if (!stripped.length) return;
  const name = basename(stripped[0]);
  const args = stripped.slice(1);
  if (name === 'git') { inspectGit(args, root); return; }
  if (name === 'gh') { inspectGh(args); return; }
  const configured = matchesConfig(stripped, config);
  if (configured) throw new Blocked('configured deploy, rollback or production-migration command', configured);
  if (SHELLS.has(name)) {
    const script = findShellScript(args);
    if (script !== null) inspectCommand(script, depth + 1, config, root);
    return;
  }
  if (name === 'pwsh' || name === 'powershell') {
    if (args.some((arg) => /^-(e|ec|encodedcommand)$/i.test(arg))) throw new Blocked('opaque encoded PowerShell command', 'EncodedCommand');
    const script = findShellScript(args);
    if (script !== null) inspectCommand(script, depth + 1, config, root);
    return;
  }
  if (name === 'cmd') {
    for (let i = 0; i < args.length; i++) {
      if (/^\/[ck]$/i.test(args[i]) && args[i + 1]) { inspectCommand(args[i + 1], depth + 1, config, root); return; }
    }
    return;
  }
  if (name === 'eval') {
    inspectCommand(args.join(' '), depth + 1, config, root);
  }
}

let nodeCount = 0;

function inspectCommand(raw, depth, config, root) {
  if (depth > MAX_DEPTH) throw new GuardError('command nesting exceeds the ' + MAX_DEPTH + '-level limit');
  nodeCount++;
  if (nodeCount > MAX_NODES) throw new GuardError('command contains too many segments');
  const split = splitSegments(raw);
  for (const substitution of split.substitutions) inspectCommand(substitution, depth + 1, config, root);
  for (const segment of split.segments) inspectSimple(segment, depth, config, root);
}

function actionFor(rule) {
  if (rule.toLowerCase().indexOf('workflow') !== -1) {
    return 'The authorized human operator must dispatch, enable or disable the GitHub Actions workflow in their own terminal after explicit approval; the agent records it only as a proposal.';
  }
  if (rule.indexOf('tag') !== -1 && rule.indexOf('push') === -1) {
    return 'The Release Coordinator must create or push the tag in their own terminal after explicit release approval; the agent records it only as a proposal.';
  }
  if (rule.indexOf('push') !== -1) {
    return 'The Release Coordinator must push the release ref or tag in their own terminal after explicit release approval; the agent records it only as a proposal.';
  }
  if (rule.indexOf('gh release') !== -1 || rule.indexOf('gh api') !== -1) {
    return 'The Release Coordinator must create, edit, delete or upload the hosted release in their own terminal after explicit approval; the agent records it only as a proposal.';
  }
  if (rule.indexOf('configured') !== -1) {
    return 'The authorized human operator must run the deploy, rollback or production-migration command in their own terminal; the agent stops at the proposal.';
  }
  return 'The authorized human must run the command explicitly in their own terminal after the required approval; the agent stops at the proposal.';
}

function printBlock(blocked, command) {
  process.stderr.write('PROMPTKIT HUMAN-ONLY ACTION BLOCKED\n');
  process.stderr.write('Rule: ' + blocked.rule + (blocked.detail ? ' (' + blocked.detail + ')' : '') + '\n');
  process.stderr.write('Command: ' + command + '\n');
  process.stderr.write('Human-only rule: protocols/code-quality-gate.md (Action Authority Model); workflows/ship.md (Execution-Control Release Evidence Gate).\n');
  process.stderr.write('Required human action: ' + actionFor(blocked.rule) + '\n');
  emit('BLOCK', blocked.rule + '|' + command.replace(/\|/g, '\\|'));
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) { usage(); return 0; }
  const root = validateRoot(opts.root);
  const payload = readPayload();
  const extracted = extractCommand(payload);
  if (extracted.skip) { emit('SKIP', extracted.skip); return 0; }
  const config = loadConfig(root, opts.config);
  try {
    inspectCommand(extracted.command, 0, config, root);
  } catch (error) {
    if (error instanceof Blocked) {
      printBlock(error, extracted.command);
      return 2;
    }
    throw error;
  }
  emit('ALLOW', 'no human-only command detected');
  return 0;
}

try {
  process.exitCode = main();
} catch (error) {
  fail(error && error.message ? error.message : error);
}
