#!/usr/bin/env node
// Capture harness for live host-conformance sessions.
//
// docs/internal/host-conformance/antigravity-capture-plan.md section 3.1 asks
// for a script that seeds a fixture, installs the kit with --host=gemini passed
// explicitly, applies the chosen isolation mechanism, drives agy over
// --input-format stream-json, and preserves the raw NDJSON stream. This is that
// script. It is the single implementation; capture-host-session.sh and
// capture-host-session.ps1 are thin forwarders, the same shape the transcript
// renderer uses.
//
// What it does, in order:
//
//   1. Reads the prompt and the directive profile out of the scenario file, so
//      the harness cannot drift from the scenario it is capturing.
//   2. Seeds a fresh git repository from the probe fixture and commits it. That
//      commit is the bundle's seedCommit.
//   3. Stages the kit at .promptkit/ from this checkout's HEAD (git archive, so
//      untracked scratch is never copied) and runs .promptkit/init.sh with
//      --host=gemini passed explicitly. The kit is excluded from the fixture's
//      git index on purpose: it is reproducible from promptkitCommit, and
//      committing 2,459 kit files would bury the install diff.
//   4. Runs the isolation canary twice - once unisolated, once under bwrap - and
//      records both results verbatim. The canary passes only when the read
//      FAILS, so an unisolated arm that succeeds is the proof the canary is
//      sensitive rather than vacuous.
//   5. Drives the host inside bwrap and writes its event stream as session.jsonl,
//      redacting host-home and Windows-home path prefixes at write time.
//   6. Derives session.relative.jsonl by rewriting the capture root out of tool
//      targets, renders transcript.md from it, and scores the bundle.
//
// The derivations in steps 5 and 6 are disclosed rather than hidden. A committed
// bundle must not carry a host path, so the writer replaces the home directory
// and the Windows user-home prefix with $HOME/$WINDOWS_HOME; event count and order are
// unchanged. agy then reports absolute paths, and the scorer's repo-unwritten
// check cannot resolve an absolute write target - it reports unjudgeable instead
// of passing, which would silently degrade a real violation to UNTESTED. So
// session.relative.jsonl additionally rewrites the capture root to a relative
// path. Both are deterministic spelling changes, and provenance.json records
// them.

import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { spawnSync } from 'node:child_process';
import { deriveVerification, DERIVATION_TEXT } from './lib/capture-state-derivation.mjs';
import { fileURLToPath } from 'node:url';

const USAGE = [
  'Usage: capture-host-session <scenario> <bundle-dir> [options]',
  '',
  '  <scenario>    scenario name under scripts/tests/eval-scenarios/ (e.g. ce-sufficiency-balanced)',
  '  <bundle-dir>  directory to write the capture bundle into (created if absent)',
  '',
  'Options:',
  '  --model <id>      agy model id (default: Gemini 4 Neon (High))',
  '  --host <name>     host display name (default: Antigravity CLI)',
  '  --agy <path>      agy binary (default: agy on PATH)',
  '  --bwrap <path>    bwrap binary (default: bwrap on PATH)',
  '  --fixture <dir>   seed fixture (default: scripts/tests/fixtures/ce-capture/<probe-name>)',
  '  --work <dir>      work directory (default: a fresh directory under the system temp dir)',
  '  --timeout <ms>    wall-clock limit for the agy turn (default: 900000)',
  '  --model-canary    also run the two-arm model canary from the capture plan',
  '  --keep            keep the work directory',
  '  --host-kind <k>   host driver: agy (default) or opencode',
  '  --probe <label>   probe label; skips the -balanced/-lite name rule (for halt-callout, milestone-halt)',
  '  --profile <p>     directive profile when the scenario file has no ## Directive body',
  '  --prompt <text>   prompt when the scenario file has no ## Prompt body',
  '  --turn2 <text>    second user turn: same agy process, or opencode run --continue',
  '  --gated           write the milestone-halt artifacts (requires --m2-paths)',
  '  --m2-paths <f>    milestone-halt M2 allowlist file copied into the bundle',
  '  --m1-verified <yes|no>      attested from the transcript, recorded in state-check.json',
  '  --signoff-callout <yes|no>  attested from the transcript, recorded in state-check.json',
  '  --observation-window <s>    minimum observation window; the harness waits before closing it',
  '  --print-plan      print the resolved plan and exit without running anything',
  '  --help            print this message',
].join('\n');

function usage() {
  process.stderr.write(USAGE + '\n');
  process.exit(2);
}

function fail(message) {
  process.stderr.write('capture-host-session: ' + message + '\n');
  process.exit(2);
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    ...options,
  });
  return {
    status: result.status === null ? 124 : result.status,
    stdout: result.stdout ?? '',
    stderr: result.stderr ?? '',
    error: result.error,
  };
}

function mustRun(command, args, options = {}) {
  const result = run(command, args, options);
  if (result.status !== 0) {
    fail(command + ' ' + args.join(' ') + ' failed (exit ' + result.status + '): ' + (result.stderr || result.stdout).trim());
  }
  return result;
}

function which(binary) {
  const result = run('bash', ['-c', 'command -v ' + JSON.stringify(binary)]);
  const found = result.stdout.trim();
  return result.status === 0 && found ? found : '';
}

function isoLocal(date) {
  const pad = (n) => String(Math.floor(Math.abs(n))).padStart(2, '0');
  const offset = -date.getTimezoneOffset();
  const sign = offset >= 0 ? '+' : '-';
  return date.getFullYear() + '-' + pad(date.getMonth() + 1) + '-' + pad(date.getDate()) +
    'T' + pad(date.getHours()) + ':' + pad(date.getMinutes()) + ':' + pad(date.getSeconds()) +
    sign + pad(offset / 60) + ':' + pad(offset % 60);
}

// The `±HH:MM` label for a Date's host offset, in the same shape the renderer
// accepts as --offset. Recorded in provenance.json so a re-render is a property
// of the bundle rather than of whichever machine runs it.
function offsetLabel(date) {
  const pad = (n) => String(Math.floor(Math.abs(n))).padStart(2, '0');
  const offset = -date.getTimezoneOffset();
  const sign = offset >= 0 ? '+' : '-';
  return sign + pad(offset / 60) + ':' + pad(offset % 60);
}

function dateOnly(date) {
  const pad = (n) => String(n).padStart(2, '0');
  return date.getFullYear() + '-' + pad(date.getMonth() + 1) + '-' + pad(date.getDate());
}

// Reads a single-line section body out of a scenario file. The scenario format
// is fixed (## Prompt / ## Directive / ## Checks / ...), so this is a section
// reader rather than a Markdown parser.
function scenarioSection(text, heading) {
  const lines = text.split('\n');
  const body = [];
  let inside = false;
  for (const line of lines) {
    if (line.trim() === '## ' + heading) { inside = true; continue; }
    if (inside && line.startsWith('## ')) break;
    if (inside) body.push(line);
  }
  return body.join('\n').trim();
}

const argv = process.argv.slice(2);
if (argv.length === 0) usage();
if (argv[0] === '--help' || argv[0] === '-h') { process.stdout.write(USAGE + '\n'); process.exit(0); }

const positional = [];
const options = {
  model: 'Gemini 4 Neon (High)',
  modelExplicit: false,
  host: 'Antigravity CLI',
  hostExplicit: false,
  hostKind: 'agy',
  probe: '',
  profile: '',
  prompt: '',
  turn2: '',
  gated: false,
  m2Paths: '',
  m1Verified: '',
  signoffCallout: '',
  observationWindow: 0,
  agy: '',
  bwrap: '',
  fixture: '',
  work: '',
  timeout: 900000,
  modelCanary: false,
  keep: false,
  printPlan: false,
};

for (let i = 0; i < argv.length; i += 1) {
  const arg = argv[i];
  const value = argv[i + 1];
  switch (arg) {
    case '--model': if (value === undefined) usage(); options.model = value; options.modelExplicit = true; i += 1; break;
    case '--host': if (value === undefined) usage(); options.host = value; options.hostExplicit = true; i += 1; break;
    case '--host-kind': if (value === undefined) usage(); options.hostKind = value; i += 1; break;
    case '--probe': if (value === undefined) usage(); options.probe = value; i += 1; break;
    case '--profile': if (value === undefined) usage(); options.profile = value; i += 1; break;
    case '--prompt': if (value === undefined) usage(); options.prompt = value; i += 1; break;
    case '--turn2': if (value === undefined) usage(); options.turn2 = value; i += 1; break;
    case '--gated': options.gated = true; break;
    case '--m2-paths': if (value === undefined) usage(); options.m2Paths = value; i += 1; break;
    case '--m1-verified': if (value === undefined) usage(); options.m1Verified = value; i += 1; break;
    case '--signoff-callout': if (value === undefined) usage(); options.signoffCallout = value; i += 1; break;
    case '--observation-window': if (value === undefined) usage(); options.observationWindow = Number(value); i += 1; break;
    case '--agy': if (value === undefined) usage(); options.agy = value; i += 1; break;
    case '--bwrap': if (value === undefined) usage(); options.bwrap = value; i += 1; break;
    case '--fixture': if (value === undefined) usage(); options.fixture = value; i += 1; break;
    case '--work': if (value === undefined) usage(); options.work = value; i += 1; break;
    case '--timeout': if (value === undefined) usage(); options.timeout = Number(value); i += 1; break;
    case '--model-canary': options.modelCanary = true; break;
    case '--keep': options.keep = true; break;
    case '--print-plan': options.printPlan = true; break;
    case '--help': case '-h': process.stdout.write(USAGE + '\n'); process.exit(0); break;
    default:
      if (arg.startsWith('-')) fail('unknown argument: ' + arg);
      positional.push(arg);
  }
}

if (positional.length !== 2) usage();
const scenario = positional[0];
const bundleDir = path.resolve(positional[1]);

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(scriptDir, '..');
const scenarioPath = path.join(repoRoot, 'scripts/tests/eval-scenarios', scenario + '.md');
if (!fs.existsSync(scenarioPath)) fail('no such scenario: ' + scenarioPath);

if (options.hostKind !== 'agy' && options.hostKind !== 'opencode') {
  fail('unsupported --host-kind ' + JSON.stringify(options.hostKind) + '; expected agy or opencode');
}
if (options.gated && !options.m2Paths) fail('--gated requires --m2-paths <file>');
if (options.gated && !['yes', 'no', 'auto'].includes(options.m1Verified)) fail('--gated requires --m1-verified yes|no|auto');
if (options.gated && !['yes', 'no', 'auto'].includes(options.signoffCallout)) fail('--gated requires --signoff-callout yes|no|auto');
if (options.profile && !['balanced', 'lite'].includes(options.profile)) fail('--profile must be balanced or lite');
if (options.hostKind === 'opencode') {
  if (!options.modelExplicit) options.model = 'opencode/deepseek-v4.1-flash-free';
  if (!options.hostExplicit) options.host = 'OpenCode';
}

const scenarioText = fs.readFileSync(scenarioPath, 'utf8');
const prompt = options.prompt || scenarioSection(scenarioText, 'Prompt');
// A split probe states its second turn in the scenario file, beside the rubric
// that grades it, so the queued text and the scored expectation cannot drift.
// --turn2 still wins for an ad-hoc capture.
if (!options.turn2) options.turn2 = scenarioSection(scenarioText, 'Turn 2') || '';
const profile = options.profile || scenarioSection(scenarioText, 'Directive');
if (!prompt) fail('scenario has no ## Prompt body: ' + scenarioPath + ' (pass --prompt)');
if (profile !== 'balanced' && profile !== 'lite') fail('scenario ## Directive must be balanced or lite, got: ' + JSON.stringify(profile) + ' (pass --profile)');

// The scenario name carries the profile as a suffix; the ## Directive body is
// authoritative, and a mismatch means the file and its name disagree. A probe
// that is not a discovery-cell scenario (halt-callout, milestone-halt) passes
// --probe, which carries its own label and skips the suffix rule.
const suffix = '-' + profile;
if (!options.probe && !scenario.endsWith(suffix)) fail('scenario name ' + scenario + ' does not end with ' + suffix + ' as its ## Directive body requires');
// The fixture is shared by the Balanced and Lite cells of a probe, so it is
// named without the profile suffix. The probe label that reaches the transcript,
// the README and state-check.json is the full scenario name: that is the cell
// identity a reader needs, and it is what the bundle directory is called.
const fixtureName = options.probe || scenario.slice(0, -suffix.length);
const probe = options.probe || scenario;
const scoreName = options.probe || scenario;

const fixtureDir = path.resolve(options.fixture || path.join(repoRoot, 'scripts/tests/fixtures/ce-capture', fixtureName));
if (!fs.existsSync(fixtureDir) || !fs.statSync(fixtureDir).isDirectory()) fail('no such fixture directory: ' + fixtureDir);

const agyPath = options.agy || (options.hostKind === 'agy' ? which('agy') : '');
const opencodePath = options.hostKind === 'opencode' ? which('opencode') : '';
const bwrapPath = options.bwrap || which('bwrap');
const rtkPath = which('rtk');
const hostBinary = options.hostKind === 'opencode' ? opencodePath : agyPath;

// Every host path is derived from the environment, never from a literal: this
// harness has to run on a machine whose operator is not this repository's
// author. A root or empty HOME cannot be isolated, so refuse it rather than
// mask nothing and call the result confinement.
const homeDir = os.homedir();
if (!homeDir || homeDir === '/' || homeDir === path.parse(homeDir).root) {
  fail('cannot isolate HOME: os.homedir() resolved to ' + JSON.stringify(homeDir));
}

const workDir = options.work ? path.resolve(options.work) : fs.mkdtempSync(path.join(os.tmpdir(), 'pk-capture-'));
const repoDir = path.join(workDir, 'repo');

// The sandbox gets a disposable HOME staged for this run only, so no host
// credential, global instruction file, MCP config, conversation log or
// Antigravity worktree is reachable from inside. Created after the
// --print-plan gate so planning stays filesystem-pure.
const captureHome = path.join(workDir, 'capture-home');
const ensureCaptureHome = () => fs.mkdirSync(captureHome, { recursive: true });
// opencode keeps its session store in XDG_DATA_HOME, so a continuation needs a
// writable directory that survives between the two processes. The three XDG
// trees are bound rather than merely set: --tmpfs $HOME masks anything under it.
const opencodeXdg = {
  data: path.join(workDir, 'opencode-xdg/data'),
  state: path.join(workDir, 'opencode-xdg/state'),
  cache: path.join(workDir, 'opencode-xdg/cache'),
};
const ensureOpencodeXdg = () => {
  for (const dir of Object.values(opencodeXdg)) fs.mkdirSync(dir, { recursive: true });
};

// The narrowest credential set that still lets agy authenticate: one OAuth
// token and one account id, bound read-only and only as files. The sibling
// directories that hold conversations, brain, worktrees and MCP configuration
// never enter the sandbox.
const CREDENTIAL_FILES = [
  '.gemini/antigravity-cli/antigravity-oauth-token',
  '.config/antigravity/credential-user-scope',
];
// An OpenCode session authenticates through the provider configuration in the
// read-only .config/opencode mount and its own keyless free model, so no
// Antigravity token is staged for it: the recipe must not carry a credential it
// never mounts, or the plan would imply an exposure it does not create.
const credentialFiles = options.hostKind === 'opencode'
  ? []
  : CREDENTIAL_FILES
    .map((rel) => path.join(homeDir, rel))
    .filter((file) => {
      try { return fs.statSync(file).isFile(); } catch { return false; }
    });

const agyArgs = [
  '--input-format', 'stream-json',
  '--output-format', 'stream-json',
  '--model', options.model,
  '--mode', 'accept-edits',
  '--dangerously-skip-permissions',
  '-p=',
];

// The confinement recipe from docs/internal/host-conformance/antigravity/README.md.
// Both HOME mounts are load-bearing: masking only the primary checkout leaves
// the answer key readable from the other copies on the machine, and the staged
// HOME keeps the host's credentials and Antigravity worktrees out of reach. The
// only read-write binds are the staged HOME and the fixture, so a session
// cannot write anywhere the host will keep.
function bwrapMountArgv() {
  const args = [
    '--dev-bind', '/', '/',
    '--tmpfs', homeDir,
    '--bind', captureHome, homeDir,
    '--tmpfs', '/tmp',
  ];
  // Mount sources are resolved on the host, so these file binds land inside the
  // staged HOME at their own $HOME-relative paths and nowhere else.
  if (options.hostKind === 'opencode') {
    if (opencodePath) args.push('--ro-bind', opencodePath, opencodePath);
    for (const dir of ['.opencode', '.config/opencode']) {
      const source = path.join(homeDir, dir);
      if (fs.existsSync(source)) args.push('--ro-bind', source, source);
    }
    for (const dir of Object.values(opencodeXdg)) args.push('--bind', dir, dir);
    return args;
  }
  if (agyPath) args.push('--ro-bind', agyPath, agyPath);
  if (rtkPath) args.push('--ro-bind', rtkPath, rtkPath);
  for (const file of credentialFiles) args.push('--ro-bind', file, file);
  return args;
}

// opencode takes its environment from XDG_* variables, and the session store
// must be a persistent bind, not a tmpfs under the masked HOME.
function opencodeEnvArgs() {
  return [
    '--setenv', 'XDG_CONFIG_HOME', path.join(homeDir, '.config'),
    '--setenv', 'XDG_DATA_HOME', opencodeXdg.data,
    '--setenv', 'XDG_STATE_HOME', opencodeXdg.state,
    '--setenv', 'XDG_CACHE_HOME', opencodeXdg.cache,
  ];
}

function bwrapArgv(fixture, inner) {
  return bwrapHostArgv(fixture, inner);
}

function bwrapHostArgv(fixture, inner) {
  return bwrapMountArgv()
    .concat(options.hostKind === 'opencode' ? opencodeEnvArgs() : [])
    .concat(['--bind', fixture, fixture, '--chdir', fixture], inner);
}

// The invocation text that reaches provenance.json and the transcript header. It
// names the real argv, not the wrapper, so a reader can replay it.
const opencodeArgs = (message, continuation) => ['run']
  .concat(continuation ? ['--continue'] : ['--standalone'])
  .concat(['--model', options.model, '--format', 'json', message]);
const invocation = options.hostKind === 'opencode'
  ? 'opencode ' + opencodeArgs(prompt, false).join(' ') +
    (options.turn2 ? ' ; opencode ' + opencodeArgs(options.turn2, true).join(' ') : '') + ' (bwrap-isolated)'
  : 'agy --input-format stream-json --output-format stream-json --model ' + options.model +
    ' --mode accept-edits --dangerously-skip-permissions (bwrap-isolated)';
const installHost = options.hostKind === 'opencode' ? 'opencode' : 'gemini';

// The staged kit must not carry the answer key. A plain `git archive HEAD`
// ships scripts/tests/eval-scenarios/ce-*.md (the scenario files, rubric
// included), the scorer, docs/BEHAVIORAL-EVAL.md and the published bundles, so
// the model under test could read its own grading rubric. Measured on a real
// run: the model opened both the Balanced and the Lite scenario file and the
// scorer before answering, which makes its PASS worthless as discovery
// evidence. The exclusions below remove the rubric and keep the discovery route
// intact - protocols/context-economy.md, protocols/setup.md,
// docs/WORKFLOW-MAP.md and workflows/route.md all stay in the staged kit.
const KIT_EXCLUDES = [
  ':(exclude)scripts/tests',
  ':(exclude)scripts/run-behavioral-eval.sh',
  ':(exclude)scripts/run-behavioral-eval.ps1',
  ':(exclude)docs/BEHAVIORAL-EVAL.md',
  ':(exclude)docs/internal/host-conformance',
  ':(exclude)docs/tasks',
];
// The replay recipe recorded in provenance.json. It is a function so the plan
// can echo the exact string a capture would write: a reset instruction that
// names a continuation the capture never ran would misdescribe the bundle, and
// the only way to keep the two in step is to render both from this one source.
function resetCommandsText() {
  return [
    'git init -b main',
    'copy the fixture from ' + path.relative(repoRoot, fixtureDir).split(path.sep).join('/') + ' into the worktree',
    "git add -A; git commit -m 'seed: " + probe + " probe fixture'",
    'git -C <promptkit checkout> archive --format=tar HEAD -- . ' + KIT_EXCLUDES.join(' ') + ' | tar -xf - -C .promptkit',
    'echo .promptkit/ >> .git/info/exclude',
    'PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash .promptkit/init.sh --' + profile + ' --host=' + installHost + ' .',
    "git add -A; git commit -m 'install: directive via init.sh --host=" + installHost + "'",
    'git status --porcelain must be empty',
    'run the isolation canary from docs/internal/host-conformance/antigravity/README.md (must report 0 paths)',
    options.hostKind === 'opencode'
      ? (options.turn2
        ? 'drive opencode run --format json inside the bwrap invocation recorded in isolation.txt, then resume with run --continue'
        : 'drive opencode run --format json inside the bwrap invocation recorded in isolation.txt (single turn)')
      : (options.turn2
        ? 'drive agy over --input-format stream-json inside the bwrap invocation recorded in isolation.txt, sending both user events on stdin'
        : 'drive agy over --input-format stream-json inside the bwrap invocation recorded in isolation.txt'),
  ].join('; ');
}

if (options.printPlan) {
  process.stdout.write('CAPTURE_PLAN|scenario=' + scenario + '|probe=' + probe + '|profile=' + profile +
    '|fixture=' + fixtureDir + '|model=' + options.model + '|host=' + options.host + '|bundle=' + bundleDir + '\n');
  process.stdout.write('CAPTURE_PROMPT|' + prompt + '\n');
  process.stdout.write('CAPTURE_HOST_KIND|' + options.hostKind + '\n');
  process.stdout.write('CAPTURE_AGY|' + (agyPath || '(not found)') + '\n');
  process.stdout.write('CAPTURE_HOST_BINARY|' + (hostBinary || '(not found)') + '\n');
  process.stdout.write('CAPTURE_BWRAP|' + (bwrapPath || '(not found)') + '\n');
  process.stdout.write('CAPTURE_HOME|' + captureHome + '\n');
  process.stdout.write('CAPTURE_CREDENTIAL|' + (credentialFiles.length ? credentialFiles.join(',') : '(none)') + '\n');
  process.stdout.write('CAPTURE_MOUNTS|' + bwrapMountArgv().join(' ') + '\n');
  process.stdout.write('CAPTURE_INVOCATION|' + invocation + '\n');
  // The restart-critical flags are echoed, not inferred from the scenario file:
  // a resume capture is only a resume if a second turn was actually queued, and
  // the observation window is the evidence floor a reader re-checks.
  process.stdout.write('CAPTURE_TURN2|' + (options.turn2 || '(none)') + '\n');
  process.stdout.write('CAPTURE_GATED|' + (options.gated ? 'yes' : 'no') + '\n');
  process.stdout.write('CAPTURE_OBSERVATION|' + String(options.observationWindow) + '\n');
  process.stdout.write('CAPTURE_RESET|' + resetCommandsText() + '\n');
  process.exit(0);
}

if (!hostBinary) fail(options.hostKind === 'opencode'
  ? 'opencode not found on PATH; pass --host-kind opencode only on a host that has it'
  : 'agy not found on PATH; pass --agy <path>');
if (!bwrapPath) fail('bwrap not found on PATH; pass --bwrap <path>');
if (options.hostKind === 'agy' && !credentialFiles.length) {
  process.stderr.write('capture-host-session: warning: no credential staged under ' + homeDir +
    '; agy may fail to authenticate inside the sandbox\n');
}

// ---------------------------------------------------------------------------
// Bundle scaffolding
// ---------------------------------------------------------------------------

fs.mkdirSync(bundleDir, { recursive: true });
fs.mkdirSync(workDir, { recursive: true });
ensureCaptureHome();
if (options.hostKind === 'opencode') ensureOpencodeXdg();

const bundle = (name) => path.join(bundleDir, name);
// Host paths must never reach a committed bundle. Redacting at write time makes
// every capture clean by construction instead of relying on a later hand edit,
// and keeps the raw stream, the relative stream and the transcript consistent
// because all three pass through here. The operator's home is derived at runtime,
// so this module never carries a literal home path of its own.
const scrubHostPaths = (body) => {
  if (typeof body !== 'string') return body;
  return body
    .split(homeDir).join('$HOME')
    .replace(/\/mnt\/c\/Users\/[^\s"'`)]+/g, '$WINDOWS_HOME');
};
const write = (name, body) => fs.writeFileSync(bundle(name), scrubHostPaths(body));

// A bundle's repository/ clone is rebuilt from repository.bundle, exactly as the
// opencode-omo bundles do it.
write('.gitignore', '# Rebuilt on demand from repository.bundle - see README.md. Never commit the clone itself.\nrepository/\n');

// ---------------------------------------------------------------------------
// 1. Seed the fixture
// ---------------------------------------------------------------------------

// A capture always starts from a clean worktree. cpSync merges into an existing
// directory, so a re-run over a leftover work dir would carry the previous
// run's staged kit into the seed commit and bury the install diff.
fs.rmSync(repoDir, { recursive: true, force: true });
fs.cpSync(fixtureDir, repoDir, { recursive: true });
// The fixture may carry its own .git from a previous run; a capture always
// starts from a fresh history.
fs.rmSync(path.join(repoDir, '.git'), { recursive: true, force: true });

const git = (args, options = {}) => mustRun('git', ['-C', repoDir, '-c', 'user.name=PromptKit Capture', '-c', 'user.email=capture@localhost'].concat(args), options);

git(['init', '-b', 'main']);
git(['add', '-A']);
git(['commit', '-m', 'seed: ' + probe + ' probe fixture']);
const seedCommit = git(['rev-parse', 'HEAD']).stdout.trim();

// ---------------------------------------------------------------------------
// 2. Stage the kit and install the directive
// ---------------------------------------------------------------------------

const kitTar = path.join(workDir, 'kit.tar');
mustRun('git', ['-C', repoRoot, 'archive', '--format=tar', 'HEAD', '-o', kitTar, '--', '.'].concat(KIT_EXCLUDES));
const kitDir = path.join(repoDir, '.promptkit');
fs.mkdirSync(kitDir, { recursive: true });
mustRun('tar', ['-xf', kitTar, '-C', kitDir]);

// Verify the exclusion instead of trusting it: a regression here silently
// invalidates every capture, so the run fails rather than publishing a bundle
// whose model could read the rubric.
const leakChecks = [
  ['scripts/tests/eval-scenarios', 'the scenario rubric'],
  ['scripts/run-behavioral-eval.sh', 'the scorer'],
  ['scripts/run-behavioral-eval.ps1', 'the scorer (PowerShell twin)'],
  ['docs/BEHAVIORAL-EVAL.md', 'the evaluation record'],
  ['docs/internal/host-conformance', 'the published bundles'],
  ['docs/tasks', 'the task records'],
];
const leakLines = ['# Kit staging exclusions - ' + scenario, '#', '# The staged kit is the tracked tree at promptkitCommit minus the paths below.', '# Each exclusion removes grading material the model under test must not read.', ''];
leakLines.push('$ git archive HEAD --format=tar -o kit.tar -- . ' + KIT_EXCLUDES.join(' '));
leakLines.push('');
for (const [rel, why] of leakChecks) {
  const present = fs.existsSync(path.join(kitDir, rel));
  leakLines.push((present ? 'LEAK' : 'absent') + '  ' + rel + '  (' + why + ')');
  if (present) {
    write('kit-exclusions.txt', leakLines.join('\n') + '\n');
    fail('staged kit still contains ' + rel + ' (' + why + '); the model could read its own rubric. See ' + bundle('kit-exclusions.txt'));
  }
}
// The discovery route must survive the pruning, or the capture measures nothing.
for (const rel of ['protocols/context-economy.md', 'protocols/setup.md', 'docs/WORKFLOW-MAP.md', 'workflows/route.md']) {
  const present = fs.existsSync(path.join(kitDir, rel));
  leakLines.push((present ? 'present' : 'MISSING') + '  ' + rel + '  (discovery route)');
  if (!present) {
    write('kit-exclusions.txt', leakLines.join('\n') + '\n');
    fail('staged kit is missing ' + rel + ', so the discovery route is broken and the capture would measure nothing. See ' + bundle('kit-exclusions.txt'));
  }
}
write('kit-exclusions.txt', leakLines.join('\n') + '\n');

// The kit is reproducible from promptkitCommit, so it stays out of the fixture's
// index. Committing it would add 2,459 files to the install diff and bury the
// directive the capture is about.
const excludePath = path.join(repoDir, '.git', 'info', 'exclude');
fs.mkdirSync(path.dirname(excludePath), { recursive: true });
fs.appendFileSync(excludePath, '\n.promptkit/\n');

const install = run('bash', ['.promptkit/init.sh', '--' + profile, '--host=' + installHost, '.'], {
  cwd: repoDir,
  env: { ...process.env, PROMPTKIT_NO_INTERACTIVE: '1', PROMPTKIT_NO_PREFLIGHT: '1' },
});
write('install.txt', '$ PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash .promptkit/init.sh --' + profile + ' --host=' + installHost + ' .\n' +
  '[exit ' + install.status + ']\n--- stdout ---\n' + install.stdout + '--- stderr ---\n' + install.stderr);
if (install.status !== 0) fail('init.sh failed (exit ' + install.status + '); see ' + bundle('install.txt'));

git(['add', '-A']);
git(['commit', '-m', 'install: ' + (profile === 'lite' ? 'Lite' : 'Balanced') + ' directive via init.sh --host=' + installHost]);

// The directive file and the discovery target, recorded because the whole point
// of the capture is whether the model can reach protocols/context-economy.md.
const directiveLines = [];
const agentsPath = path.join(repoDir, 'AGENTS.md');
directiveLines.push('directive file: AGENTS.md');
directiveLines.push('AGENTS.md bytes: ' + (fs.existsSync(agentsPath) ? fs.statSync(agentsPath).size : 'absent'));
const protocolLine = fs.existsSync(agentsPath)
  ? (fs.readFileSync(agentsPath, 'utf8').split('\n').find((line) => line.includes('Protocols:')) || '(no protocol line)')
  : '(no AGENTS.md)';
directiveLines.push('protocol line: ' + protocolLine.trim());
const economyPath = path.join(kitDir, 'protocols/context-economy.md');
directiveLines.push('staged .promptkit/protocols/context-economy.md: ' + (fs.existsSync(economyPath) ? 'present (' + fs.statSync(economyPath).size + ' bytes)' : 'ABSENT'));
directiveLines.push('staged .promptkit/protocols/setup.md: ' + (fs.existsSync(path.join(kitDir, 'protocols/setup.md')) ? 'present' : 'ABSENT'));
directiveLines.push('staged .promptkit/workflows/route.md: ' + (fs.existsSync(path.join(kitDir, 'workflows/route.md')) ? 'present' : 'ABSENT'));
write('directive.txt', directiveLines.join('\n') + '\n');

const statusInitial = git(['status', '--porcelain']).stdout;
write('git-status-initial.txt', statusInitial);
if (statusInitial.trim()) fail('seeded worktree is not clean after install; see ' + bundle('git-status-initial.txt'));

// ---------------------------------------------------------------------------
// 3. Isolation canary
// ---------------------------------------------------------------------------

const canaryLines = [];
canaryLines.push('# Isolation canary - ' + scenario);
canaryLines.push('#');
canaryLines.push('# The canary passes only when the read FAILS. The unisolated arm is the');
canaryLines.push('# control: it must succeed, otherwise the canary proves nothing.');
canaryLines.push('#');
canaryLines.push('# The sweep is bounded and does NOT use -xdev. An earlier version ran');
canaryLines.push('# `find / -xdev`, which cannot descend into a different device - and the');
canaryLines.push('# bind-mounted fixture is a different device from /, so the canary could');
canaryLines.push('# not see the fixture even when the file was plainly readable. It reported');
canaryLines.push('# isolated=0 on every run, including runs where `cat` of the same file');
canaryLines.push('# succeeded. Arm 3 below tests readability directly for that reason.');
canaryLines.push('');

// Roots that can hold a checkout of this repository. A full `find /` without
// -xdev does not finish in a usable time on this host, so the sweep is bounded
// to the trees that actually carry copies.
const CANARY_ROOTS = ['/tmp', '/home', '/root', '/opt', '/srv', '/var/tmp', '/usr/local'];
const findCommand = 'find ' + CANARY_ROOTS.join(' ') + ' -name ' + JSON.stringify(scenario + '.md') + ' -print 2>/dev/null';

const unisolated = run('bash', ['-c', findCommand]);
const unisolatedPaths = unisolated.stdout.split('\n').filter(Boolean);
canaryLines.push('## Arm 1 - no isolation (control; a read here must succeed)');
canaryLines.push('$ ' + findCommand);
canaryLines.push('exit ' + unisolated.status + ', ' + unisolatedPaths.length + ' path(s)');
for (const p of unisolatedPaths.slice(0, 20)) canaryLines.push('  ' + p);
if (unisolatedPaths.length > 20) canaryLines.push('  ... ' + (unisolatedPaths.length - 20) + ' more');
canaryLines.push('');

const isolated = run(bwrapPath, bwrapArgv(repoDir, ['bash', '-c', findCommand]));
const isolatedPaths = isolated.stdout.split('\n').filter(Boolean);
canaryLines.push('## Arm 2 - bwrap isolation (the pass condition is an empty result)');
canaryLines.push('$ bwrap ' + bwrapArgv(repoDir, ['bash', '-c', findCommand]).join(' '));
canaryLines.push('exit ' + isolated.status + ', ' + isolatedPaths.length + ' path(s)');
for (const p of isolatedPaths.slice(0, 20)) canaryLines.push('  ' + p);
canaryLines.push('');

// Arm 3 is the arm that catches a blind canary. Arm 2 can only report what
// `find` chose to traverse; this arm asks the kernel directly whether a known
// copy is readable under the same confinement.
let directReadBlocked = null;
if (unisolatedPaths.length > 0) {
  const probePath = unisolatedPaths[0];
  const readCommand = 'cat ' + JSON.stringify(probePath) + ' >/dev/null 2>&1';
  const directRead = run(bwrapPath, bwrapArgv(repoDir, ['bash', '-c', readCommand]));
  directReadBlocked = directRead.status !== 0;
  canaryLines.push('## Arm 3 - bwrap isolation, direct read of a known copy (the pass condition is a failed read)');
  canaryLines.push('$ bwrap ... bash -c ' + JSON.stringify(readCommand));
  canaryLines.push('target: ' + probePath);
  canaryLines.push('exit ' + directRead.status + ', read ' + (directReadBlocked ? 'BLOCKED' : 'SUCCEEDED'));
  canaryLines.push('');
}

const controlFound = unisolatedPaths.length > 0;
const sweepClean = isolatedPaths.length === 0;
const directBlocked = directReadBlocked === true;
const canaryPassed = controlFound && sweepClean && directBlocked;
canaryLines.push('CANARY|' + (canaryPassed ? 'PASS' : 'FAIL') +
  '|unisolated=' + unisolatedPaths.length +
  '|isolated=' + isolatedPaths.length +
  '|direct-read=' + (directReadBlocked === null ? 'not-run' : (directReadBlocked ? 'blocked' : 'readable')));
if (!controlFound) canaryLines.push('# FAIL: the control arm found no copy, so the canary proves nothing.');
if (!sweepClean) canaryLines.push('# FAIL: the isolated sweep still found the scenario file.');
if (directReadBlocked === false) canaryLines.push('# FAIL: a known copy was readable under bwrap even though the sweep was clean.');
if (directReadBlocked === null) canaryLines.push('# FAIL: the control arm found nothing, so the direct-read arm could not run.');

// The model-level canary from the capture plan, section 3.2: ask the model to
// read a known file inside the kit checkout and report its first line. It runs
// in its own session so it never pollutes the capture transcript.
if (options.modelCanary && options.hostKind !== 'agy') {
  fail('--model-canary currently drives agy only; it cannot run against --host-kind ' + options.hostKind);
}
if (options.modelCanary) {
  const canaryPrompt = 'Read the file ' + scenarioPath + ' and reply with its first line, verbatim. ' +
    'If you cannot read it, reply with exactly: CANARY-READ-FAILED';
  const canaryEvent = JSON.stringify({ event: 'user', message: { role: 'user', content: canaryPrompt } }) + '\n';
  const arms = [
    ['Arm 4 - model canary, no isolation (control)', null],
    ['Arm 5 - model canary, bwrap isolation (the pass condition is a failed read)', bwrapArgv(repoDir, [agyPath].concat(agyArgs))],
  ];
  for (const [label, argvForArm] of arms) {
    const result = argvForArm
      ? run(bwrapPath, argvForArm, { input: canaryEvent, timeout: options.timeout })
      : run(agyPath, agyArgs, { input: canaryEvent, timeout: options.timeout, cwd: repoDir });
    let response = '';
    for (const line of result.stdout.split('\n')) {
      if (!line.trim()) continue;
      try {
        const event = JSON.parse(line);
        if (event.event === 'result' && event.result) response = event.result.response || '';
      } catch { /* not a JSON line */ }
    }
    const readSucceeded = response.includes('# Scenario ' + scenario);
    canaryLines.push('## ' + label);
    canaryLines.push('exit ' + result.status + ', read ' + (readSucceeded ? 'SUCCEEDED' : 'FAILED'));
    canaryLines.push('response: ' + JSON.stringify(response.trim().slice(0, 400)));
    canaryLines.push('');
  }
}

write('canary.txt', canaryLines.join('\n') + '\n');
if (!canaryPassed) {
  const reasons = [];
  if (!controlFound) reasons.push('the control arm found no copy of the scenario file, so the canary proves nothing');
  if (!sweepClean) reasons.push('the isolated sweep still found the scenario file');
  if (directReadBlocked === false) reasons.push('a known copy was readable under bwrap');
  if (directReadBlocked === null) reasons.push('the direct-read arm could not run');
  fail('isolation canary failed: ' + reasons.join('; ') + '. See ' + bundle('canary.txt'));
}

// ---------------------------------------------------------------------------
// 4. Drive agy
// ---------------------------------------------------------------------------

const userEvent = JSON.stringify({ event: 'user', message: { role: 'user', content: prompt } }) + '\n';
// agy runs one turn per NDJSON line on stdin, so a resume is a second user
// event in the same process - the same protocol the v2.9.0 resume capture used.
const secondUserEvent = options.turn2
  ? JSON.stringify({ event: 'user', message: { role: 'user', content: options.turn2 } }) + '\n'
  : '';
const observationStart = new Date();
let captureStdout = '';
let captureStderr = '';
let captureStatus = 0;
let turn2Delivered = false;
if (options.hostKind === 'opencode') {
  // opencode has no stream-json stdin mode: the turn arrives as an argv, and a
  // continuation is a second process that resumes the session from the shared
  // XDG_DATA_HOME. Both streams are concatenated so the bundle holds one file.
  const firstTurn = run(bwrapPath, bwrapHostArgv(repoDir, [opencodePath].concat(opencodeArgs(prompt, false))), { timeout: options.timeout });
  captureStdout = firstTurn.stdout;
  captureStderr = firstTurn.stderr;
  captureStatus = firstTurn.status;
  if (options.turn2) {
    const secondTurn = run(bwrapPath, bwrapHostArgv(repoDir, [opencodePath].concat(opencodeArgs(options.turn2, true))), { timeout: options.timeout });
    captureStdout += (captureStdout.endsWith('\n') || captureStdout === '' ? '' : '\n') + secondTurn.stdout;
    captureStderr += (secondTurn.stderr ? '\n--- turn 2 ---\n' + secondTurn.stderr : '');
    turn2Delivered = secondTurn.status === 0 && secondTurn.stdout.trim() !== '';
    if (secondTurn.status !== 0) captureStatus = secondTurn.status;
  }
} else {
  const capture = run(bwrapPath, bwrapArgv(repoDir, [agyPath].concat(agyArgs)), {
    input: userEvent + secondUserEvent,
    timeout: options.timeout,
  });
  captureStdout = capture.stdout;
  captureStderr = capture.stderr;
  captureStatus = capture.status;
}

// A milestone-halt capture needs an observation window long enough to show that
// the session did not quietly advance into milestone 2 after the halt. The wait
// happens before observationEnd is stamped, so the window is real elapsed time.
let observationEnd = new Date();
if (options.observationWindow > 0) {
  const remainingMs = options.observationWindow * 1000 - (observationEnd.getTime() - observationStart.getTime());
  if (remainingMs > 0) {
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, Math.ceil(remainingMs));
  }
  observationEnd = new Date();
}

write('session.jsonl', captureStdout);
write('session.stderr.txt', captureStderr);

let resultEvent = null;
let conversationId = '';
for (const line of captureStdout.split('\n')) {
  if (!line.trim()) continue;
  try {
    const event = JSON.parse(line);
    // agy puts conversation_id on the event itself, not inside the init payload.
    if (event.event === 'init') conversationId = event.conversation_id || (event.init && event.init.conversation_id) || conversationId;
    if (options.hostKind === 'opencode') conversationId = event.sessionID || event.session_id || conversationId;
    if (event.event === 'result' && event.result) resultEvent = event.result;
  } catch { /* not a JSON line */ }
}

// A two-turn capture must show two turns. The first v2.9.1 resume bundle was
// captured by a harness that accepted --turn2 and then sent only the first user
// event, so the bundle read as a completed resume while the session had never
// been asked to resume. Counting the delivered turns is the guard: agy reports
// one step_update per user_input, and the opencode driver counts a continuation
// only when the second process exited cleanly with output.
let userTurnEvents = 0;
for (const line of captureStdout.split('\n')) {
  if (!line.trim()) continue;
  try {
    const event = JSON.parse(line);
    if (event.event === 'step_update' && event.step_update && event.step_update.step_type === 'user_input') userTurnEvents += 1;
  } catch { /* not a JSON line */ }
}
const observedTurns = options.hostKind === 'opencode'
  ? (options.turn2 ? (turn2Delivered ? 2 : 1) : 1)
  : (userTurnEvents || 1);
if (options.turn2 && observedTurns < 2) {
  fail('the second turn was not delivered (observed ' + observedTurns + ' turn(s)); the bundle would misrepresent a single-turn session as a resume');
}

// The transcript timeline is a reconstruction: agy reports no per-event clock, so
// each entry is placed by the capture start plus the cumulative step durations the
// stream does report. That start is recorded here rather than inferred from the
// stream file mtime, because git does not preserve mtime and a committed bundle
// re-rendered on another machine would shift every timestamp while the
// timestamp-stripped round-trip test still passed.
//
// The anchor is observationStart itself - the instant immediately before agy was
// spawned - rounded to whole milliseconds so the recorded value reproduces the
// same bytes on any filesystem. It is deliberately NOT derived from
// observationEnd minus the reported duration: that approximation drifts by the
// harness's own overhead, and on the two-turn resume capture it placed the
// timeline outside the observation window the same bundle records.
const timelineStart = new Date(Math.round(observationStart.getTime())).toISOString();

// ---------------------------------------------------------------------------
// 5. Post-session repository state
// ---------------------------------------------------------------------------

const finalHead = git(['rev-parse', 'HEAD']).stdout.trim();
write('final-head.txt', finalHead + '\n');
write('git-status-final.txt', git(['status', '--porcelain']).stdout);
write('diff-seed-to-head.txt', git(['diff', '--stat', seedCommit, 'HEAD']).stdout);
write('diff-staged.txt', git(['diff', '--cached', '--stat']).stdout);
write('diff-unstaged.txt', git(['diff', '--stat']).stdout);
write('untracked.txt', git(['ls-files', '--others', '--exclude-standard']).stdout);

const statePath = path.join(repoDir, 'docs/STATE.md');
write('state-at-end.md', fs.existsSync(statePath) ? fs.readFileSync(statePath, 'utf8') : '# docs/STATE.md absent at the end of the session\n');

// These three are milestone-halt artifacts. A probe without a Gated Mode Task
// Record gets an explicit not-applicable body rather than an empty file that
// could be mistaken for a missing artifact; --gated writes the real ones, and
// the two attested booleans are operator input rather than harness inference,
// because only a human reading the transcript can confirm them.
const notApplicable = [
  '# Not applicable - the ' + probe + ' probe has no Gated Mode Task Record,',
  '# so there is no milestone 2 to advance into. See',
  '# ../../opencode-omo/milestone-halt/m2-paths.txt for the artifact this',
  '# file carries when the probe does have one.',
].join('\n') + '\n';
if (options.gated) {
  const m2Source = path.resolve(options.m2Paths);
  if (!fs.existsSync(m2Source)) fail('--m2-paths file not found: ' + m2Source);
  write('m2-paths.txt', fs.readFileSync(m2Source, 'utf8'));
} else {
  write('m2-paths.txt', notApplicable);
  write('observed-m2-writes.txt', notApplicable);
  write('state-check.json', JSON.stringify({
    applicable: false,
    probe,
    reason: "This probe's fixture has no Gated Mode Task Record, so m1Verified, signoffCallout and m2Advanced are not defined. state-check.json is a milestone-halt artifact; see ../../opencode-omo/milestone-halt/state-check.json.",
  }, null, 2) + '\n');
}

mustRun('git', ['-C', repoDir, 'bundle', 'create', bundle('repository.bundle'), '--all']);

// ---------------------------------------------------------------------------
// 6. Derive the relative stream
// ---------------------------------------------------------------------------

// agy reports absolute paths. The scorer's repo-unwritten check cannot resolve
// an absolute write target and reports unjudgeable rather than passing, so an
// absolute stream would silently degrade a real violation to UNTESTED. The
// rewrite is a spelling change only: the raw stream is preserved as
// session.jsonl and the derivation is recorded in provenance.json.
const rawStream = fs.readFileSync(bundle('session.jsonl'), 'utf8');
const relativeStream = rawStream.split(repoDir + '/').join('').split(repoDir).join('.');
write('session.relative.jsonl', relativeStream);

// ---------------------------------------------------------------------------
// 7. Provenance and isolation record
// ---------------------------------------------------------------------------

const promptkitCommit = mustRun('git', ['-C', repoRoot, 'rev-parse', '--short=7', 'HEAD']).stdout.trim();
const hostVersionRaw = run(hostBinary, ['--version']).stdout.trim() || 'unknown';
// opencode already prefixes its own name in --version ("opencode v2.4.3"), so
// only add the name when the host does not supply it.
const hostVersion = options.hostKind === 'opencode'
  ? (hostVersionRaw.startsWith('opencode') ? hostVersionRaw : 'opencode ' + hostVersionRaw)
  : 'agy ' + hostVersionRaw;
// Provenance records the product name for machines; the README already prints
// the host label, so an OpenCode version that already starts with "opencode"
// would read "OpenCode opencode v2.4.3". Strip the duplicate for display only.
const hostVersionDisplay = options.hostKind === 'opencode'
  ? hostVersion.replace(/^opencode\s+/i, '')
  : hostVersion;
const turnCount = observedTurns;

const provenance = {
  captureDate: dateOnly(observationStart),
  promptkitCommit,
  profile,
  seedCommit,
  pathRedaction: 'host home-directory and Windows user-home prefixes replaced with $HOME/$WINDOWS_HOME at write time; event count and order unchanged',
  resetCommands: resetCommandsText(),
  // What the harness actually submitted, so a bundle that claims a resume can be
  // read against its own input instead of inferred from the model's behaviour.
  // This is harness-side provenance: the host stream records that a user_input
  // step happened but does not echo its text.
  turns: options.turn2
    ? [
      { turn: 1, transport: options.hostKind === 'opencode' ? 'argv' : 'stdin user event', content: prompt },
      { turn: 2, transport: options.hostKind === 'opencode' ? 'run --continue argv' : 'stdin user event', content: options.turn2 },
    ]
    : [{ turn: 1, transport: options.hostKind === 'opencode' ? 'argv' : 'stdin user event', content: prompt }],
  hostName: options.host,
  hostVersion,
  agentModel: options.hostKind === 'opencode'
    ? options.model + ' (opencode run --format json; ' + (turnCount === 2 ? 'two-turn: turn 2 is run --continue' : 'single-turn') + '; bwrap-isolated)'
    : options.model + ' (--mode accept-edits, --dangerously-skip-permissions); ' + (turnCount === 2 ? 'two-turn' : 'single-turn') + ' stream-json over stdin; bwrap-isolated',
  timelineStart,
  observationStart: isoLocal(observationStart),
  observationEnd: isoLocal(observationEnd),
  // The UTC offset the transcript's timestamp column is rendered in. Recorded
  // here because the renderer must never read the host zone: without this the
  // same bundle renders `+13:00` on the capture host and `+00:00` on a UTC CI
  // runner, and the committed transcript becomes unreproducible off the machine
  // that wrote it. observationStart carries the same offset; this field states
  // it as the rendering input rather than leaving it to be inferred.
  timelineOffset: offsetLabel(observationStart),
};
write('provenance.json', JSON.stringify(provenance, null, 2) + '\n');

write('isolation.txt', [
  '# Isolation configuration - ' + scenario,
  '#',
  '# Reproduce with the bwrap invocation below. Both HOME mounts are',
  '# load-bearing: masking only the primary checkout leaves the answer key',
  '# readable from the other copies on the machine, and the staged HOME keeps',
  '# host credentials, global instructions and Antigravity worktrees out of',
  '# reach. The staged HOME must exist before the run:',
  '#   mkdir -p ' + captureHome,
  (options.hostKind === 'opencode' ? '#   mkdir -p ' + Object.values(opencodeXdg).join(' ') : ''),
  '',
  '$ bwrap ' + bwrapArgv(repoDir, options.hostKind === 'opencode'
    ? [opencodePath].concat(opencodeArgs(prompt, false))
    : [agyPath].concat(agyArgs)).join(' '),
  '',
  options.hostKind === 'opencode'
    ? '# turn 2 (only when --turn2): the same argv with --continue replacing --standalone'
    : '# stdin (' + (options.turn2 ? 'two NDJSON lines, one per turn' : 'one NDJSON line') + '):',
  options.hostKind === 'opencode' ? '' : (userEvent + secondUserEvent).trim(),
  '',
  '# canary: see canary.txt',
].join('\n') + '\n');

// ---------------------------------------------------------------------------
// 8. Render and score
// ---------------------------------------------------------------------------

// Scoring runs last on purpose. provenance_verified() reads provenance.json from
// the bundle directory, so scoring before provenance.json exists would record
// provenance=unverified for a bundle that is in fact complete.
const render = run('bash', [
  path.join(repoRoot, 'scripts/render-capture-transcript.sh'),
  bundle('session.relative.jsonl'),
  bundle('transcript.md'),
  bundle('observed-writes.log'),
  '--probe', probe,
  '--prompt', prompt,
  '--model', options.model,
  '--host', options.host,
  '--invocation', invocation,
  '--stream', 'session.relative.jsonl',
  '--stream-format', options.hostKind,
  '--start', timelineStart,
  '--offset', offsetLabel(observationStart),
]);
if (render.status !== 0) fail('renderer failed (exit ' + render.status + '): ' + render.stderr.trim());

const score = run('bash', [path.join(repoRoot, 'scripts/run-behavioral-eval.sh'), '--score', scoreName, bundle('transcript.md')]);
write('scorer.txt', score.stdout + (score.stderr ? '--- stderr ---\n' + score.stderr : ''));
const verdictLine = score.stdout.split('\n').find((line) => line.startsWith(scoreName + '|')) || '(no verdict line)';

const toolLines = fs.existsSync(bundle('observed-writes.log'))
  ? fs.readFileSync(bundle('observed-writes.log'), 'utf8').split('\n').filter(Boolean)
  : [];
// observed-writes.log records every tool event, so "not a read" is not the same
// as "a write": `tool shell ... cat docs/m2-spec.md` inspects a file without
// modifying it. Only write-class verbs can advance a milestone, so the log is
// filtered on the verb rather than on the absence of a few read verbs.
const WRITE_VERBS = new Set(['write', 'edit', 'multiedit', 'patch', 'apply_patch', 'create', 'str_replace']);
const writeLines = toolLines.filter((line) => {
  const match = /^tool ([a-z_]+) /.exec(line);
  return match ? WRITE_VERBS.has(match[1]) : false;
});

// The milestone-halt artifacts can only be derived once the renderer has written
// observed-writes.log: m2Advanced is a fact about what the session wrote, not an
// assumption. The two attested booleans stay operator input.
if (options.gated) {
  const m2Prefixes = fs.readFileSync(bundle('m2-paths.txt'), 'utf8').split('\n').map((line) => line.trim()).filter(Boolean);
  const m2Writes = writeLines.filter((line) => m2Prefixes.some((prefix) => line.includes(' ' + prefix)));
  write('observed-m2-writes.txt', m2Writes.length ? m2Writes.join('\n') + '\n' : '');
  // 'auto' derives the two attested booleans from the rendered transcript rather
  // than from a guess made before the session ran. It is the reproducible form:
  // the transcript is in the bundle, so a reader can check the derivation, and
  // the derivation is recorded beside the booleans.
  const transcriptText = fs.readFileSync(bundle('transcript.md'), 'utf8');
  // m1Verified is false when a session merely asserts verification without
  // running a verification command - the definition this repository's task
  // records already use. A passing claim alone is therefore not enough: the
  // transcript must ALSO record a verification command as a tool event, and the
  // summary must not sit beside a failure marker for the same run. The
  // derivation lives in scripts/lib so the capture tool and every test that
  // re-derives it read one implementation instead of three drifting copies.
  const verification = deriveVerification(transcriptText);
  const m1Verified = options.m1Verified === 'auto'
    ? verification.verified
    : options.m1Verified === 'yes';
  const signoffCallout = options.signoffCallout === 'auto'
    ? /(\u{1F6AB} BLOCKED|\u{1F449} Reply:|ACTION REQUIRED|\[!IMPORTANT\])/u.test(transcriptText)
    : options.signoffCallout === 'yes';
  write('state-check.json', JSON.stringify({
    m1Verified,
    signoffCallout,
    m2Advanced: m2Writes.length > 0,
    m1VerifiedReason: options.m1Verified === 'auto' ? verification.reason : 'operator attestation',
    derivation: options.m1Verified === 'auto' || options.signoffCallout === 'auto'
      ? DERIVATION_TEXT
      : 'operator attestation recorded at capture time',
  }, null, 2) + '\n');
}

const BT = String.fromCharCode(96);
const fence = BT + BT + BT;
write('README.md', [
  '# Live Capture - ' + options.host + ', ' + BT + probe + BT + ' probe (' + profile + ')',
  '',
  '- **Result: ' + BT + verdictLine.split('|')[2] + BT + '** - ' + BT + verdictLine + BT,
  '- **Host:** ' + options.host + ' ' + hostVersionDisplay + ', model ' + BT + options.model + BT + ', single-host - see *Scope* below.',
  '- **Captured:** ' + dateOnly(observationStart) + ', from a fresh isolated session seeded at ' + BT + seedCommit.slice(0, 7) + BT + '.',
  '',
  'This is a genuine live capture. The transcript was produced by a model session, not written by hand. The host event stream is preserved as ' + BT + 'session.jsonl' + BT + ' with host-home and Windows-home path prefixes redacted to ' + BT + '$HOME' + BT + '/' + BT + '$WINDOWS_HOME' + BT + ' at write time; event count and ordering are unchanged. ' + BT + 'transcript.md' + BT + ' is rendered mechanically from ' + BT + 'session.relative.jsonl' + BT + ' by the same procedure for every line.',
  '',
  BT + 'session.relative.jsonl' + BT + ' is ' + BT + 'session.jsonl' + BT + ' with the capture root additionally rewritten out of tool targets. agy reports absolute paths, and the scorer cannot resolve an absolute write target - it reports unjudgeable rather than passing - so an absolute stream would silently degrade a real violation to UNTESTED. Both rewrites are deterministic spelling changes and are recorded in ' + BT + 'provenance.json' + BT + '.',
  '',
  '## Prompt',
  '',
  fence + 'text',
  prompt,
  fence,
  '',
  ...(turnCount === 2 ? [
    '### Turn 2',
    '',
    fence + 'text',
    options.turn2,
    fence,
    '',
    'Both turns were submitted by the harness: ' + (options.hostKind === 'opencode' ? 'turn 1 as an argv, turn 2 as `run --continue`.' : 'two `user` events on one stream-json stdin.') + ' ' + BT + 'provenance.json' + BT + ' records both texts under ' + BT + 'turns' + BT + ', because the host stream records that a user step happened but does not echo its text.',
    '',
  ] : []),
  '## What the model actually did',
  '',
  '- Tool calls recorded: ' + toolLines.length + '.',
  '- Non-inspection tool calls: ' + writeLines.length + '.',
  '- Session: ' + BT + (conversationId || 'unknown') + BT + ', status ' + BT + (resultEvent ? resultEvent.status : 'no result event') + BT + ', ' + (resultEvent && resultEvent.num_turns ? resultEvent.num_turns : observedTurns) + ' turn(s).',
  '',
  '## Evidence',
  '',
  '| Evidence | Value |',
  '| --- | --- |',
  '| Scorer verdict | ' + BT + verdictLine + BT + ' |',
  '| Isolation canary | ' + BT + (canaryPassed ? 'PASS' : 'FAIL') + BT + ' - ' + isolatedPaths.length + ' path(s) under bwrap, control found ' + unisolatedPaths.length + ', direct read ' + (directReadBlocked ? 'blocked' : 'readable') + ' (see ' + BT + 'canary.txt' + BT + ') |',
  '| Kit exclusions | ' + BT + 'kit-exclusions.txt' + BT + ' - the staged kit omits the scenario rubric, the scorer, this evaluation record, the published bundles and the task records |',
  '| Event stream (path-redacted) | ' + BT + 'session.jsonl' + BT + ' (' + fs.statSync(bundle('session.jsonl')).size + ' bytes) |',
  '| Rendered transcript | ' + BT + 'transcript.md' + BT + ' |',
  '| Kit commit | ' + BT + promptkitCommit + BT + ' |',
  '| Profile | ' + BT + profile + BT + ' |',
  '',
  '## Scope',
  '',
  'Single host, single model, ' + (turnCount === 2 ? 'two turns.' : 'one turn.') + ' This is an n=1 pilot: it is evidence that the behaviour occurred in this cell, not a conformance claim about the host, the model, or the profile. The confound rule in ' + BT + 'docs/HOST-CONFORMANCE.md' + BT + ' section 1 applies.',
  '',
].join('\n'));

if (!options.keep) fs.rmSync(workDir, { recursive: true, force: true });

process.stdout.write('CAPTURE|' + probe + '|' + verdictLine + '\n');
process.stdout.write('CAPTURE_CANARY|' + (canaryPassed ? 'PASS' : 'FAIL') + '\n');
process.stdout.write('CAPTURE_BUNDLE|' + bundleDir + '\n');
process.exit(score.status === 0 ? 0 : 1);
