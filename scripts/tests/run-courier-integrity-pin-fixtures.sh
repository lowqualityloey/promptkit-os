#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
HELPER="$REPO_ROOT/scripts/mint-courier-integrity-pin.sh"
SOURCE="$REPO_ROOT/package/bin/promptkit-os.js"
WORKFLOW="$REPO_ROOT/.github/workflows/release-npm.yml"
TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/promptkit-pin.XXXXXX")"
trap 'rm -rf "$TEMP_ROOT"' EXIT

PASS_DIGEST=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
OTHER_DIGEST=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
TARGET="$TEMP_ROOT/package/bin/promptkit-os.js"
mkdir -p "$(dirname "$TARGET")"
cp "$SOURCE" "$TARGET"
printf '{"version":"9.8.7"}\n' > "$TEMP_ROOT/package/package.json"
node -e "const fs=require('node:fs');const p=process.argv[1];let s=fs.readFileSync(p,'utf8');s=s.replace(/^.*\"9\\.8\\.7\":.*\\n/m,'');fs.writeFileSync(p,s)" "$TARGET"

"$HELPER" "$TARGET" 9.8.7 "$PASS_DIGEST"
node - "$TARGET" "$PASS_DIGEST" <<'NODE'
const courier = require(process.argv[2]);
if (courier.TARBALL_SHA256_BY_VERSION['9.8.7'] !== process.argv[3]) process.exit(1);
const args = courier.installerArgs(['--balanced', '/tmp/project'], '9.8.7');
if (args.length !== 3 || args[2] !== '--engine-version=v9.8.7') process.exit(1);
NODE
echo 'PASS|pinned digest exported and courier version forwarded'

before="$(sha256sum "$TARGET" | cut -d' ' -f1)"
"$HELPER" "$TARGET" 9.8.7 "$PASS_DIGEST"
after="$(sha256sum "$TARGET" | cut -d' ' -f1)"
[ "$before" = "$after" ]
echo 'PASS|matching pin unchanged'

if "$HELPER" "$TARGET" 9.8.7 "$OTHER_DIGEST" >/dev/null 2>&1; then
    echo 'FAIL|mismatched pin was accepted' >&2
    exit 1
fi
echo 'PASS|mismatched pin rejected'

PLUS_TARGET="$TEMP_ROOT/plus-package/bin/promptkit-os.js"
mkdir -p "$(dirname "$PLUS_TARGET")"
cp "$SOURCE" "$PLUS_TARGET"
cp "$REPO_ROOT/package/package.json" "$TEMP_ROOT/plus-package/package.json"
"$HELPER" "$PLUS_TARGET" '9.8.7+build.6' "$PASS_DIGEST"
node - "$PLUS_TARGET" "$PASS_DIGEST" <<'NODE'
const courier = require(process.argv[2]);
if (courier.TARBALL_SHA256_BY_VERSION['9.8.7+build.6'] !== process.argv[3]) process.exit(1);
NODE
echo 'PASS|SemVer build metadata pin accepted'

NO_MARKER="$TEMP_ROOT/no-marker.js"
sed '/@pin-insert/d' "$SOURCE" > "$NO_MARKER"
if output="$("$HELPER" "$NO_MARKER" 9.8.7 "$PASS_DIGEST" 2>&1)"; then
    echo 'FAIL|missing marker was accepted' >&2
    exit 1
fi
[[ "$output" == *'integrity pin insertion marker missing or duplicated'* ]]
echo 'PASS|missing marker rejected with a clear error'

for tag in v1.2.3 v2.0.0-rc.1 v3.4.5+build.6; do
    [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]]
done
invalid_tag=v1.2-unsafe
if [[ "$invalid_tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]]; then
    echo 'FAIL|malformed tag accepted' >&2
    exit 1
fi
echo 'PASS|marker-compatible release tags validated'

grep -Fq 'default: true' "$WORKFLOW"
grep -Fq "if: github.event_name == 'release' || (inputs.dry_run == false && github.ref == 'refs/heads/main')" "$WORKFLOW"
grep -Fq "if: github.event_name == 'workflow_dispatch' && inputs.dry_run == true" "$WORKFLOW"
grep -Fq "archive/refs/tags/\$TAG.tar.gz" "$WORKFLOW"
grep -Fq 'Confirm Release Tag Still Targets Checked-Out Commit' "$WORKFLOW"
grep -Fq 'Reject Manual Publish Outside Main' "$WORKFLOW"
grep -Fq '(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?' "$WORKFLOW"
build_metadata_tag=v3.4.5+build.6
if [[ "$build_metadata_tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
    echo 'FAIL|workflow release-tag validation rejects SemVer build metadata' >&2
    exit 1
fi
echo 'PASS|manual dry run skips publish and release tags are checked'


echo '== executable courier policy (disposable archive and stub installers) =='
# The Node block is self-contained so it can also run under native Windows Node.
node - "$SOURCE" <<'NODE_FIXTURE'
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const source = fs.readFileSync(process.argv[2], 'utf8');
const version = '9.8.7';
const expectedPlatform = process.env.PROMPTKIT_EXPECTED_PLATFORM;
if (expectedPlatform) {
  assert.equal(process.platform, expectedPlatform,
    `expected platform ${expectedPlatform} from PROMPTKIT_EXPECTED_PLATFORM, got ${process.platform} (node ${process.version}, arch ${process.arch})`);
}
console.log(`PASS|runtime: node ${process.version}, platform ${process.platform}, arch ${process.arch}${expectedPlatform ? `, expected ${expectedPlatform}` : ''}`);
const work = fs.mkdtempSync(path.join(os.tmpdir(), 'promptkit-courier-exec-'));
try {
  // Keep production transaction-status temp dirs inside the disposable fixture root.
  const childTemp = path.join(work, 'child temp');
  fs.mkdirSync(childTemp, { recursive: true });
  const fixture = path.join(work, 'fixture', 'promptkit-os-v9.8.7');
  fs.mkdirSync(fixture, { recursive: true });
  fs.writeFileSync(
    path.join(fixture, 'init.sh'),
    '#!/usr/bin/env bash\n' +
      'printf "%s\\n" "$@" > "$PROMPTKIT_STUB_MARKER"\n' +
      'if [ -n "${PROMPTKIT_STUB_TX_STATES:-}" ] && [ -n "${PROMPTKIT_TX_STATUS_FILE:-}" ]; then\n' +
      '  IFS=, read -r -a _states <<< "$PROMPTKIT_STUB_TX_STATES"\n' +
      '  for _s in "${_states[@]}"; do printf "%s\\n" "$_s" >> "$PROMPTKIT_TX_STATUS_FILE"; done\n' +
      'fi\n' +
      'exit "${PROMPTKIT_STUB_EXIT:-0}"\n'
  );
  fs.writeFileSync(
    path.join(fixture, 'init.ps1'),
    '$args | Set-Content -LiteralPath $env:PROMPTKIT_STUB_MARKER\n' +
      'if ($env:PROMPTKIT_STUB_TX_STATES -and $env:PROMPTKIT_TX_STATUS_FILE) {\n' +
      '  foreach ($s in ($env:PROMPTKIT_STUB_TX_STATES -split ",")) { Add-Content -LiteralPath $env:PROMPTKIT_TX_STATUS_FILE -Value $s }\n' +
      '}\n' +
      'if ($env:PROMPTKIT_STUB_EXIT) { exit ([int]$env:PROMPTKIT_STUB_EXIT) }\n'
  );
  const archive = path.join(work, 'fixture.tar.gz');
  const packed = spawnSync('tar', ['-czf', 'fixture.tar.gz', '-C', 'fixture', 'promptkit-os-v9.8.7'], { cwd: work, stdio: 'inherit' });
  assert.equal(packed.status, 0, `stub archive creation: ${packed.error || packed.status}`);
  const digest = crypto.createHash('sha256').update(fs.readFileSync(archive)).digest('hex');
  // Archive missing both init.sh and init.ps1 to exercise pre-execution launch failure recovery.
  const noInitFixture = path.join(work, 'no-init-fixture', 'promptkit-os-v9.8.7');
  fs.mkdirSync(noInitFixture, { recursive: true });
  fs.writeFileSync(path.join(noInitFixture, 'README.md'), 'no installer\n');
  const noInitArchive = path.join(work, 'no-init.tar.gz');
  const packedNoInit = spawnSync('tar', ['-czf', 'no-init.tar.gz', '-C', 'no-init-fixture', 'promptkit-os-v9.8.7'], { cwd: work, stdio: 'inherit' });
  assert.equal(packedNoInit.status, 0, `no-init archive creation: ${packedNoInit.error || packedNoInit.status}`);
  const noInitDigest = crypto.createHash('sha256').update(fs.readFileSync(noInitArchive)).digest('hex');
  // Deliberately invalid archive bytes, pinned by their own digest so the integrity
  // gate passes and the failure has to come from tar itself. An empty PATH directory
  // simulates a host with no tar at all.
  const corruptArchive = path.join(work, 'corrupt.tar.gz');
  fs.writeFileSync(corruptArchive, Buffer.from('this is not a tar archive\n'));
  const corruptDigest = crypto.createHash('sha256').update(fs.readFileSync(corruptArchive)).digest('hex');
  const emptyBin = path.join(work, 'empty-bin');
  fs.mkdirSync(emptyBin);
  const marker = '  // @pin-insert';
  assert.equal(source.split(marker).length, 2, 'exactly one pin insertion point');
  const pin = (value) => source.replace(marker, `  "${version}": "${value}",\n${marker}`);
  const packageRoot = path.join(work, 'couriers');
  const createCourier = (name, code) => {
    const dir = path.join(packageRoot, name);
    fs.mkdirSync(path.join(dir, 'bin'), { recursive: true });
    fs.writeFileSync(path.join(dir, 'package.json'), JSON.stringify({ name: 'promptkit-os', version }));
    const bin = path.join(dir, 'bin', 'promptkit-os.js');
    fs.writeFileSync(bin, code);
    return bin;
  };
  const good = createCourier('good', pin(digest));
  const missing = createCourier('missing', source);
  const badPin = createCourier('bad-pin', pin(`${digest}junk`));
  const wrongPin = createCourier('wrong-pin', pin('0'.repeat(64)));
  const preload = path.join(work, 'stub-fetch.js');
  fs.writeFileSync(
    preload,
    `const fs = require('node:fs');\n` +
      `const cp = require('node:child_process');\n` +
      `globalThis.fetch = async url => { fs.writeFileSync(process.env.PROMPTKIT_STUB_FETCH_MARKER, String(url)); return { ok: true, arrayBuffer: async () => fs.readFileSync(process.env.PROMPTKIT_STUB_ARCHIVE) }; };\n` +
      `if (process.env.PROMPTKIT_STUB_SPAWN_ERROR) {\n` +
      `  const origSpawnSync = cp.spawnSync;\n` +
      `  cp.spawnSync = function(cmd, args, opts) {\n` +
      `    if (Array.isArray(args) && args.some(a => /init\\.(sh|ps1)$/.test(String(a)))) {\n` +
      `      if (process.env.PROMPTKIT_STUB_TX_STATES && opts && opts.env && opts.env.PROMPTKIT_TX_STATUS_FILE) {\n` +
      `        fs.appendFileSync(opts.env.PROMPTKIT_TX_STATUS_FILE, process.env.PROMPTKIT_STUB_TX_STATES.split(',').map(s => s + '\\n').join(''), 'utf8');\n` +
      `      }\n` +
      `      const err = Object.assign(new Error('stub spawn error: ' + process.env.PROMPTKIT_STUB_SPAWN_ERROR), { code: process.env.PROMPTKIT_STUB_SPAWN_ERROR });\n` +
      `      return { status: null, signal: null, stdout: null, stderr: null, error: err };\n` +
      `    }\n` +
      `    return origSpawnSync.call(this, cmd, args, opts);\n` +
      `  };\n` +
      `}\n`
  );
  // Byte-level snapshot of a tree outside the project root, so a refused
  // install through a symlinked .promptkit/ can prove the link target was not
  // touched at all.
  function snapshotTree(dir) {
    const entries = [];
    const walk = (current, prefix) => {
      for (const entry of fs.readdirSync(current).sort()) {
        const full = path.join(current, entry);
        const rel = prefix ? `${prefix}/${entry}` : entry;
        const stat = fs.lstatSync(full);
        if (stat.isSymbolicLink()) {
          entries.push(`link ${rel} -> ${fs.readlinkSync(full)}`);
        } else if (stat.isDirectory()) {
          entries.push(`dir ${rel}/`);
          walk(full, rel);
        } else {
          entries.push(`file ${rel} ${crypto.createHash('sha256').update(fs.readFileSync(full)).digest('hex')}`);
        }
      }
    };
    walk(dir, '');
    return entries;
  }
  let cases = 0;
  let win32WslUncAvailable = false;
  function run(name, bin, opts = {}) {
    const root = opts.root || path.join(work, 'projects', name);
    if (!opts.skipProjectSetup) {
      fs.mkdirSync(root, { recursive: true });
    }
    let externalDir;
    if (!opts.existingRoot && !opts.skipProjectSetup) {
      fs.writeFileSync(path.join(root, 'keep.txt'), 'untouched');
      if (opts.symlink) {
        externalDir = path.join(work, 'external', name);
        fs.mkdirSync(externalDir, { recursive: true });
        if (opts.symlinkContent) fs.writeFileSync(path.join(externalDir, 'existing.txt'), 'untouched');
        fs.symlinkSync(externalDir, path.join(root, '.promptkit'), process.platform === 'win32' ? 'junction' : 'dir');
      } else if (opts.emptyKitDir) {
        fs.mkdirSync(path.join(root, '.promptkit'));
      } else if (opts.overlay || opts.update) {
        fs.mkdirSync(path.join(root, '.promptkit'));
        fs.writeFileSync(path.join(root, '.promptkit', 'existing.txt'), 'untouched');
        if (opts.oldEngineJson) {
          fs.writeFileSync(path.join(root, '.promptkit', 'engine.json'), JSON.stringify({ version: '2.12.0', channel: 'courier', release_tag: 'v2.12.0', tarball_sha256: 'c'.repeat(64), installed_at: '2026-12-12T00:00:00.000Z' }, null, 2) + '\n');
        }
      }
      if (opts.submodule) {
        fs.mkdirSync(path.join(root, '.promptkit'));
        fs.writeFileSync(path.join(root, '.promptkit', '.git'), 'gitdir: fixture\n');
      }
    }
    const externalBefore = externalDir ? snapshotTree(externalDir) : null;
    const fetchMarker = path.join(work, `${name}-fetch.txt`);
    const installerMarker = path.join(work, `${name}-installer.txt`);
    const stdout = path.join(work, `${name}-stdout.txt`);
    const stderr = path.join(work, `${name}-stderr.txt`);
    const env = { ...process.env, NODE_OPTIONS: `--require=${JSON.stringify(preload)}`,
      PROMPTKIT_STUB_ARCHIVE: opts.archive || archive, PROMPTKIT_STUB_FETCH_MARKER: fetchMarker,
      PROMPTKIT_STUB_MARKER: installerMarker, TMPDIR: childTemp, TEMP: childTemp, TMP: childTemp };
    if (opts.installerExit !== undefined) env.PROMPTKIT_STUB_EXIT = String(opts.installerExit);
    if (opts.txStates !== undefined) env.PROMPTKIT_STUB_TX_STATES = opts.txStates;
    else delete env.PROMPTKIT_STUB_TX_STATES;
    if (opts.stubSpawnError !== undefined) env.PROMPTKIT_STUB_SPAWN_ERROR = opts.stubSpawnError;
    else delete env.PROMPTKIT_STUB_SPAWN_ERROR;
    if (opts.path !== undefined) env.PATH = opts.path;
    if (opts.initCwd === null) delete env.INIT_CWD;
    else if (opts.initCwd !== undefined) env.INIT_CWD = opts.initCwd;
    else delete env.INIT_CWD;
    delete env.PROMPTKIT_TARBALL_SHA256;
    delete env.PROMPTKIT_REQUIRE_INTEGRITY_PIN;
    if (opts.override !== undefined) env.PROMPTKIT_TARBALL_SHA256 = opts.override;
    if (opts.strict) env.PROMPTKIT_REQUIRE_INTEGRITY_PIN = '1';
    const args = opts.args || ['--balanced', '--host=cursor', '--target=cursor', '--tracking=off', '--reconfigure'];
    const spawnCwd = opts.cwd || (opts.skipProjectSetup ? work : root);
    const cmdArgs = opts.omitRoot ? [...args] : [...args, opts.positionalArg !== undefined ? opts.positionalArg : root];
    const outFd = fs.openSync(stdout, 'w');
    const errFd = fs.openSync(stderr, 'w');
    let result;
    try {
      result = spawnSync(process.execPath, [bin, ...cmdArgs],
        { cwd: spawnCwd, env, stdio: ['ignore', outFd, errFd] });
    } finally {
      fs.closeSync(outFd); fs.closeSync(errFd);
    }
    if (result.error) throw result.error;
    const outText = fs.readFileSync(stdout, 'utf8');
    const diagnostic = fs.readFileSync(stderr, 'utf8');
    const fetched = fs.existsSync(fetchMarker);
    const installed = fs.existsSync(installerMarker);
    const kitDir = path.join(root, '.promptkit');
    assert.equal(result.status, opts.exit ?? 0, `${name}: ${diagnostic}`);
    assert.equal(fetched, opts.fetch ?? true, `${name}: fetch`);
    assert.equal(installed, opts.install ?? true, `${name}: stub installer`);
    if (opts.stdoutMessage) assert.match(outText, opts.stdoutMessage, `${name}: stdout`);
    if (opts.skipProjectChecks) {
      if (opts.message) assert.match(diagnostic, opts.message, `${name}: diagnostic`);
      console.log(`PASS|${name}: exit=${result.status}, fetch=${fetched}, installer=${installed}`);
      cases++;
      return;
    }
    assert.equal(fs.existsSync(kitDir), opts.kit ?? true, `${name}: target mutation`);
    if (opts.kitEntries) assert.deepEqual(fs.readdirSync(kitDir).sort(), [...opts.kitEntries].sort(), `${name}: kit contents`);
    assert.equal(fs.readFileSync(path.join(root, 'keep.txt'), 'utf8'), 'untouched');
    if (opts.overlay && !opts.update) assert.equal(fs.readFileSync(path.join(kitDir, 'existing.txt'), 'utf8'), 'untouched');
    if (opts.update && !opts.expectRestored) assert.ok(!fs.existsSync(path.join(kitDir, 'existing.txt')), `${name}: update kept a stale entry`);
    if (opts.expectRestored) {
      assert.equal(fs.readFileSync(path.join(kitDir, 'existing.txt'), 'utf8'), 'untouched', `${name}: restored kit missing existing.txt`);
      if (opts.oldEngineJson) {
        const restoredRec = JSON.parse(fs.readFileSync(path.join(kitDir, 'engine.json'), 'utf8'));
        assert.equal(restoredRec.version, '2.12.0', `${name}: restored engine.json version`);
      }
    }
    // Issue #901: every successful install writes the engine identity record
    // with the verified tarball digest; refused or failed runs do not unless
    // post-extract uncertain state intentionally preserves v${version} in .promptkit/
    // alongside the previous kit in .promptkit-backup-*.
    if (((opts.install ?? true) || opts.expectBackupPreserved) && !opts.expectRestored && fs.existsSync(kitDir)) {
      const rec = JSON.parse(fs.readFileSync(path.join(kitDir, 'engine.json'), 'utf8'));
      assert.equal(rec.version, version, `${name}: engine.json version`);
      assert.equal(rec.channel, 'courier', `${name}: engine.json channel`);
      assert.equal(rec.release_tag, `v${version}`, `${name}: engine.json release_tag`);
      assert.equal(rec.tarball_sha256, opts.override ? opts.override.toLowerCase() : digest, `${name}: engine.json tarball_sha256`);
      assert.match(rec.installed_at, /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/, `${name}: engine.json installed_at`);
      assert.ok(!fs.readdirSync(kitDir).some((entry) => entry.startsWith('.engine.json.tmp-')), `${name}: temp identity file left behind`);
    } else if ((opts.kit ?? true) && !opts.expectRestored) {
      assert.ok(!fs.existsSync(path.join(kitDir, 'engine.json')), `${name}: failed run wrote engine.json`);
    }
    if (opts.message) assert.match(diagnostic, opts.message, `${name}: diagnostic`);
    if (externalDir) {
      assert.ok(fs.lstatSync(kitDir).isSymbolicLink(), `${name}: refused run replaced the symlink`);
      assert.deepEqual(snapshotTree(externalDir), externalBefore, `${name}: external symlink target mutated`);
    }
    if (fetched) assert.match(fs.readFileSync(fetchMarker, 'utf8'), /archive\/refs\/tags\/v9\.8\.7\.tar\.gz$/);
    if (installed) {
      if (opts.kit !== false && !opts.expectRestored) assert.ok(fs.existsSync(path.join(kitDir, 'init.sh')), `${name}: archive extracted`);
      const forwarded = fs.readFileSync(installerMarker, 'utf8').trim().split(/\r?\n/);
      assert.deepEqual(forwarded, [...args.filter(arg => arg !== '--force' && arg !== '--update'), opts.positionalArg !== undefined ? opts.positionalArg : root, `--engine-version=v${version}`], `${name}: installer arguments`);
    } else if (opts.update) {
      const nonBkpEntries = fs.readdirSync(root).filter((entry) => !opts.expectBackupPreserved || !entry.startsWith('.promptkit-backup-')).sort();
      assert.deepEqual(nonBkpEntries, ['.promptkit', 'keep.txt'], `${name}: unexpected project entries after update refusal/restore`);
    } else if (!opts.overlay && !opts.submodule && !opts.symlink) {
      assert.deepEqual(fs.readdirSync(root), ['keep.txt'], `${name}: no project mutation`);
    }
    const backups = fs.readdirSync(root).filter((entry) => entry.startsWith('.promptkit-backup-'));
    const stagings = fs.readdirSync(root).filter((entry) => entry.startsWith('.promptkit-staging-'));
    assert.equal(stagings.length, 0, `${name}: staging directory left behind`);
    if (opts.expectBackupPreserved) {
      assert.equal(backups.length, 1, `${name}: expected preserved backup directory`);
      if (opts.oldEngineJson) {
        const bkpRec = JSON.parse(fs.readFileSync(path.join(root, backups[0], 'engine.json'), 'utf8'));
        assert.equal(bkpRec.version, '2.12.0', `${name}: preserved backup engine.json version`);
      }
    } else {
      assert.equal(backups.length, 0, `${name}: unexpected backup directory left behind: ${backups.join(', ')}`);
    }
    console.log(`PASS|${name}: exit=${result.status}, fetch=${fetched}, target=${fs.existsSync(kitDir)}, installer=${installed}`);
    cases++;
  }
  run('own-version-pin', good, { message: /verified release tarball integrity/ });
  run('missing-own-version-pin', missing, { exit: 1, fetch: false, install: false, kit: false, message: /no integrity pin/ });
  run('missing-pin-strict', missing, { strict: true, exit: 1, fetch: false, install: false, kit: false, message: /no integrity pin/ });
  run('trusted-override', missing, { override: digest.toUpperCase(), message: /verified release tarball integrity/ });
  run('incorrect-override', good, { override: '0'.repeat(64), exit: 1, install: false, kit: false, message: /tarball integrity mismatch/ });
  run('malformed-embedded-pin', badPin, { exit: 1, fetch: false, install: false, kit: false, message: /invalid SHA-256 digest/ });
  for (const [index, invalid] of [digest.slice(0, 63), `${digest}x`, 'g'.repeat(64), '', ` ${digest}`].entries()) {
    run(`malformed-override-${index}`, good, { override: invalid, exit: 1, fetch: false, install: false, kit: false, message: /invalid SHA-256 digest/ });
  }
  run('wrong-embedded-pin', wrongPin, { exit: 1, install: false, kit: false, message: /tarball integrity mismatch/ });
  // #848: the refusal must route an existing courier install through the supported
  // in-place door (--update) instead of advising a hand-rolled rm -rf.
  run('nonempty-target-guard', good, { overlay: true, exit: 1, fetch: false, install: false, message: /Refusing to overlay[\s\S]*npx promptkit-os@latest --update/ });
  run('explicit-force-and-profile', good, { overlay: true, args: ['--force', '--turbo', '--experimental', '--host=claude', '--tracking=on'], message: /verified release tarball integrity/ });
  // AC-2: a tar failure must leave no .promptkit/ and no staging leftovers, and a clean
  // retry in the same project must then succeed.
  run('corrupt-archive', good, { archive: corruptArchive, override: corruptDigest, exit: 1, install: false, kit: false, message: /failed to extract release tarball \(tar exit \d+\)/ });
  run('missing-tar', good, { path: emptyBin, exit: 1, install: false, kit: false, message: /tar not found on PATH/ });
  run('force-with-corrupt-archive', good, { overlay: true, args: ['--force'], archive: corruptArchive, override: corruptDigest, exit: 1, install: false, kit: true, kitEntries: ['existing.txt'], message: /failed to extract release tarball/ });
  run('corrupt-archive-retry', good, { root: path.join(work, 'projects', 'corrupt-archive'), existingRoot: true, kitEntries: ['init.sh', 'init.ps1', 'engine.json'], message: /verified release tarball integrity/ });
  // --update replaces a courier install cleanly with a retained sibling backup;
  // it must never forward the courier-only flag, resurrect a stale entry, or leave a backup behind.
  run('update-replaces-courier-install', good, { update: true, args: ['--update', '--balanced'], kitEntries: ['init.sh', 'init.ps1', 'engine.json'], message: /verified release tarball integrity/ });
  run('update-refuses-submodule', good, { submodule: true, args: ['--update'], exit: 1, fetch: false, install: false, message: /git-submodule install/ });
  run('update-requires-existing-install', good, { args: ['--update'], exit: 1, fetch: false, install: false, kit: false, message: /no \.promptkit\/ to update/ });
  run('update-rejects-force', good, { overlay: true, args: ['--update', '--force'], exit: 1, fetch: false, install: false, message: /mutually exclusive/ });
  // Issue #814: a symbolic .promptkit/ (even dangling or empty) must fail closed at
  // every door. Pre-fix, the default install treated the empty link target as a
  // clean fresh install, --force rmSync'd through the link, and --update renamed
  // the link itself; all three left the external directory changed or the link
  // replaced. Each case asserts refusal, byte-identical external preservation, and
  // that the link is still a link.
  run('install-refuses-kit-symlink', good, { symlink: true, args: ['--balanced'], exit: 1, fetch: false, install: false, message: /symbolic link/ });
  run('force-refuses-kit-symlink', good, { symlink: true, symlinkContent: true, args: ['--force', '--balanced'], exit: 1, fetch: false, install: false, message: /symbolic link/ });
  run('update-refuses-kit-symlink', good, { symlink: true, symlinkContent: true, args: ['--update'], exit: 1, fetch: false, install: false, message: /symbolic link/ });
  // Issue #925: cancellation (130) restores/removes ONLY when pre-mutation
  // cancel or confirmed rollback is verified via PROMPTKIT_TX_STATUS_FILE;
  // exit 130 without handshake preserves recovery artifacts as uncertain state.
  run('cancel-removes-fresh-kit', good, { installerExit: 130, txStates: 'ENTERED,PRE_MUTATION_CANCEL', exit: 130, kit: false, message: /setup cancelled \(PRE_MUTATION_CANCEL\) — removed the newly created \.promptkit\// });
  run('cancel-without-handshake-preserves-fresh-kit', good, { installerExit: 130, exit: 130, kit: true, message: /unverified recovery state \(cancellation \(exit 130\) without verified rollback \(handshake state MISSING\)\)/ });
  run('cancel-restores-forced-backup', good, { overlay: true, oldEngineJson: true, installerExit: 130, txStates: 'ENTERED,PRE_MUTATION_CANCEL', args: ['--force'], exit: 130, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /restored previous \.promptkit\/ from backup/ });
  run('cancel-restores-update-backup', good, { update: true, oldEngineJson: true, installerExit: 130, txStates: 'ENTERED,PRE_MUTATION_CANCEL', args: ['--update'], exit: 130, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /restored previous \.promptkit\/ from backup/ });

  // Issue #925: verified rollback matrix across fresh, --update, and --force.
  run('update-confirmed-commit-cleans-backup', good, { update: true, oldEngineJson: true, txStates: 'ENTERED,COMMIT_STARTED,COMMITTED', args: ['--update', '--balanced'], kitEntries: ['init.sh', 'init.ps1', 'engine.json'], message: /verified release tarball integrity/ });
  run('update-rollback-confirmed-restores-previous-kit', good, { update: true, oldEngineJson: true, installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED', args: ['--update', '--balanced'], exit: 1, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /restored previous \.promptkit\/ and its engine\.json from backup[\s\S]*retry: npx promptkit-os@9\.8\.7 --update/ });
  run('force-rollback-confirmed-restores-previous-kit', good, { overlay: true, oldEngineJson: true, installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED', args: ['--force', '--balanced'], exit: 1, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /restored previous \.promptkit\/ and its engine\.json from backup[\s\S]*retry: npx promptkit-os@9\.8\.7 --force/ });
  run('fresh-rollback-confirmed-removes-new-kit', good, { installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED', exit: 1, kit: false, message: /removed the newly created \.promptkit\// });
  run('update-pre-mutation-abort-restores-previous-kit', good, { update: true, oldEngineJson: true, installerExit: 1, txStates: 'ENTERED,PRE_MUTATION_ABORT', args: ['--update', '--balanced'], exit: 1, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /verified safe failure \(PRE_MUTATION_ABORT\)/ });

  // Issue #925: uncertain/failed/contradictory/crash states preserve backup & tx evidence.
  run('update-rollback-failed-preserves-backup', good, { update: true, oldEngineJson: true, installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_FAILED', args: ['--update', '--balanced'], exit: 1, expectBackupPreserved: true, message: /unverified recovery state[\s\S]*Preserved backup:[\s\S]*--engine-version=v9\.8\.7/ });
  run('update-missing-handshake-preserves-backup', good, { update: true, oldEngineJson: true, installerExit: 1, args: ['--update', '--balanced'], exit: 1, expectBackupPreserved: true, message: /handshake state MISSING[\s\S]*Preserved backup:/ });
  run('update-crash-dangling-commit-preserves-backup', good, { update: true, oldEngineJson: true, installerExit: 137, txStates: 'ENTERED,COMMIT_STARTED', args: ['--update', '--balanced'], exit: 1, expectBackupPreserved: true, message: /non-terminal transaction state: COMMIT_STARTED[\s\S]*Preserved backup:/ });
  run('update-contradictory-exit0-rollback-failed-preserves-backup', good, { update: true, oldEngineJson: true, installerExit: 0, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_FAILED', args: ['--update', '--balanced'], exit: 1, expectBackupPreserved: true, message: /contradictory success signal \(exit 0 with handshake state ROLLBACK_FAILED\)[\s\S]*Preserved backup:/ });
  run('update-nonzero-after-committed-preserves-backup', good, { update: true, oldEngineJson: true, installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,COMMITTED', args: ['--update', '--balanced'], exit: 1, expectBackupPreserved: true, message: /Preserved backup:[\s\S]*do not blindly revert \.promptkit\// });
  // Empty pre-existing .promptkit/ without --force is a fresh install, never --force.
  run('empty-kit-dir-rollback-is-fresh', good, { emptyKitDir: true, installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED', args: ['--balanced'], exit: 1, kit: false, message: /removed the newly created \.promptkit\/[\s\S]*retry: npx promptkit-os@9\.8\.7 --balanced / });
  // Pre-execution launch failure (missing installer inside extracted archive) restores --update backup cleanly.
  run('update-missing-installer-restores-backup', good, { update: true, oldEngineJson: true, archive: noInitArchive, override: noInitDigest, args: ['--update', '--balanced'], exit: 1, install: false, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /verified pre-spawn failure[\s\S]*restored previous \.promptkit\// });
  // Recognized spawn error (ENOENT) coexisting with COMMIT_STARTED must NOT ignore handshake or blindly restore.
  run('update-enoent-with-commit-started-preserves-backup', good, { update: true, oldEngineJson: true, stubSpawnError: 'ENOENT', txStates: 'ENTERED,COMMIT_STARTED', args: ['--update', '--balanced'], exit: 1, install: false, expectBackupPreserved: true, message: /contradictory launch error \(ENOENT\)[\s\S]*Preserved backup:/ });
  // Unclassified spawnSync error (EIO) with MISSING handshake preserves backup as uncertain state.
  run('update-eio-with-missing-handshake-preserves-backup', good, { update: true, oldEngineJson: true, stubSpawnError: 'EIO', args: ['--update', '--balanced'], exit: 1, install: false, expectBackupPreserved: true, message: /unclassified spawn error \(EIO\) with handshake state MISSING[\s\S]*Preserved backup:/ });
  // Project path with spaces + preserved flags renders properly shell-quoted retry command.
  const spacedProject = path.join(work, 'projects', 'My Projects', 'PromptKit Test');
  run('rollback-spaced-path-quotes-retry-cmd', good, { root: spacedProject, update: true, oldEngineJson: true, installerExit: 1, txStates: 'ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED', args: ['--update', '--lite', '--host=claude'], exit: 1, expectRestored: true, kitEntries: ['existing.txt', 'engine.json'], message: /retry: npx promptkit-os@9\.8\.7 --update --lite --host=claude ['"]?[^'"]*My Projects[\\/]PromptKit Test['"]?/ });

  // Issue #925: direct unit & fault-injection checks on exported handshake,
  // preflight probe, recursive structural backup verification, failedSlot collision,
  // quoting, restore, and cleanup failure helpers.
  const courierMod = require(good);
  assert.equal(courierMod.parseTxStatus('').kind, 'MISSING');
  assert.equal(courierMod.parseTxStatus('ENTERED\nCOMMIT_STARTED\nCOMMITTED\n').kind, 'COMMITTED');
  assert.equal(courierMod.parseTxStatus('ENTERED\nPRE_MUTATION_CANCEL\n').kind, 'PRE_MUTATION_CANCEL');
  assert.equal(courierMod.parseTxStatus('ENTERED\nPRE_MUTATION_ABORT\n').kind, 'PRE_MUTATION_ABORT');
  assert.equal(courierMod.parseTxStatus('ENTERED\nCOMMIT_STARTED\nROLLBACK_CONFIRMED\n').kind, 'ROLLBACK_CONFIRMED');
  assert.equal(courierMod.parseTxStatus('ENTERED\nCOMMIT_STARTED\nROLLBACK_FAILED\n').kind, 'ROLLBACK_FAILED');
  assert.equal(courierMod.parseTxStatus('ENTERED\n').kind, 'UNKNOWN');
  assert.equal(courierMod.parseTxStatus('ENTERED\nCOMMIT_STARTED\n').kind, 'UNKNOWN');
  assert.equal(courierMod.parseTxStatus('COMMITTED\n').kind, 'UNKNOWN');
  assert.equal(courierMod.parseTxStatus('ENTERED\nCOMMIT_STARTED\nCOMMITTED\nROLLBACK_CONFIRMED\n').kind, 'UNKNOWN');
  assert.equal(courierMod.parseTxStatus('GARBAGE\n').kind, 'UNKNOWN');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: 0, spawnError: null, txKind: 'COMMITTED' }).action, 'SUCCESS');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: 0, spawnError: null, txKind: 'MISSING' }).action, 'SUCCESS_LEGACY');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: 0, spawnError: null, txKind: 'ROLLBACK_FAILED' }).action, 'PRESERVE_UNCERTAIN');
  const enoentErr = Object.assign(new Error('ENOENT'), { code: 'ENOENT' });
  const eaccesErr = Object.assign(new Error('EACCES'), { code: 'EACCES' });
  const eioErr = Object.assign(new Error('EIO'), { code: 'EIO' });
  assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: new Error('missing init.sh'), preSpawnConfirmed: true, txKind: 'MISSING' }).action, 'RESTORE_AND_FAIL');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: new Error('missing init.sh'), preSpawnConfirmed: true, txKind: 'ENTERED' }).action, 'PRESERVE_UNCERTAIN');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: 1, spawnError: enoentErr, txKind: 'MISSING' }).action, 'RESTORE_AND_FAIL');
  for (const badState of ['UNKNOWN', 'COMMITTED', 'ROLLBACK_FAILED', 'ROLLBACK_CONFIRMED', 'PRE_MUTATION_ABORT']) {
    assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: enoentErr, txKind: badState }).action, 'PRESERVE_UNCERTAIN', `ENOENT + ${badState} must preserve`);
    assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: eaccesErr, txKind: badState }).action, 'PRESERVE_UNCERTAIN', `EACCES + ${badState} must preserve`);
  }
  assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: eioErr, txKind: 'MISSING' }).action, 'PRESERVE_UNCERTAIN');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: eioErr, txKind: 'UNKNOWN' }).action, 'PRESERVE_UNCERTAIN');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: eioErr, txKind: 'COMMITTED' }).action, 'PRESERVE_UNCERTAIN');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: null, spawnError: eioErr, txKind: 'ROLLBACK_CONFIRMED' }).action, 'RESTORE_AND_FAIL');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: 130, spawnError: null, txKind: 'PRE_MUTATION_CANCEL' }).action, 'RESTORE_AND_CANCEL');
  assert.equal(courierMod.decideRecoveryAction({ exitCode: 130, spawnError: null, txKind: 'MISSING' }).action, 'PRESERVE_UNCERTAIN');
  const sigDecision = courierMod.decideRecoveryAction({ exitCode: null, signal: 'SIGKILL', spawnError: null, txKind: 'UNKNOWN' });
  assert.equal(sigDecision.action, 'PRESERVE_UNCERTAIN');
  assert.match(sigDecision.reason, /signal SIGKILL/, 'signal termination must report signal name, not exit null');

  // Shell quoting checks for paths with spaces, quotes, $, and Windows backslashes.
  assert.equal(courierMod.quoteShArg("C:\\Users\\jonel\\My O'Projects\\PromptKit Test"), `'C:\\Users\\jonel\\My O'"'"'Projects\\PromptKit Test'`);
  assert.equal(courierMod.quotePwshArg("C:\\Users\\jonel\\My O'Projects\\$HOME Test"), `'C:\\Users\\jonel\\My O''Projects\\$HOME Test'`);
  assert.equal(courierMod.formatShellCommand(['npx', 'promptkit-os@9.8.7', '--update', '/tmp/My Projects/App'], 'sh'), `npx promptkit-os@9.8.7 --update '/tmp/My Projects/App'`);

  // Representative preflight probe fault injection (policy rejection, missing pwsh, pass,
  // non-bypass argv guard, and probe cleanup). Uses platform-native shims so the Node
  // block remains portable on both POSIX and native Windows Node. On Windows the shims
  // are temporary native PE executables compiled with the built-in Framework csc.exe.
  const preflightStage = path.join(work, 'preflight stage');
  fs.mkdirSync(preflightStage, { recursive: true });
  const fakeBin = path.join(work, 'fake pwsh bin');
  fs.mkdirSync(fakeBin, { recursive: true });
  const rejectArgvLog = path.join(fakeBin, 'pwsh-reject-argv.log');
  const okArgvLog = path.join(fakeBin, 'pwsh-ok-argv.log');
  let pwshReject, pwshOk;
  if (process.platform === 'win32') {
    const compilerCandidates = [];
    const seenRoots = new Set();
    for (const key of ['SystemRoot', 'WINDIR']) {
      const root = process.env[key];
      if (!root || seenRoots.has(root.toLowerCase())) continue;
      seenRoots.add(root.toLowerCase());
      compilerCandidates.push(
        path.join(root, 'Microsoft.NET', 'Framework64', 'v4.0.30319', 'csc.exe'),
        path.join(root, 'Microsoft.NET', 'Framework', 'v4.0.30319', 'csc.exe')
      );
    }
    assert.ok(compilerCandidates.length > 0,
      'native Windows preflight stubs require SystemRoot or WINDIR; checked: (no root variable set)');
    const cscPath = compilerCandidates.find((candidate) => fs.existsSync(candidate));
    assert.ok(cscPath, `native Windows preflight stubs require csc.exe; checked: ${compilerCandidates.join(', ')}`);
    const compileStub = (name, mode) => {
      const sourcePath = path.join(fakeBin, `${name}.cs`);
      const exePath = path.join(fakeBin, `${name}.exe`);
      const logName = `${name}-argv.log`;
      const csharp = [
        'using System;',
        'using System.IO;',
        'using System.Text;',
        '',
        'internal static class PreflightStub',
        '{',
        '    private static int Main(string[] args)',
        '    {',
        '        string baseDir = AppDomain.CurrentDomain.BaseDirectory;',
        `        string logPath = Path.Combine(baseDir, "${logName}");`,
        '        File.WriteAllText(logPath, string.Join(" ", args) + Environment.NewLine, new UTF8Encoding(false));',
        mode === 'reject'
          ? '        Console.Error.WriteLine("SecurityError: File is not digitally signed.");'
          : '        Console.Out.WriteLine("PROMPTKIT_PREFLIGHT_OK");',
        `        return ${mode === 'reject' ? 1 : 0};`,
        '    }',
        '}',
        '',
      ].join('\n');
      fs.writeFileSync(sourcePath, csharp, 'ascii');
      const compiled = spawnSync(cscPath, ['/nologo', '/target:exe', `/out:${exePath}`, sourcePath], {
        cwd: work,
        encoding: 'utf8',
      });
      assert.equal(compiled.status, 0,
        `compile ${name} stub failed: ${compiled.error || compiled.status}\n${compiled.stdout || ''}${compiled.stderr || ''}`);
      assert.ok(fs.existsSync(exePath), `compile ${name} stub did not create ${exePath}`);
      const binary = fs.readFileSync(exePath);
      assert.ok(binary.length >= 2 && binary[0] === 0x4d && binary[1] === 0x5a,
        `compiled ${name} stub is missing the MZ executable header`);
      return exePath;
    };
    pwshReject = compileStub('pwsh-reject', 'reject');
    pwshOk = compileStub('pwsh-ok', 'ok');
    console.log(`PASS|windows-preflight-stubs: csc=${cscPath}; reject=${pwshReject}; ok=${pwshOk}`);
  } else {
    pwshReject = path.join(fakeBin, 'pwsh-reject.sh');
    pwshOk = path.join(fakeBin, 'pwsh-ok.sh');
    fs.writeFileSync(pwshReject, `#!/usr/bin/env bash\nprintf '%s\\n' "$*" > "${rejectArgvLog}"\necho "SecurityError: File is not digitally signed." >&2\nexit 1\n`);
    fs.writeFileSync(pwshOk, `#!/usr/bin/env bash\nprintf '%s\\n' "$*" > "${okArgvLog}"\necho "PROMPTKIT_PREFLIGHT_OK"\nexit 0\n`);
    fs.chmodSync(pwshReject, 0o755);
    fs.chmodSync(pwshOk, 0o755);
  }
  fs.rmSync(rejectArgvLog, { force: true });
  fs.rmSync(okArgvLog, { force: true });
  const pfRej = courierMod.preflightInstaller(preflightStage, { platform: 'win32', pwshBin: pwshReject });
  assert.equal(pfRej.ok, false, 'preflight policy rejection must fail');
  assert.equal(pfRej.policyRejected, true, 'preflight must classify SecurityError as policyRejected');
  assert.ok(fs.existsSync(rejectArgvLog), 'preflight rejection must create a fresh argument log');
  assert.ok(!fs.existsSync(okArgvLog), 'preflight rejection must not create the success argument log');
  const rejArgv = fs.readFileSync(rejectArgvLog, 'utf8');
  assert.match(rejArgv, /-NoProfile -File /, 'preflight rejection must invoke -NoProfile -File');
  assert.doesNotMatch(rejArgv, /ExecutionPolicy|Bypass/i, 'preflight must never pass -ExecutionPolicy Bypass');
  assert.deepEqual(fs.readdirSync(preflightStage), [], 'preflight must clean up probe after rejection');
  const pfOk = courierMod.preflightInstaller(preflightStage, { platform: 'win32', pwshBin: pwshOk });
  assert.equal(pfOk.ok, true, 'preflight pass');
  assert.ok(fs.existsSync(okArgvLog), 'preflight pass must create a fresh argument log');
  const okArgv = fs.readFileSync(okArgvLog, 'utf8');
  assert.match(okArgv, /-NoProfile -File /, 'preflight pass must invoke -NoProfile -File');
  assert.doesNotMatch(okArgv, /ExecutionPolicy|Bypass/i, 'preflight pass must never pass Bypass');
  assert.deepEqual(fs.readdirSync(preflightStage), [], 'preflight must clean up probe after pass');
  const pfMissing = courierMod.preflightInstaller(preflightStage, { platform: 'win32', pwshBin: path.join(fakeBin, 'no-such-pwsh') });
  assert.equal(pfMissing.ok, false, 'preflight missing pwsh must fail');
  assert.equal(pfMissing.spawnError && pfMissing.spawnError.code, 'ENOENT', 'preflight missing pwsh must report ENOENT');
  assert.equal(pfMissing.policyRejected, false, 'preflight missing pwsh must not be classified as policy rejected');
  assert.deepEqual(fs.readdirSync(preflightStage), [], 'preflight must clean up probe after ENOENT');

  // Backup creation collision (both file AND directory) aborts --force before mutation
  // AND preserves the pre-existing colliding file/directory untouched.
  const bkpFailRoot = path.join(work, 'bkp-fail');
  fs.mkdirSync(path.join(bkpFailRoot, '.promptkit'), { recursive: true });
  fs.writeFileSync(path.join(bkpFailRoot, '.promptkit', 'existing.txt'), 'safe');
  const occupiedFile = path.join(bkpFailRoot, '.promptkit-backup-occupied-file');
  fs.writeFileSync(occupiedFile, 'keep-me-file');
  assert.throws(() => courierMod.backupKitTree(path.join(bkpFailRoot, '.promptkit'), occupiedFile, 'force'), /target path already exists/);
  assert.equal(fs.readFileSync(occupiedFile, 'utf8'), 'keep-me-file', 'pre-existing colliding file must not be deleted');
  const occupiedDir = path.join(bkpFailRoot, '.promptkit-backup-occupied-dir');
  fs.mkdirSync(occupiedDir, { recursive: true });
  fs.writeFileSync(path.join(occupiedDir, 'keep.txt'), 'keep-me-dir');
  assert.throws(() => courierMod.backupKitTree(path.join(bkpFailRoot, '.promptkit'), occupiedDir, 'force'), /target path already exists/);
  assert.equal(fs.readFileSync(path.join(occupiedDir, 'keep.txt'), 'utf8'), 'keep-me-dir', 'pre-existing colliding directory must not be overwritten or deleted');
  assert.equal(fs.readFileSync(path.join(bkpFailRoot, '.promptkit', 'existing.txt'), 'utf8'), 'safe');

  // Restore failure, failedSlot collision preservation, recursive backup structure checks, and backup-cleanup failure paths.
  const nestedSrc = path.join(work, 'nested-force-src', '.promptkit');
  fs.mkdirSync(path.join(nestedSrc, 'custom', 'deep'), { recursive: true });
  fs.writeFileSync(path.join(nestedSrc, 'engine.json'), '{"version":"2.12.0"}\n');
  fs.writeFileSync(path.join(nestedSrc, 'custom', 'deep', 'local.md'), 'custom nested content\n');
  const outsideTargetDir = path.join(work, 'outside-symlink-target');
  fs.mkdirSync(outsideTargetDir, { recursive: true });
  fs.writeFileSync(path.join(outsideTargetDir, 'secret.txt'), 'do-not-traverse');
  // Directory-symlink coverage skips only for recognized Windows privilege errors.
  const symlinkSkipPrivilegeCodes = new Set(['EPERM', 'EACCES']);
  function tryDirectorySymlink(target, linkPath, options = {}) {
    const platform = options.platform || process.platform;
    const symlinkSync = options.symlinkSync || fs.symlinkSync;
    const log = options.log || console.log;
    const label = options.label || 'backup-symlink-unit-check';
    try {
      symlinkSync(target, linkPath, 'dir');
      return true;
    } catch (err) {
      if (platform === 'win32' && err && symlinkSkipPrivilegeCodes.has(err.code)) {
        log(`SKIP|${label}: 1 subcheck skipped (directory symlink creation requires Windows privilege: ${err.code})`);
        return false;
      }
      throw err;
    }
  }
  function createRequiredJunction(target, linkPath, options = {}) {
    const symlinkSync = options.symlinkSync || fs.symlinkSync;
    symlinkSync(target, linkPath, 'junction');
  }
  // Permanent regression guard: only EPERM/EACCES on Windows directory symlinks may skip.
  const unexpectedSymlinkCodes = ['EIO', 'ENOENT', 'EEXIST'];
  const unexpectedSkipLines = [];
  for (const type of ['dir', 'junction']) {
    for (const code of unexpectedSymlinkCodes) {
      const injected = Object.assign(new Error(`${code}: injected ${type} symlink setup failure`), { code });
      const invoke = type === 'dir'
        ? () => tryDirectorySymlink(outsideTargetDir, path.join(work, `injected-${type}-${code}`), {
          platform: 'win32',
          symlinkSync: () => { throw injected; },
          log: (line) => unexpectedSkipLines.push(line),
        })
        : () => createRequiredJunction(outsideTargetDir, path.join(work, `injected-${type}-${code}`), {
          symlinkSync: () => { throw injected; },
        });
      assert.throws(invoke, (err) => err === injected,
        `unexpected ${code} during ${type} symlink setup must be rethrown, not skipped`);
    }
  }
  assert.deepEqual(unexpectedSkipLines, [], 'unexpected symlink setup errors must not emit SKIP lines');
  for (const code of ['EPERM', 'EACCES']) {
    const skipLines = [];
    const skipped = tryDirectorySymlink(outsideTargetDir, path.join(work, `injected-skip-${code}`), {
      platform: 'win32',
      symlinkSync: () => { throw Object.assign(new Error(`${code}: injected privilege failure`), { code }); },
      log: (line) => skipLines.push(line),
    });
    assert.equal(skipped, false, `Windows directory symlink ${code} must be skipped`);
    assert.equal(skipLines.length, 1, `Windows directory symlink ${code} skip must log once`);
    assert.ok(skipLines[0].includes(code), `Windows directory symlink ${code} skip line must identify the code`);
    const posixError = Object.assign(new Error(`${code}: injected non-Windows symlink failure`), { code });
    assert.throws(() => tryDirectorySymlink(outsideTargetDir, path.join(work, `injected-posix-${code}`), {
      platform: 'linux',
      symlinkSync: () => { throw posixError; },
      log: (line) => unexpectedSkipLines.push(line),
    }), (err) => err === posixError,
    `${code} outside Windows directory-symlink setup must be rethrown, not skipped`);
  }
  assert.deepEqual(unexpectedSkipLines, [], 'non-skippable symlink setup errors must not emit SKIP lines');
  console.log('PASS|symlink-setup-error-classification: EIO/ENOENT/EEXIST rethrown; EPERM/EACCES skip only Windows directory symlinks');

  const nestedBkp = path.join(work, 'nested-force-bkp');
  courierMod.backupKitTree(nestedSrc, nestedBkp, 'force');
  assert.equal(fs.readFileSync(path.join(nestedBkp, 'engine.json'), 'utf8'), '{"version":"2.12.0"}\n');
  assert.equal(fs.readFileSync(path.join(nestedBkp, 'custom', 'deep', 'local.md'), 'utf8'), 'custom nested content\n');

  // Directory-symlink coverage is separate from Windows junction coverage and runs where supported.
  const nestedDirLinkSrc = path.join(work, 'nested-dir-symlink-src', '.promptkit');
  fs.mkdirSync(path.join(nestedDirLinkSrc, 'custom', 'deep'), { recursive: true });
  fs.writeFileSync(path.join(nestedDirLinkSrc, 'engine.json'), '{"version":"2.12.0"}\n');
  fs.writeFileSync(path.join(nestedDirLinkSrc, 'custom', 'deep', 'local.md'), 'custom nested content\n');
  if (tryDirectorySymlink(outsideTargetDir, path.join(nestedDirLinkSrc, 'custom', 'ext-link'))) {
    const nestedDirLinkBkp = path.join(work, 'nested-dir-symlink-bkp');
    courierMod.backupKitTree(nestedDirLinkSrc, nestedDirLinkBkp, 'force');
    assert.equal(fs.readFileSync(path.join(nestedDirLinkBkp, 'engine.json'), 'utf8'), '{"version":"2.12.0"}\n');
    assert.equal(fs.readFileSync(path.join(nestedDirLinkBkp, 'custom', 'deep', 'local.md'), 'utf8'), 'custom nested content\n');
    assert.ok(fs.lstatSync(path.join(nestedDirLinkBkp, 'custom', 'ext-link')).isSymbolicLink(), 'force backup preserves symlink without dereferencing');
    assert.equal(fs.readlinkSync(path.join(nestedDirLinkBkp, 'custom', 'ext-link')), fs.readlinkSync(path.join(nestedDirLinkSrc, 'custom', 'ext-link')));
  }

  if (process.platform === 'win32') {
    // Windows junction coverage restores the baseline check. Node cpSync dereferences
    // junctions on this platform, so production must fail closed without mutating source.
    const productionCpSyncOptions = { recursive: true, verbatimSymlinks: true, force: false, errorOnExist: true };
    function assertJunctionDereferenced(copyRoot, label) {
      const copiedLink = path.join(copyRoot, 'custom', 'ext-link');
      const copiedStat = fs.lstatSync(copiedLink);
      assert.strictEqual(copiedStat.isSymbolicLink(), false, `${label}: dereferenced junction must not be a symbolic link`);
      assert.strictEqual(copiedStat.isDirectory(), true, `${label}: dereferenced junction must be a directory`);
      const copiedSentinel = path.join(copiedLink, 'secret.txt');
      assert.strictEqual(fs.existsSync(copiedSentinel), true, `${label}: dereferenced junction must include secret.txt sentinel`);
      assert.strictEqual(fs.readFileSync(copiedSentinel, 'utf8'), 'do-not-traverse', `${label}: dereferenced junction sentinel must contain exactly do-not-traverse`);
    }
    const guardMutationRoot = path.join(work, 'junction-dereference-guard-mutations');
    const guardMutations = [
      { name: 'regular-file', expected: /must be a directory/, setup: (extLink) => fs.writeFileSync(extLink, 'do-not-traverse') },
      { name: 'empty-directory', expected: /must include secret\.txt sentinel/, setup: (extLink) => fs.mkdirSync(extLink) },
      { name: 'missing-sentinel', expected: /must include secret\.txt sentinel/, setup: (extLink) => { fs.mkdirSync(extLink); fs.writeFileSync(path.join(extLink, 'other.txt'), 'do-not-traverse'); } },
      { name: 'incorrect-sentinel', expected: /must contain exactly do-not-traverse/, setup: (extLink) => { fs.mkdirSync(extLink); fs.writeFileSync(path.join(extLink, 'secret.txt'), 'do-not-traverse!'); } },
    ];
    try {
      for (const mutation of guardMutations) {
        const guardCopyRoot = path.join(guardMutationRoot, mutation.name, 'copy');
        fs.mkdirSync(path.join(guardCopyRoot, 'custom'), { recursive: true });
        mutation.setup(path.join(guardCopyRoot, 'custom', 'ext-link'));
        assert.throws(() => assertJunctionDereferenced(guardCopyRoot, `junction-dereference-guard-mutation:${mutation.name}`),
          mutation.expected, `junction dereference guard must reject ${mutation.name}`);
      }
    } finally {
      fs.rmSync(guardMutationRoot, { recursive: true, force: true });
    }
    assert.equal(fs.existsSync(guardMutationRoot), false, 'junction dereference guard mutation probes must clean up');
    console.log('PASS|junction-dereference-guard-mutations: regular file, empty directory, missing sentinel, incorrect sentinel rejected');
    const nestedJunctionSrc = path.join(work, 'nested-junction-src', '.promptkit');
    fs.mkdirSync(path.join(nestedJunctionSrc, 'custom', 'deep'), { recursive: true });
    fs.writeFileSync(path.join(nestedJunctionSrc, 'engine.json'), '{"version":"2.12.0"}\n');
    fs.writeFileSync(path.join(nestedJunctionSrc, 'custom', 'deep', 'local.md'), 'custom nested content\n');
    const junctionLink = path.join(nestedJunctionSrc, 'custom', 'ext-link');
    createRequiredJunction(outsideTargetDir, junctionLink);
    assert.ok(fs.lstatSync(junctionLink).isSymbolicLink(), 'Windows junction setup must create a symlink entry');
    const junctionSourceBefore = snapshotTree(nestedJunctionSrc);
    const junctionTargetBefore = snapshotTree(outsideTargetDir);
    const junctionBackup = path.join(work, 'nested-junction-bkp');
    let junctionBackupError = null;
    let productionCpSyncObservation = null;
    let productionCleanupObservation = null;
    const originalCpSync = fs.cpSync;
    const originalRmSync = fs.rmSync;
    fs.cpSync = function observedProductionCpSync(source, target, options) {
      const result = originalCpSync.apply(this, arguments);
      if (path.resolve(target) === path.resolve(junctionBackup)) {
        productionCpSyncObservation = {
          source: path.resolve(source),
          target: path.resolve(target),
          options: { ...options },
        };
      }
      return result;
    };
    fs.rmSync = function observedProductionRmSync(target, options) {
      if (path.resolve(target) === path.resolve(junctionBackup)) {
        let dereferenceError = null;
        try {
          assertJunctionDereferenced(junctionBackup, 'production backup before cleanup');
        } catch (err) {
          dereferenceError = err;
        }
        productionCleanupObservation = { dereferenceError };
      }
      return originalRmSync.apply(this, arguments);
    };
    try {
      try {
        courierMod.backupKitTree(nestedJunctionSrc, junctionBackup, 'force');
      } catch (err) {
        junctionBackupError = err;
      }
    } finally {
      fs.cpSync = originalCpSync;
      fs.rmSync = originalRmSync;
    }
    assert.ok(productionCpSyncObservation, 'production junction backup must invoke fs.cpSync');
    assert.equal(productionCpSyncObservation.source, path.resolve(nestedJunctionSrc), 'production junction backup cpSync source must match test source');
    assert.equal(productionCpSyncObservation.target, path.resolve(junctionBackup), 'production junction backup cpSync target must match backup path');
    assert.deepEqual(productionCpSyncObservation.options, productionCpSyncOptions, 'production junction backup cpSync options must mirror production contract');
    if (junctionBackupError === null) {
      assert.equal(fs.readFileSync(path.join(junctionBackup, 'engine.json'), 'utf8'), '{"version":"2.12.0"}\n');
      assert.equal(fs.readFileSync(path.join(junctionBackup, 'custom', 'deep', 'local.md'), 'utf8'), 'custom nested content\n');
      assert.ok(fs.lstatSync(path.join(junctionBackup, 'custom', 'ext-link')).isSymbolicLink(), 'force backup preserves symlink without dereferencing');
      assert.equal(fs.readlinkSync(path.join(junctionBackup, 'custom', 'ext-link')), fs.readlinkSync(junctionLink));
      console.log('PASS|windows-junction-backup: preserved symlink and target');
    } else {
      assert.ok(junctionBackupError instanceof Error, 'Windows junction backup failure must be an Error');
      assert.ok(junctionBackupError.message.startsWith('failed to create pre-overlay backup at '), 'Windows junction backup must fail closed with pre-overlay backup context');
      assert.ok(junctionBackupError.message.includes('backup entry type mismatch at custom'), 'Windows junction backup must report the dereferenced entry mismatch');
      assert.ok(junctionBackupError.message.includes('ext-link (expected symlink)'), 'Windows junction backup must expect a symlink');
      assert.ok(junctionBackupError.message.endsWith('(no changes were made to .promptkit/)'), 'Windows junction backup refusal must state no changes were made');
      assert.ok(productionCleanupObservation, 'fail-closed Windows junction backup must attempt partial backup cleanup');
      assert.equal(productionCleanupObservation.dereferenceError, null,
        `fail-closed junction backup requires positive directory dereference evidence from production backup before cleanup: ${productionCleanupObservation.dereferenceError ? productionCleanupObservation.dereferenceError.message : 'none'}`);
      assert.equal(fs.existsSync(junctionBackup), false, 'failed Windows junction backup must remove the partial backup');
      const nodeCopy = path.join(work, 'nested-junction-cp-probe');
      let nodeCopyError = null;
      try {
        fs.cpSync(nestedJunctionSrc, nodeCopy, productionCpSyncOptions);
        assertJunctionDereferenced(nodeCopy, 'independent cpSync probe');
      } catch (err) {
        nodeCopyError = err;
      } finally {
        fs.rmSync(nodeCopy, { recursive: true, force: true });
      }
      assert.equal(fs.existsSync(nodeCopy), false, 'junction cpSync probe must clean up');
      if (nodeCopyError) throw nodeCopyError;
      console.log('PASS|windows-junction-backup: fail-closed type-mismatch; partial backup cleaned');
    }
    assert.deepEqual(snapshotTree(nestedJunctionSrc), junctionSourceBefore, 'Windows junction check must not mutate the source tree');
    assert.deepEqual(snapshotTree(outsideTargetDir), junctionTargetBefore, 'Windows junction check must not mutate the external target');
  }
  // Mutate backup nested size and verify structural check rejects it cleanly.
  fs.writeFileSync(path.join(nestedBkp, 'custom', 'deep', 'local.md'), 'short');
  assert.throws(() => courierMod.verifyBackupStructure(nestedSrc, nestedBkp), /size mismatch/);
  fs.rmSync(path.join(nestedBkp, 'custom', 'deep', 'local.md'));
  assert.throws(() => courierMod.verifyBackupStructure(nestedSrc, nestedBkp), /count mismatch/);

  // failedSlot collision in restoreKitTree must refuse without overwriting pre-existing failed recovery dir.
  const failedCollideRoot = path.join(work, 'failed-collide');
  const failedCollideKit = path.join(failedCollideRoot, '.promptkit');
  const failedCollideBkp = path.join(failedCollideRoot, '.promptkit-backup-1');
  const occupiedFailedSlot = path.join(failedCollideRoot, '.promptkit-failed-existing');
  fs.mkdirSync(failedCollideKit, { recursive: true });
  fs.mkdirSync(failedCollideBkp, { recursive: true });
  fs.mkdirSync(occupiedFailedSlot, { recursive: true });
  fs.writeFileSync(path.join(failedCollideKit, 'new.txt'), 'new');
  fs.writeFileSync(path.join(failedCollideBkp, 'old.txt'), 'old');
  fs.writeFileSync(path.join(occupiedFailedSlot, 'preserve.txt'), 'do-not-clobber');
  const slotCollisionRes = courierMod.restoreKitTree(failedCollideRoot, failedCollideKit, failedCollideBkp, 'update', { failedSlot: occupiedFailedSlot });
  assert.equal(slotCollisionRes.ok, false, 'existing failedSlot must refuse restore without overwriting');
  assert.match(slotCollisionRes.error, /already exists/);
  assert.equal(fs.readFileSync(path.join(occupiedFailedSlot, 'preserve.txt'), 'utf8'), 'do-not-clobber');
  assert.equal(fs.readFileSync(path.join(failedCollideBkp, 'old.txt'), 'utf8'), 'old');
  assert.equal(fs.readFileSync(path.join(failedCollideKit, 'new.txt'), 'utf8'), 'new');

  const missingRestore = courierMod.restoreKitTree(bkpFailRoot, path.join(bkpFailRoot, '.promptkit'), path.join(bkpFailRoot, '.promptkit-backup-missing'), 'update');
  assert.equal(missingRestore.ok, false, 'missing backup restore must return ok=false');
  const cleanDir = path.join(work, 'bkp-clean-test');
  fs.mkdirSync(cleanDir, { recursive: true });
  const cleanTarget = path.join(cleanDir, '.promptkit-backup-remove-me');
  fs.mkdirSync(cleanTarget);
  fs.writeFileSync(path.join(cleanTarget, 'a.txt'), 'ok');
  const cleanOk = courierMod.cleanupBackupDirectory(cleanTarget, version);
  assert.equal(cleanOk.ok, true, 'cleanupBackupDirectory removes writable backup');
  assert.equal(fs.existsSync(cleanTarget), false);
  if (process.platform !== 'win32' && typeof process.getuid === 'function' && process.getuid() !== 0) {
    const lockedParent = path.join(work, 'bkp-locked-parent');
    const lockedBkp = path.join(lockedParent, '.promptkit-backup-locked');
    fs.mkdirSync(lockedBkp, { recursive: true });
    fs.writeFileSync(path.join(lockedBkp, 'a.txt'), 'locked');
    fs.chmodSync(lockedParent, 0o555);
    try {
      const cleanFail = courierMod.cleanupBackupDirectory(lockedBkp, version);
      assert.equal(cleanFail.ok, false, 'cleanupBackupDirectory must report removal failure');
      assert.match(cleanFail.error, /failed to remove backup directory/);
    } finally {
      fs.chmodSync(lockedParent, 0o755);
    }
  }
  console.log('PASS|issue-925 unit, preflight, handshake, backup, restore, and cleanup fault-injection assertions');

  // Issue #924: conservative project-root resolution & diagnostic INIT_CWD classification.
  assert.equal(courierMod.isWindowsSystemRoot('C:\\Windows', { SystemRoot: 'C:\\WINDOWS' }), true);
  assert.equal(courierMod.isWindowsSystemRoot('c:/windows/', { SystemRoot: 'C:\\WINDOWS' }), true);
  assert.equal(courierMod.isWindowsSystemRoot('D:\\CustomWin', { WINDIR: 'd:\\customwin' }), true);
  assert.equal(courierMod.isWindowsSystemRoot('C:\\Windows\\Temp', { SystemRoot: 'C:\\WINDOWS' }), false);
  assert.equal(courierMod.isWindowsSystemRoot('C:\\Users\\dev\\proj', { SystemRoot: 'C:\\WINDOWS' }), false);

  for (const fq of ['C:\\Users\\dev\\proj', 'D:/proj', '\\\\wsl.localhost\\Ubuntu\\home\\u\\proj', '//server/share/proj']) {
    assert.equal(courierMod.isFullyQualifiedWindowsPath(fq), true, `expected fully qualified: ${fq}`);
  }
  for (const rel of ['', '   ', '.', './proj', '..\\proj', 'my-proj', '\\proj', '/proj', 'C:proj', 'C:.', ' C:\\Users\\dev\\proj', '\tD:/proj', ' \\\\wsl.localhost\\Ubuntu\\home\\u\\proj', ' //server/share/proj', '\\\\', '\\\\server', '\\\\server\\']) {
    assert.equal(courierMod.isFullyQualifiedWindowsPath(rel), false, `expected non-fully-qualified: ${rel}`);
  }

  assert.equal(courierMod.classifyInitCwd(undefined).kind, 'absent');
  assert.equal(courierMod.classifyInitCwd('   ').kind, 'absent');
  assert.equal(courierMod.classifyInitCwd('C:\\Windows').kind, 'non_unc');
  assert.equal(courierMod.classifyInitCwd('\\\\').kind, 'malformed_unc');
  assert.equal(courierMod.classifyInitCwd('\\\\server').kind, 'malformed_unc');
  assert.equal(courierMod.classifyInitCwd('\\\\server\\').kind, 'malformed_unc');
  assert.equal(courierMod.classifyInitCwd('\\\\wsl.localhost\\Ubuntu\\tmp', () => ({ isDirectory: () => true })).kind, 'unc_dir');
  assert.equal(courierMod.classifyInitCwd('\\\\wsl.localhost\\Ubuntu\\file.txt', () => ({ isDirectory: () => false })).kind, 'unc_non_dir');
  assert.equal(courierMod.classifyInitCwd('\\\\wsl.localhost\\Ubuntu\\missing', () => { throw Object.assign(new Error('nope'), { code: 'ENOENT' }); }).kind, 'missing_unc');
  assert.equal(courierMod.classifyInitCwd('\\\\wsl.localhost\\Ubuntu\\denied', () => { throw Object.assign(new Error('denied'), { code: 'EACCES' }); }).kind, 'inaccessible_unc');

  const winSysEnv = { SystemRoot: 'C:\\WINDOWS', WINDIR: 'C:\\WINDOWS', INIT_CWD: '\\\\wsl.localhost\\Ubuntu\\home\\u\\app' };
  const uncDirStat = () => ({ isDirectory: () => true });
  // Implicit %SystemRoot% + existing UNC INIT_CWD: refuse, diagnose consistent with cmd.exe fallback, never auto-adopt.
  const resUncDiag = courierMod.resolveProjectRoot(['--balanced'], {
    platform: 'win32',
    cwd: 'C:\\Windows',
    env: winSysEnv,
    statSync: uncDirStat,
    version,
    modeFlags: ['--update'],
    forwardedFlags: ['--balanced'],
  });
  assert.equal(resUncDiag.ok, false);
  assert.equal(resUncDiag.reason, 'implicit_system_root');
  assert.equal(resUncDiag.initCwdInfo.kind, 'unc_dir');
  assert.match(resUncDiag.message, /refusing unsafe implicit installation\/update in Windows system directory/);
  assert.match(resUncDiag.message, /consistent with cmd\.exe's UNC working-directory fallback/);
  assert.match(resUncDiag.message, /never adopted automatically/);
  assert.match(resUncDiag.message, /--update --balanced/);
  assert.match(resUncDiag.message, /#925 execution-policy preflight/);

  // Implicit %SystemRoot% + absent / non-UNC (npx.cmd) / file / missing / inaccessible / malformed INIT_CWD: all fail closed safely.
  for (const [envCase, statCase, expectedPattern] of [
    [{ SystemRoot: 'C:\\WINDOWS' }, uncDirStat, /cmd\.exe\/npx\.cmd falls back to c:\\windows\\/i],
    [{ SystemRoot: 'C:\\WINDOWS', INIT_CWD: 'C:\\Windows' }, uncDirStat, /cmd\.exe\/npx\.cmd falls back/],
    [{ SystemRoot: 'C:\\WINDOWS', INIT_CWD: '\\\\wsl.localhost\\Ubuntu\\not-a-dir' }, () => ({ isDirectory: () => false }), /not a directory/],
    [{ SystemRoot: 'C:\\WINDOWS', INIT_CWD: '\\\\wsl.localhost\\Ubuntu\\gone' }, () => { throw Object.assign(new Error('ENOENT'), { code: 'ENOENT' }); }, /nonexistent UNC path \(ENOENT/],
    [{ SystemRoot: 'C:\\WINDOWS', INIT_CWD: '\\\\wsl.localhost\\Ubuntu\\locked' }, () => { throw Object.assign(new Error('EACCES'), { code: 'EACCES' }); }, /inaccessible UNC path \(EACCES/],
    [{ SystemRoot: 'C:\\WINDOWS', INIT_CWD: '\\\\badonly' }, uncDirStat, /malformed UNC path/],
  ]) {
    const r = courierMod.resolveProjectRoot([], { platform: 'win32', cwd: 'c:\\windows\\', env: envCase, statSync: statCase, version, modeFlags: ['--force'], forwardedFlags: [] });
    assert.equal(r.ok, false);
    assert.match(r.message, expectedPattern);
  }

  // Relative, drive-relative, and leading-whitespace positional paths while cwd is SystemRoot must fail closed inside resolveProjectRoot itself.
  for (const badArg of ['.', './sub', 'my-project', '\\root-rel', 'C:project', ' C:\\Users\\dev\\proj', ' \\\\wsl.localhost\\Ubuntu\\home\\dev\\app']) {
    const relRes = courierMod.resolveProjectRoot([badArg], { platform: 'win32', cwd: 'C:\\Windows', env: winSysEnv, statSync: uncDirStat, version });
    assert.equal(relRes.ok, false, `must refuse invalid/relative arg '${badArg}' under SystemRoot`);
    assert.equal(relRes.reason, 'relative_under_system_root');
    assert.match(relRes.message, /relative or drive-relative path/);
  }

  // Explicit absolute local and UNC paths succeed even when cwd is SystemRoot, without calling statSync on INIT_CWD.
  let absStatCalls = 0;
  const forbidAbsStat = () => {
    absStatCalls += 1;
    throw new Error('classifyInitCwd must not stat INIT_CWD when explicit root is fully qualified');
  };
  const absLocal = courierMod.resolveProjectRoot(['C:\\Users\\dev\\My App'], { platform: 'win32', cwd: 'C:\\Windows', env: winSysEnv, statSync: forbidAbsStat, version });
  assert.equal(absLocal.ok, true);
  assert.equal(absLocal.root, 'C:\\Users\\dev\\My App');
  assert.equal(absLocal.initCwdInfo, null);
  const absUnc = courierMod.resolveProjectRoot(['\\\\wsl.localhost\\Ubuntu\\home\\dev\\app'], { platform: 'win32', cwd: 'C:\\Windows', env: winSysEnv, statSync: forbidAbsStat, version });
  assert.equal(absUnc.ok, true);
  assert.equal(absUnc.root, '\\\\wsl.localhost\\Ubuntu\\home\\dev\\app');
  assert.equal(absUnc.initCwdInfo, null);
  assert.equal(absStatCalls, 0, 'explicit fully qualified local/UNC roots must never probe INIT_CWD');

  // Relative paths in ordinary Windows directories preserve existing behavior; POSIX unaffected.
  const ordinaryRel = courierMod.resolveProjectRoot(['my-project'], { platform: 'win32', cwd: 'C:\\Users\\dev\\workspace', env: { SystemRoot: 'C:\\WINDOWS' }, version });
  assert.equal(ordinaryRel.ok, true);
  assert.equal(ordinaryRel.root, 'C:\\Users\\dev\\workspace\\my-project');
  const linuxRel = courierMod.resolveProjectRoot(['.'], { platform: 'linux', cwd: '/tmp/workspace', env: { INIT_CWD: '\\\\ignored' }, version });
  assert.equal(linuxRel.ok, true);
  assert.equal(linuxRel.root, path.resolve('/tmp/workspace', '.'));
  console.log('PASS|issue-924 root-resolution, relative-path guard, and INIT_CWD diagnostic unit matrix');

  // Issue #936: recognized WSL UNC parsing, raw-input & traversal safety, relative positional-root
  // boundary, resolved PKG.version preservation, generic fallback, and stub shell round-trip.
  for (const [rawWsl, exp] of [
    ['\\\\wsl.localhost\\Ubuntu\\workspaces\\u\\app', { distro: 'Ubuntu', linuxPath: '/workspaces/u/app' }],
    ['\\\\WSL.LOCALHOST\\Ubuntu-22.04\\srv\\My App\\', { distro: 'Ubuntu-22.04', linuxPath: '/srv/My App' }],
    ['\\\\wsl$\\Debian\\var\\repo', { distro: 'Debian', linuxPath: '/var/repo' }],
    ['//wsl.localhost/Ubuntu/workspaces/u/proj', { distro: 'Ubuntu', linuxPath: '/workspaces/u/proj' }],
    ['//wsl$/kali-linux/workspaces/kali/code/', { distro: 'kali-linux', linuxPath: '/workspaces/kali/code' }],
    ['\\\\wsl.localhost\\Ubuntu/mixed\\slashes/proj', { distro: 'Ubuntu', linuxPath: '/mixed/slashes/proj' }],
  ]) {
    assert.deepEqual(courierMod.parseWslUncPath(rawWsl), exp, `expected WSL UNC parse for ${rawWsl}`);
  }
  for (const badOrNonWsl of [
    '',
    null,
    undefined,
    'C:\\Users\\dev\\proj',
    '\\\\fileserver\\team\\proj',
    '//server/share/proj',
    '\\\\wsl.localhost.evil.com\\Ubuntu\\home\\u\\proj',
    '\\\\wsl.localhost\\Ubuntu',
    '\\\\wsl.localhost\\Ubuntu\\',
    '//wsl$/Debian/',
    '\\\\wsl.localhost\\..\\proj',
    '\\\\wsl.localhost\\.\\proj',
    '\\\\wsl.localhost\\Ubuntu\\home\\dev\\..\\app',
    '\\\\wsl.localhost\\Ubuntu\\..\\..\\project',
    '\\\\wsl.localhost\\Ubuntu\\.\\app',
    '\\\\wsl.localhost\\Ubuntu\\\\app',
    ' \\\\wsl.localhost\\Ubuntu\\home\\u\\app',
    '\\\\wsl.localhost\\Ubuntu\\home\\u\\app\n',
    '\\\\wsl.localhost\\Ubuntu\\home\\u\\app\r\n',
    '\\\\wsl.localhost\\Ubuntu\x1b[31m\\home\\u\\app',
    '\\\\wsl.localhost\\Ubuntu\x00\\home\\u\\app',
    '\\\\wsl.localhost\\Ubuntu\\home\\u\\bad\tname',
  ]) {
    assert.equal(courierMod.parseWslUncPath(badOrNonWsl), null, `must fall back cleanly for ${JSON.stringify(badOrNonWsl)}`);
  }

  // Context 1 (#924): INIT_CWD unc_dir produces concrete distro + POSIX path command with resolved version and flags,
  // and retains explicit INIT_CWD target in Option 2 only when no positional argument was supplied.
  assert.match(resUncDiag.message, /For a WSL2\/Linux share \(distro 'Ubuntu', recommended\), run inside WSL via native WSL\/Linux Node\.js & npm: npx promptkit-os@9\.8\.7 --update --balanced \/home\/u\/app/);
  assert.match(resUncDiag.message, /2\) Or pass an explicit fully qualified project root \([^\n]+\): npx promptkit-os@9\.8\.7 --update --balanced \\\\wsl\.localhost\\Ubuntu\\home\\u\\app/);
  assert.match(resUncDiag.message, /3\) Or target a local directory path: npx promptkit-os@9\.8\.7 --update --balanced C:\\path\\to\\project/);
  assert.doesNotMatch(resUncDiag.message, /<wsl-linux-project-path>/);

  // Raw trailing newline / leading space in INIT_CWD must fall back cleanly even though classifyInitCwd trims .raw.
  for (const dirtyInitCwd of [
    '\\\\wsl.localhost\\Ubuntu\\home\\u\\app\n',
    '  \\\\wsl.localhost\\Ubuntu\\home\\u\\app',
    '\\\\wsl.localhost\\Ubuntu\\home\\dev\\..\\app',
    '\\\\wsl.localhost\\Ubuntu\\',
    '\\\\fileserver\\team\\proj',
  ]) {
    const fallbackRes = courierMod.resolveProjectRoot(['--update', '--balanced'], {
      platform: 'win32',
      cwd: 'C:\\Windows',
      env: { SystemRoot: 'C:\\WINDOWS', INIT_CWD: dirtyInitCwd },
      statSync: uncDirStat,
      version: '2.12.2',
      modeFlags: ['--update'],
      forwardedFlags: ['--balanced'],
    });
    assert.equal(fallbackRes.ok, false);
    assert.match(fallbackRes.message, /npx promptkit-os@2\.12\.2 --update --balanced '<wsl-linux-project-path>'/, `expected generic fallback for ${JSON.stringify(dirtyInitCwd)}`);
  }

  // Explicit no-positional vs. ambiguous explicit positional roots (empty string, relative, drive-relative, leading-whitespace)
  // under %SystemRoot% with unc_dir INIT_CWD: only true implicit invocation may emit concrete INIT_CWD targets.
  const ambInitCwd = '//wsl$/Ubuntu/workspaces/dev';
  const ambEnv = { SystemRoot: 'C:\\WINDOWS', WINDIR: 'C:\\WINDOWS', INIT_CWD: ambInitCwd };
  const implicitOkDiag = courierMod.resolveProjectRoot(['--force'], {
    platform: 'win32',
    cwd: 'C:\\Windows',
    env: ambEnv,
    statSync: uncDirStat,
    version: '2.12.2',
    modeFlags: ['--force'],
    forwardedFlags: [],
  });
  assert.equal(implicitOkDiag.ok, false);
  assert.equal(implicitOkDiag.reason, 'implicit_system_root');
  assert.deepEqual(implicitOkDiag.message.match(/npx [^\n]+/g), [
    'npx promptkit-os@2.12.2 --force /workspaces/dev',
    "npx promptkit-os@2.12.2 --force '//wsl$/Ubuntu/workspaces/dev'",
    'npx promptkit-os@2.12.2 --force C:\\path\\to\\project',
  ]);

  for (const relPos of [
    '',
    'my-project',
    'C:sub',
    '.',
    './sub',
    ' C:\\Users\\dev\\proj',
    ' \\\\wsl.localhost\\Ubuntu\\home\\dev\\app',
  ]) {
    const relAmb = courierMod.resolveProjectRoot(['--force', relPos], {
      platform: 'win32',
      cwd: 'C:\\Windows',
      env: ambEnv,
      statSync: uncDirStat,
      version: '2.12.2',
      modeFlags: ['--force'],
      forwardedFlags: [],
    });
    assert.equal(relAmb.ok, false);
    assert.equal(relAmb.reason, 'relative_under_system_root', `positional ${JSON.stringify(relPos)} must fail as relative_under_system_root`);
    assert.ok(relAmb.message.includes(`refusing to resolve relative or drive-relative path '${relPos}'`), `positional ${JSON.stringify(relPos)} must report explicit refusal`);
    const emittedCmds = relAmb.message.match(/npx [^\n]+/g);
    assert.deepEqual(emittedCmds, [
      "npx promptkit-os@2.12.2 --force '<wsl-linux-project-path>'",
      'npx promptkit-os@2.12.2 --force \\\\server\\share\\project',
      'npx promptkit-os@2.12.2 --force C:\\path\\to\\project',
    ], `ambiguous explicit positional ${JSON.stringify(relPos)} must emit generic placeholders in all recovery options`);
    for (const cmdLine of emittedCmds) {
      assert.ok(!cmdLine.includes('/workspaces/dev'), `command '${cmdLine}' must not suggest INIT_CWD POSIX path alone`);
      assert.ok(!cmdLine.includes(ambInitCwd), `command '${cmdLine}' must not suggest INIT_CWD UNC path alone`);
    }
  }

  // Context 2 (#925 PREFLIGHT_FAILED): formatPreflightFailure uses explicit UNC target & preserves resolved version/flags,
  // while falling back conservatively when rawTargetInput has traversal even if root was normalized.
  const pfMsgConcrete = courierMod.formatPreflightFailure({
    version: '2.12.2',
    modeFlags: ['--update'],
    forwardedFlags: ['--balanced', '--host=claude'],
    root: '\\\\wsl$\\Debian\\tmp\\My App',
    rawTargetInput: '//wsl$/Debian/tmp/My App',
    detail: 'SecurityError: File is not digitally signed.',
    policyRejected: true,
  });
  assert.match(pfMsgConcrete, /For WSL distro 'Debian', run inside WSL via native WSL\/Linux Node\.js & npm \(not Windows node\.exe inside Git Bash\/WSL\): npx promptkit-os@2\.12\.2 --update --balanced --host=claude '\/tmp\/My App'/);
  assert.doesNotMatch(pfMsgConcrete, /<wsl-linux-project-path>/);

  const pfMsgTraversalFallback = courierMod.formatPreflightFailure({
    version: '2.12.2',
    modeFlags: ['--force'],
    forwardedFlags: ['--lite'],
    root: '\\\\wsl.localhost\\Ubuntu\\home\\app',
    rawTargetInput: '\\\\wsl.localhost\\Ubuntu\\home\\dev\\..\\app',
    detail: 'SecurityError',
    policyRejected: true,
  });
  assert.match(pfMsgTraversalFallback, /npx promptkit-os@2\.12\.2 --force --lite '<wsl-linux-project-path>'/);

  const pfMsgNonWslFallback = courierMod.formatPreflightFailure({
    version: '2.12.2',
    modeFlags: ['--update'],
    forwardedFlags: ['--balanced'],
    root: '\\\\fileserver\\team\\proj',
    rawTargetInput: '\\\\fileserver\\team\\proj',
    detail: 'SecurityError',
    policyRejected: true,
  });
  assert.match(pfMsgNonWslFallback, /npx promptkit-os@2\.12\.2 --update --balanced '<wsl-linux-project-path>'/);

  // Disposable argument-capturing stub round-trip test (verifies literal POSIX shell execution
  // of generated recovery commands without invoking the real courier).
  const stubBinDir = path.join(work, 'wsl-stub-bin');
  fs.mkdirSync(stubBinDir, { recursive: true });
  const capturedArgvFile = path.join(work, 'wsl-captured-argv.txt');
  const stubNpxPath = path.join(stubBinDir, 'npx');
  fs.writeFileSync(
    stubNpxPath,
    `#!/usr/bin/env sh\n: > "${capturedArgvFile.replace(/\\/g, '/')}"\nfor a in "$@"; do printf '%s\\n' "$a" >> "${capturedArgvFile.replace(/\\/g, '/')}"; done\n`,
    'utf8'
  );
  fs.chmodSync(stubNpxPath, 0o755);

  const specialSegment = "My O'App \"quoted\" $(echo PWNED) `id`; & $HOME café —";
  const uncSpecial924 = `\\\\wsl.localhost\\Ubuntu\\workspaces\\dev\\${specialSegment}`;
  const expectedPosixSpecial = `/workspaces/dev/${specialSegment}`;
  const res924Special = courierMod.resolveProjectRoot(['--update', '--balanced'], {
    platform: 'win32',
    cwd: 'C:\\Windows',
    env: { SystemRoot: 'C:\\WINDOWS', INIT_CWD: uncSpecial924 },
    statSync: uncDirStat,
    version: '2.12.2',
    modeFlags: ['--update'],
    forwardedFlags: ['--balanced'],
  });
  const m924 = res924Special.message.match(/native WSL\/Linux Node\.js & npm: (npx [^\n]+)/);
  assert.ok(m924, `expected extracted command in #924 diagnostic: ${res924Special.message}`);

  const pf925Special = courierMod.formatPreflightFailure({
    version: '2.12.2',
    modeFlags: ['--force'],
    forwardedFlags: ['--lite', '--host=claude'],
    root: uncSpecial924,
    rawTargetInput: uncSpecial924,
    detail: 'SecurityError',
    policyRejected: true,
  });
  const m925 = pf925Special.match(/\(not Windows node\.exe inside Git Bash\/WSL\): (npx [^\n]+)/);
  assert.ok(m925, `expected extracted command in #925 diagnostic: ${pf925Special}`);

  const stubEnv = {
    ...process.env,
    PATH: `${stubBinDir}${path.delimiter}${process.env.PATH || ''}`,
    HOME: '/SHOULD_NOT_EXPAND',
    MSYS_NO_PATHCONV: '1',
    MSYS2_ARG_CONV_EXCL: '*',
  };
  for (const [label, cmd, expectedArgs] of [
    ['924-stub-roundtrip', m924[1], ['promptkit-os@2.12.2', '--update', '--balanced', expectedPosixSpecial]],
    ['925-stub-roundtrip', m925[1], ['promptkit-os@2.12.2', '--force', '--lite', '--host=claude', expectedPosixSpecial]],
  ]) {
    const shRun = spawnSync('sh', ['-c', cmd], { env: stubEnv, encoding: 'utf8' });
    assert.equal(shRun.status, 0, `${label} failed: ${shRun.stderr}`);
    const actualArgs = fs.readFileSync(capturedArgvFile, 'utf8').replace(/\r\n/g, '\n').replace(/\n$/, '').split('\n');
    assert.deepEqual(actualArgs, expectedArgs, `${label} literal argv mismatch`);
  }
  console.log('PASS|issue-936 WSL UNC parsing, conservative fallback, version/flag preservation, and stub round-trip matrix');

  // Subprocess checks confirming --help and relative project paths work cleanly with zero regressions.
  run('help-flag-unaffected', good, { args: ['--help'], omitRoot: true, skipProjectSetup: true, skipProjectChecks: true, exit: 0, fetch: false, install: false, stdoutMessage: /promptkit-os <version>[\s\S]*Usage:/ });
  const relParent = path.join(work, 'projects', 'rel-parent');
  const relChild = path.join(relParent, 'sub-proj');
  fs.mkdirSync(relChild, { recursive: true });
  fs.writeFileSync(path.join(relChild, 'keep.txt'), 'untouched');
  run('ordinary-relative-positional-root', good, { root: relChild, existingRoot: true, cwd: relParent, args: ['--balanced'], positionalArg: 'sub-proj', kitEntries: ['init.sh', 'init.ps1', 'engine.json'], message: /verified release tarball integrity/ });

  // Live Windows host subprocess checks against real %SystemRoot% (zero mutation / zero fetch).
  if (process.platform === 'win32') {
    const sysRoot = process.env.SystemRoot || process.env.WINDIR;
    assert.ok(sysRoot, 'win32 live checks require SystemRoot or WINDIR');
    assert.ok(fs.existsSync(sysRoot), `win32 live checks require an existing system root: ${sysRoot}`);
      run('win32-systemroot-implicit-refusal', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--update', '--balanced'], omitRoot: true, initCwd: sysRoot, exit: 1, fetch: false, install: false, message: /refusing unsafe implicit installation\/update in Windows system directory/ });
      run('win32-systemroot-dot-refusal', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--update'], positionalArg: '.', initCwd: null, exit: 1, fetch: false, install: false, message: /relative or drive-relative path '\.' under Windows system directory/ });
      run('win32-systemroot-drive-relative-refusal', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--balanced'], positionalArg: 'C:project', initCwd: null, exit: 1, fetch: false, install: false, message: /relative or drive-relative path 'C:project'/ });
      run('win32-systemroot-leading-space-local-refusal', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--balanced'], positionalArg: ' C:\\Users\\dev\\proj', initCwd: null, exit: 1, fetch: false, install: false, message: /relative or drive-relative path ' C:\\Users\\dev\\proj' under Windows system directory/ });
      run('win32-systemroot-leading-space-unc-refusal', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--balanced'], positionalArg: ' \\\\server\\share\\proj', initCwd: null, exit: 1, fetch: false, install: false, message: /relative or drive-relative path ' \\\\server\\share\\proj' under Windows system directory/ });
      run('win32-systemroot-help-ok', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--help'], omitRoot: true, exit: 0, fetch: false, install: false, stdoutMessage: /Usage:/ });
      const explicitFromSysRoot = path.join(work, 'projects', 'win32-explicit-from-sysroot');
      fs.mkdirSync(explicitFromSysRoot, { recursive: true });
      fs.writeFileSync(path.join(explicitFromSysRoot, 'keep.txt'), 'untouched');
      run('win32-systemroot-explicit-abs-succeeds', good, { root: explicitFromSysRoot, existingRoot: true, cwd: sysRoot, args: ['--balanced'], kitEntries: ['init.sh', 'init.ps1', 'engine.json'], message: /verified release tarball integrity/ });
      const existingUncProbeDir = '\\\\wsl.localhost\\Ubuntu\\tmp';
      let hasWslUnc = false;
      try { hasWslUnc = fs.statSync(existingUncProbeDir).isDirectory(); } catch (_) { hasWslUnc = false; }
      if (hasWslUnc) {
        win32WslUncAvailable = true;
        run('win32-systemroot-unc-init-cwd-diagnostic', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--update', '--balanced'], omitRoot: true, initCwd: existingUncProbeDir, exit: 1, fetch: false, install: false, message: /consistent with cmd\.exe's UNC working-directory fallback[\s\S]*never adopted automatically[\s\S]*distro 'Ubuntu'[\s\S]*npx promptkit-os@9\.8\.7 --update --balanced \/tmp/ });
        run('win32-systemroot-unc-init-cwd-ambiguous-positional', good, { root: sysRoot, existingRoot: true, skipProjectSetup: true, skipProjectChecks: true, cwd: sysRoot, args: ['--force'], positionalArg: 'my-project', initCwd: existingUncProbeDir, exit: 1, fetch: false, install: false, message: /npx promptkit-os@9\.8\.7 --force '<wsl-linux-project-path>'[\s\S]*npx promptkit-os@9\.8\.7 --force \\\\server\\share\\project[\s\S]*npx promptkit-os@9\.8\.7 --force C:\\path\\to\\project/ });
      } else {
        console.log(`SKIP|win32-wsl-unc-live-cases: 2 cases skipped (${existingUncProbeDir} is unavailable or not a directory)`);
      }
  }

  const expectedCases = process.platform === 'win32' ? 53 + (win32WslUncAvailable ? 2 : 0) : 46;
  assert.equal(cases, expectedCases,
    `unexpected executable courier policy fixture count: ${cases} (expected ${expectedCases}; platform=${process.platform}${process.platform === 'win32' ? `, wslUnc=${win32WslUncAvailable}` : ''})`);
  console.log(`PASS|${cases} executable courier policy fixtures (stub archive, no real installer)`);
} finally {
  if (!work.startsWith(path.resolve(os.tmpdir()) + path.sep)) throw new Error('refusing to remove unexpected fixture path');
  fs.rmSync(work, { recursive: true, force: true });
}
NODE_FIXTURE
