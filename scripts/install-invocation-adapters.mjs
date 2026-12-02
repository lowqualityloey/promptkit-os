#!/usr/bin/env node
// PromptKit OS - opt-in host invocation-adapter installer (issue #857).
//
// This module is the single implementation. scripts/install-invocation-adapters.sh
// and scripts/install-invocation-adapters.ps1 are thin forwarders, so the Bash and
// PowerShell front doors cannot drift apart.
//
// Nothing installs an adapter by default. init.sh, init.ps1 and the npm courier
// never call this module (T1 invariant I3: the installer installs no enforcement).
// A clone that never asks for adapters has no adapters at all.
//
// The rendered artifact is a pure function of scripts/workflow-invocation-classes.txt:
// no timestamp, no absolute host path, and no version string appears inside it, so a
// second identical run is byte-identical and staleness is detected by re-rendering
// rather than by stamping a version.
//
// Only the user-only workflows get an adapter. A model-invocable workflow is already
// selectable by the host, so an adapter for it would add a second name for the same
// behavior and no gating.
//
// Exit codes: 0 success, 1 drift detected by --check, 2 error or refusal. A refusal is
// deliberate: --install will not overwrite a file PromptKit OS did not create, and
// --remove will not delete a managed file a human edited.

import fs from 'node:fs';
import path from 'node:path';

const EXIT_OK = 0;
const EXIT_DRIFT = 1;
const EXIT_ERROR = 2;

// The manifest is resolved relative to the project root, in this order. The kit
// repository keeps it at scripts/; a consumer install stages the engine at
// .promptkit/, so the same module has to find it there too.
const MANIFEST_CANDIDATES = [
  path.join('scripts', 'workflow-invocation-classes.txt'),
  path.join('.promptkit', 'scripts', 'workflow-invocation-classes.txt'),
];
const USER_ONLY = 'user-only';
const MODEL_INVOCABLE = 'model-invocable';
const CLASSES = [USER_ONLY, MODEL_INVOCABLE];
const HOSTS = ['claude', 'cursor', 'codex', 'opencode'];

const MD_START = '<!-- >>> PROMPTKIT_INVOCATION_ADAPTER >>> -->';
const MD_END = '<!-- <<< PROMPTKIT_INVOCATION_ADAPTER <<< -->';

const USAGE = [
  'Usage: install-invocation-adapters.mjs --root <dir> --host <host> <action>',
  '       install-invocation-adapters.mjs --print-opencode-snippet [--root <dir>]',
  '',
  'Render opt-in host adapters for the user-only workflows in',
  'scripts/workflow-invocation-classes.txt. Nothing installs by default.',
  '',
  'Hosts:',
  '  claude    .claude/skills/pk-<name>/SKILL.md (disable-model-invocation: true)',
  '  cursor    .cursor/skills/pk-<name>/SKILL.md (disable-model-invocation: true)',
  '  codex     .agents/skills/pk-<name>/SKILL.md + agents/openai.yaml',
  '            (policy.allow_implicit_invocation: false)',
  '  opencode  advisory only: prints the permission.skill block to merge by hand;',
  '            opencode.json is never read or written',
  '',
  'Actions:',
  '  --install                 create or refresh the managed adapters',
  '  --check                   report drift without writing (exit 1 on drift)',
  '  --remove                  delete byte-identical managed adapters',
  '  --print-opencode-snippet  print the JSON permission.skill block and exit',
  '',
  'Options:',
  '  --root <dir>   project root to operate on (default: the current directory)',
  '  -h, --help     show this help',
  '',
  'Exit codes: 0 success, 1 drift (--check), 2 error or refusal.',
].join('\n');

// Concise, stable descriptions. The table is deliberately complete for every
// workflow so a future user-only row cannot render a nameless adapter; a missing
// entry is a refusal, not a fallback.
const DESCRIPTIONS = {
  api: 'Design frontend-backend API contracts, error envelopes, and idempotent mutations.',
  auth: 'Design authentication flows, session handling, and access-control matrices.',
  auto: 'Run the autonomous SDLC pipeline end-to-end and stop at the review-ready boundary.',
  checkpoint: 'Compact session state into a handover prompt and update the state record.',
  commit: 'Turn the working tree into atomic Conventional Commits after a secret scan.',
  data: 'Model relational data, indexing strategy, and multi-tenant isolation.',
  debug: 'Run hypothesis-driven root cause analysis with empirical feedback loops.',
  'design-system': 'Design UI/UX, design tokens, and accessible component architecture.',
  doctor: 'Audit the installed governance surface read-only and report drift.',
  fix: 'Apply surgical remediation against a known root cause, security first.',
  onboard: 'Bring a greenfield or brownfield repository into PromptKit OS.',
  perf: 'Profile performance, set latency budgets, and remove measured bottlenecks.',
  plan: 'Produce a spec-driven architecture and feature plan before implementation.',
  pr: 'Prepare a staff-level pull request description with verification evidence.',
  profile: 'Switch the runtime profile between Lite, Balanced, and Turbo.',
  refactor: 'Repay structural debt without changing observable behavior.',
  reflect: 'Run a senior engineering retrospective and extract durable decisions.',
  research: 'Run a technical spike and evaluate the trade-offs with evidence.',
  review: 'Review a change on the code and architecture axes with evidence.',
  route: 'Route an ambiguous request to the right lifecycle workflow.',
  ship: 'Plan and execute a release with migration sequencing and rollback.',
  sync: 'Hot-reload protocols from disk and re-synchronize the working context.',
  tasks: 'Decompose a specification into atomic issues with acceptance criteria.',
  test: 'Allocate test seams, choose mock boundaries, and prevent flaky suites.',
  tutor: 'Mentor through Socratic questioning with three tiers of hints.',
  'verify-bootstrap': 'Scaffold a project-local verification surface for done-gates.',
};

class Refusal extends Error {}

function emit(key, detail) {
  process.stdout.write('invocation-adapter|' + key + '|' + detail + '\n');
}

function fail(message) {
  emit('ERROR', message);
  process.stderr.write('install-invocation-adapters: ' + message + '\n');
  return EXIT_ERROR;
}

function readOrNull(file) {
  try {
    return fs.readFileSync(file, 'utf8');
  } catch (err) {
    return null;
  }
}

function lstatOrNull(target) {
  try {
    return fs.lstatSync(target);
  } catch (err) {
    return null;
  }
}

function parseManifest(text) {
  const rows = [];
  const problems = [];
  const seen = new Set();
  const lines = text.split('\n');
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index].trim();
    if (line === '' || line.startsWith('#')) continue;
    const parts = line.split('|');
    if (parts.length !== 2) {
      problems.push('line ' + (index + 1) + ': expected <workflow>|<class>');
      continue;
    }
    const name = parts[0].trim();
    const klass = parts[1].trim();
    if (name === '' || name.includes('/') || name.includes('\\') || name.includes('..')) {
      problems.push('line ' + (index + 1) + ': invalid workflow name');
      continue;
    }
    if (!CLASSES.includes(klass)) {
      problems.push('line ' + (index + 1) + ': unknown class "' + klass + '"');
      continue;
    }
    if (seen.has(name)) {
      problems.push('line ' + (index + 1) + ': duplicate row for "' + name + '"');
      continue;
    }
    seen.add(name);
    rows.push({ name: name, klass: klass });
  }
  return { rows: rows, problems: problems };
}

// Resolves the manifest and derives the two path prefixes the rendered body needs.
// Both are functions of where the manifest was found, never of the absolute root,
// so the artifact stays byte-identical across machines.
function loadManifest(root) {
  let rel = null;
  let text = null;
  for (const candidate of MANIFEST_CANDIDATES) {
    const found = readOrNull(path.join(root, candidate));
    if (found !== null) {
      rel = candidate.split(path.sep).join('/');
      text = found;
      break;
    }
  }
  if (text === null) {
    throw new Refusal('missing manifest: ' + MANIFEST_CANDIDATES.map((c) => c.split(path.sep).join('/')).join(' or '));
  }
  const parsed = parseManifest(text);
  if (parsed.problems.length > 0) {
    throw new Refusal('manifest is malformed: ' + parsed.problems.join('; '));
  }
  const names = parsed.rows.filter((row) => row.klass === USER_ONLY).map((row) => row.name);
  if (names.length === 0) throw new Refusal('manifest declares no ' + USER_ONLY + ' workflow');
  names.sort();
  for (const name of names) {
    if (!Object.prototype.hasOwnProperty.call(DESCRIPTIONS, name)) {
      throw new Refusal('no description registered for user-only workflow "' + name + '"');
    }
  }
  const scriptPrefix = rel.slice(0, rel.length - 'workflow-invocation-classes.txt'.length);
  const workflowDir = scriptPrefix.replace(/scripts\/$/, '') + 'workflows/';
  return { names: names, manifestRel: rel, scriptPrefix: scriptPrefix, workflowDir: workflowDir };
}

// Refuses to write through a symlink or outside the project root. Both are
// fail-closed: a symlinked adapter path could redirect the write anywhere, and an
// escaping path would put a managed file outside the tree --remove can prune.
function safeTarget(root, relPath) {
  const parts = relPath.split('/');
  let current = root;
  for (const part of parts) {
    current = path.join(current, part);
    const stat = lstatOrNull(current);
    if (stat === null) break;
    if (stat.isSymbolicLink()) {
      throw new Refusal('refusing to write through a symlink: ' + relPath);
    }
  }
  let probe = path.dirname(path.join(root, relPath));
  for (;;) {
    const stat = lstatOrNull(probe);
    if (stat !== null) {
      const real = fs.realpathSync(probe);
      if (real !== root && !real.startsWith(root + path.sep)) {
        throw new Refusal('refusing to write outside the project root: ' + relPath);
      }
      break;
    }
    const parent = path.dirname(probe);
    if (parent === probe) break;
    probe = parent;
  }
  return path.join(root, relPath);
}

function renderSkill(name, host, manifest) {
  const description = DESCRIPTIONS[name];
  const lines = ['---', 'name: pk-' + name, 'description: ' + description];
  if (host === 'claude' || host === 'cursor') {
    lines.push('disable-model-invocation: true');
  }
  lines.push('---', '', MD_START, '');
  lines.push('# pk-' + name, '');
  lines.push('This adapter is managed by PromptKit OS. Do not edit it by hand: re-running');
  lines.push('`' + manifest.scriptPrefix + 'install-invocation-adapters.sh --host ' + host + ' --install` restores it, and');
  lines.push('`--remove` deletes it only while it is byte-identical to the rendered form.', '');
  lines.push('**Human-invoked only.** This workflow is classified `' + USER_ONLY + '` in');
  lines.push('`' + manifest.manifestRel + '`, so a model must not select it on its');
  lines.push('own. Invoke it explicitly as `pk:' + name + '`.', '');
  lines.push('Load the workflow from `' + manifest.workflowDir + name + '.md` and follow it exactly.', '');
  lines.push(MD_END, '');
  return lines.join('\n');
}

function renderCodexPolicy() {
  return ['policy:', '  allow_implicit_invocation: false', ''].join('\n');
}

// The full expected file set for a host, as root-relative POSIX paths mapped to
// their rendered bytes. opencode has no files: it is advisory only.
function expectedFiles(root, host) {
  const manifest = loadManifest(root);
  const files = new Map();
  if (host === 'claude') {
    for (const name of manifest.names) {
      files.set('.claude/skills/pk-' + name + '/SKILL.md', renderSkill(name, host, manifest));
    }
    return files;
  }
  if (host === 'cursor') {
    for (const name of manifest.names) {
      files.set('.cursor/skills/pk-' + name + '/SKILL.md', renderSkill(name, host, manifest));
    }
    return files;
  }
  if (host === 'codex') {
    for (const name of manifest.names) {
      files.set('.agents/skills/pk-' + name + '/SKILL.md', renderSkill(name, host, manifest));
      files.set('.agents/skills/pk-' + name + '/agents/openai.yaml', renderCodexPolicy());
    }
    return files;
  }
  return files;
}

function opencodeSnippet(root) {
  const manifest = loadManifest(root);
  const skill = {};
  for (const name of manifest.names) skill['pk-' + name] = 'deny';
  return JSON.stringify({ permission: { skill: skill } }, null, 2) + '\n';
}

function isOurs(text) {
  return text !== null && text.includes(MD_START);
}

function install(root, host) {
  const files = expectedFiles(root, host);
  let changed = 0;
  for (const [relPath, body] of files) {
    const target = safeTarget(root, relPath);
    const existing = readOrNull(target);
    if (existing === body) {
      emit('UNCHANGED', relPath);
      continue;
    }
    if (existing !== null && !isOurs(existing)) {
      throw new Refusal('refusing to overwrite a file PromptKit OS did not create: ' + relPath);
    }
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, body);
    changed += 1;
    emit(existing === null ? 'INSTALLED' : 'UPDATED', relPath);
  }
  emit('RESULT', changed === 0 ? 'CURRENT' : 'INSTALLED');
  return EXIT_OK;
}

function check(root, host) {
  const files = expectedFiles(root, host);
  let present = 0;
  let drifted = 0;
  for (const [relPath, body] of files) {
    const target = safeTarget(root, relPath);
    const existing = readOrNull(target);
    if (existing === null) {
      emit('ABSENT', relPath);
      continue;
    }
    present += 1;
    if (existing === body) {
      emit('CURRENT', relPath);
      continue;
    }
    drifted += 1;
    emit('DRIFT', relPath);
  }
  if (present === 0) {
    emit('RESULT', 'ABSENT');
    return EXIT_OK;
  }
  if (drifted > 0 || present !== files.size) {
    emit('RESULT', 'DRIFT');
    return EXIT_DRIFT;
  }
  emit('RESULT', 'CURRENT');
  return EXIT_OK;
}

function pruneEmptyDirs(root, startDir) {
  let dir = startDir;
  for (;;) {
    if (dir === root || !dir.startsWith(root + path.sep)) return;
    let entries;
    try {
      entries = fs.readdirSync(dir);
    } catch (err) {
      return;
    }
    if (entries.length > 0) return;
    try {
      fs.rmdirSync(dir);
    } catch (err) {
      return;
    }
    dir = path.dirname(dir);
  }
}

// Two passes on purpose: every managed file is validated before the first unlink, so
// a refusal leaves the tree exactly as it was instead of half-removed.
function remove(root, host) {
  const files = expectedFiles(root, host);
  const doomed = [];
  for (const [relPath, body] of files) {
    const target = safeTarget(root, relPath);
    const existing = readOrNull(target);
    if (existing === null) {
      emit('ABSENT', relPath);
      continue;
    }
    if (existing !== body) {
      throw new Refusal('refusing to delete a managed file a human edited: ' + relPath);
    }
    doomed.push({ relPath: relPath, target: target });
  }
  for (const entry of doomed) {
    fs.unlinkSync(entry.target);
    emit('REMOVED', entry.relPath);
    pruneEmptyDirs(root, path.dirname(entry.target));
  }
  emit('RESULT', doomed.length === 0 ? 'ABSENT' : 'REMOVED');
  return EXIT_OK;
}

function advisory(root, host) {
  const manifest = loadManifest(root);
  emit('ADVISORY', host + ' adapters are advisory only: opencode.json is user-owned and is never read or written');
  emit('ADVISORY', 'merge the permission.skill block by hand: run --print-opencode-snippet');
  emit('ADVISORY', manifest.names.length + ' ' + USER_ONLY + ' workflow(s) need a "deny" entry: ' + manifest.names.map((name) => 'pk-' + name).join(', '));
  emit('RESULT', 'ADVISORY');
  return EXIT_OK;
}

function main(argv) {
  let root = process.cwd();
  let host = null;
  let action = null;
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--help' || arg === '-h') {
      process.stdout.write(USAGE + '\n');
      return EXIT_OK;
    }
    if (arg === '--root' || arg === '-Root' || arg === '-root') {
      index += 1;
      if (index >= argv.length) return fail('--root requires a directory');
      root = argv[index];
      continue;
    }
    const inlineRoot = /^(?:--root=|-Root=|-root=)(.*)$/.exec(arg);
    if (inlineRoot !== null) {
      root = inlineRoot[1];
      continue;
    }
    if (arg === '--host' || arg === '-Host' || arg === '-host') {
      index += 1;
      if (index >= argv.length) return fail('--host requires a host name');
      host = argv[index];
      continue;
    }
    const inlineHost = /^(?:--host=|-Host=|-host=)(.*)$/.exec(arg);
    if (inlineHost !== null) {
      host = inlineHost[1];
      continue;
    }
    if (arg === '--install' || arg === '-Install') { action = 'install'; continue; }
    if (arg === '--check' || arg === '-Check') { action = 'check'; continue; }
    if (arg === '--remove' || arg === '-Remove') { action = 'remove'; continue; }
    if (arg === '--print-opencode-snippet' || arg === '-PrintOpencodeSnippet') { action = 'snippet'; continue; }
    return fail('unknown argument: ' + arg);
  }

  let resolved;
  try {
    resolved = fs.realpathSync(root);
  } catch (err) {
    return fail('root not found: ' + root);
  }
  let stat;
  try {
    stat = fs.statSync(resolved);
  } catch (err) {
    return fail('root not found: ' + root);
  }
  if (!stat.isDirectory()) return fail('root is not a directory: ' + root);

  if (action === null) {
    return fail('one of --install, --check, --remove, or --print-opencode-snippet is required');
  }

  if (action === 'snippet') {
    try {
      process.stdout.write(opencodeSnippet(resolved));
    } catch (err) {
      if (err instanceof Refusal) return fail(err.message);
      throw err;
    }
    return EXIT_OK;
  }

  if (host === null) return fail('--host is required with --' + action);
  if (!HOSTS.includes(host)) {
    return fail('unknown host: ' + host + ' (expected ' + HOSTS.join(', ') + ')');
  }

  try {
    if (host === 'opencode') return advisory(resolved, host);
    if (action === 'install') return install(resolved, host);
    if (action === 'check') return check(resolved, host);
    return remove(resolved, host);
  } catch (err) {
    if (err instanceof Refusal) return fail(err.message);
    throw err;
  }
}

let code = EXIT_ERROR;
try {
  code = main(process.argv.slice(2));
} catch (err) {
  const message = err && err.message ? err.message : String(err);
  code = fail('unexpected failure: ' + message);
}
process.exitCode = code;
