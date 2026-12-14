#!/usr/bin/env bash
# Wrapper smoke test — network-dependent, so it runs in CI (release-npm job), NOT in the
# offline contract suites. Verifies the AC-1 equivalence claim: the npx courier produces a
# .promptkit/ tree whose generated artifacts match the canonical installer path, exercises
# the packaged courier binary directly, and verifies idempotency (directive count stays 1).
#
# Usage: PROMPTKIT_VERSION=1.9.0 bash test/smoke.sh   (a leading "v" is also accepted)
set -euo pipefail

VERSION="${PROMPTKIT_VERSION:-}"
if [ -z "$VERSION" ]; then
    echo "SKIP: PROMPTKIT_VERSION not set (network test; runs only in the release job)"
    exit 0
fi
# The release-tag URL below prepends "v". Strip a caller-supplied prefix so "v1.9.0" and
# "1.9.0" are equivalent — otherwise the documented "v1.9.0" form builds "vv1.9.0" and 404s
# in a way that reads like a missing tag rather than a malformed argument.
VERSION="${VERSION#v}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${PROMPTKIT_REPO_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || (cd "$HERE/../.." && pwd))}"
WORK="$(mktemp -d)"

cleanup() {
    rm -rf "$WORK"
}
trap cleanup EXIT

echo "== 1. courier install (exercise packaged courier binary) =="
# Stage a copy of the courier package in a temporary directory before packing.
# This prevents modifying the working tree's package/package.json, preserving any
# unstaged local edits across smoke test execution (R1).
STAGE_PKG_DIR="$WORK/pkg-stage"
mkdir -p "$STAGE_PKG_DIR"
cp -R "$REPO_ROOT/package/." "$STAGE_PKG_DIR/"

# Sync version in the staged copy
(cd "$STAGE_PKG_DIR" && npm version "$VERSION" --no-git-tag-version --allow-same-version >/dev/null)

EXPECTED_DIGEST="$(PROMPTKIT_REPO_ROOT="$REPO_ROOT" PROMPTKIT_VERSION="$VERSION" node - <<'NODE'
const path = require('node:path');
const modulePath = path.join(process.env.PROMPTKIT_REPO_ROOT, 'package/bin/promptkit-os.js');
const courier = require(modulePath);
process.stdout.write(courier.TARBALL_SHA256_BY_VERSION[process.env.PROMPTKIT_VERSION] || '');
NODE
)"
if [ "${PROMPTKIT_REQUIRE_INTEGRITY_PIN:-}" = "1" ] && ! printf '%s' "$EXPECTED_DIGEST" | grep -Eq '^[0-9a-f]{64}$'; then
    echo "FAIL: no valid courier integrity pin for $VERSION"
    exit 1
fi

PACK_DIR="$WORK/pack"
mkdir -p "$PACK_DIR"
(cd "$STAGE_PKG_DIR" && npm pack --pack-destination "$PACK_DIR" >/dev/null)
TARBALL=$(find "$PACK_DIR" -name "promptkit-os-*.tgz" | head -1)
[ -n "$TARBALL" ] || { echo "FAIL: npm pack failed to produce tarball"; exit 1; }
tar -xzf "$TARBALL" -C "$PACK_DIR" || { echo "FAIL: could not extract courier tarball $TARBALL"; exit 1; }
COURIER_BIN="$PACK_DIR/package/bin/promptkit-os.js"
chmod +x "$COURIER_BIN"

COURIER_DIR="$WORK/courier"
mkdir -p "$COURIER_DIR"
# Capture, don't die: a failing courier must still print its diagnostic (the
# installer's own message is the fastest route to the platform-specific cause).
set +e
INSTALL_OUTPUT="$(cd "$COURIER_DIR" && PROMPTKIT_NO_INTERACTIVE=1 node "$COURIER_BIN" --balanced "$COURIER_DIR" 2>&1)"
COURIER_STATUS=$?
set -e
printf '%s\n' "$INSTALL_OUTPUT"
if [ "$COURIER_STATUS" -ne 0 ]; then
    echo "FAIL: courier install exited $COURIER_STATUS (output above)"
    exit 1
fi
# Regression guard for the v2.0.0 smoke failure: the courier path must stamp the
# release version. The canonical path asserts the same stamp below; section 3 keeps
# strict full-file equality (no row filtering) so both halves must agree byte-for-byte.
grep -q "^- \*\*Engine Version\*\*: v$VERSION @ " "$COURIER_DIR/docs/STATE.md" || { echo "FAIL: courier Engine Version stamp missing v$VERSION"; exit 1; }
echo "  ok: courier Engine Version stamp carries v$VERSION"
# Issue #901: the courier writes an installer-owned identity record with the
# verified tarball digest (archive provenance; doctor states extracted-file
# drift is unmeasured).
ENGINE_JSON="$COURIER_DIR/.promptkit/engine.json"
[ -f "$ENGINE_JSON" ] || { echo "FAIL: courier did not write .promptkit/engine.json"; exit 1; }
grep -q "\"version\": \"$VERSION\"" "$ENGINE_JSON" || { echo "FAIL: engine.json version mismatch"; exit 1; }
grep -q "\"channel\": \"courier\"" "$ENGINE_JSON" || { echo "FAIL: engine.json channel mismatch"; exit 1; }
grep -q "\"release_tag\": \"v$VERSION\"" "$ENGINE_JSON" || { echo "FAIL: engine.json release_tag mismatch"; exit 1; }
grep -Eq "\"tarball_sha256\": \"[0-9a-f]{64}\"" "$ENGINE_JSON" || { echo "FAIL: engine.json tarball_sha256 is not 64-char lowercase hex"; exit 1; }
if [ -n "$EXPECTED_DIGEST" ]; then
    grep -q "\"tarball_sha256\": \"$EXPECTED_DIGEST\"" "$ENGINE_JSON" || { echo "FAIL: engine.json tarball_sha256 != verified pin"; exit 1; }
fi
grep -Eq "\"installed_at\": \"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?Z\"" "$ENGINE_JSON" || { echo "FAIL: engine.json installed_at is not UTC ISO-8601"; exit 1; }
echo "  ok: engine.json identity record carries v$VERSION provenance"
if [ "${PROMPTKIT_REQUIRE_INTEGRITY_PIN:-}" = "1" ]; then
    printf '%s' "$INSTALL_OUTPUT" | grep -q "verified release tarball integrity" || { echo "FAIL: courier did not verify release tarball integrity"; exit 1; }
    if printf '%s' "$INSTALL_OUTPUT" | grep -q "no integrity pin"; then echo "FAIL: courier warned about a missing integrity pin"; exit 1; fi
fi

if [ "${PROMPTKIT_REQUIRE_INTEGRITY_PIN:-}" = "1" ]; then
    echo "== 1a. corrupted pin fails before extraction =="
    CORRUPT_DIR="$WORK/corrupt-pin"
    mkdir -p "$CORRUPT_DIR"
    set +e
    CORRUPT_OUTPUT="$(cd "$CORRUPT_DIR" && PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_TARBALL_SHA256=0000000000000000000000000000000000000000000000000000000000000000 node "$COURIER_BIN" --balanced "$CORRUPT_DIR" 2>&1)"
    CORRUPT_STATUS=$?
    set -e
    [ "$CORRUPT_STATUS" -ne 0 ] || { echo "FAIL: corrupted pin unexpectedly succeeded"; exit 1; }
    printf '%s' "$CORRUPT_OUTPUT" | grep -q "tarball integrity mismatch" || { echo "FAIL: corrupted pin returned an unexpected error"; exit 1; }
    [ ! -e "$CORRUPT_DIR/.promptkit" ] || { echo "FAIL: corrupted pin extracted .promptkit"; exit 1; }
    echo "  ok: corrupted pin failed before extraction"
fi

echo "== 1b. courier guard: refuse silent overlay of existing .promptkit without --force =="
set +e
refusal_out=$( (cd "$COURIER_DIR" && PROMPTKIT_NO_INTERACTIVE=1 node "$COURIER_BIN" --balanced "$COURIER_DIR") 2>&1 )
refusal_code=$?
set -e

if [ "$refusal_code" -eq 0 ]; then
    echo "FAIL: courier should refuse to overlay an existing non-empty .promptkit without --force"
    exit 1
fi

if ! echo "$refusal_out" | grep -q "Refusing to overlay"; then
    echo "FAIL: courier failed but not with expected overlay refusal diagnostic. Output:"
    echo "$refusal_out"
    exit 1
fi
# #848: an existing courier install must be pointed at the supported in-place
# door, not at a hand-rolled rm -rf that leaves the project with no install if
# the follow-up download fails.
if ! echo "$refusal_out" | grep -q "npx promptkit-os@latest --update"; then
    echo "FAIL: overlay refusal does not recommend 'npx promptkit-os@latest --update'. Output:"
    echo "$refusal_out"
    exit 1
fi
echo "  ok: courier cleanly refuses to overlay non-empty directory and recommends --update"

echo "== 2. canonical submodule-path install (git materialization of the same tag) =="
CANON_DIR="$WORK/canonical"
mkdir -p "$CANON_DIR/.promptkit"
# Materialize the tag under test from git instead of copying the working tree. Copying
# $REPO_ROOT compares the release tarball against whatever happens to be checked out, so any
# version other than HEAD fails on version drift (23- vs 24-workflow PROMPTKIT.md) rather than
# on the courier-vs-canonical property this test exists to prove. git archive also keeps the
# two doors comparable: tracked files only, exec bit preserved, no VCS metadata to strip.
git -C "$REPO_ROOT" archive "v$VERSION" | tar -x -C "$CANON_DIR/.promptkit"
chmod +x "$CANON_DIR/.promptkit/init.sh"
# The canonical tree must carry the same release version the courier stamps:
# without it init.sh defaults to "unknown @ unknown" while the courier stamps
# "v$VERSION", failing the strict section-3 equality below (v2.0.0 smoke failure).
(cd "$CANON_DIR" && PROMPTKIT_NO_INTERACTIVE=1 bash .promptkit/init.sh --balanced "$CANON_DIR" "--engine-version=v$VERSION")
grep -q "^- \*\*Engine Version\*\*: v$VERSION @ " "$CANON_DIR/docs/STATE.md" || { echo "FAIL: canonical Engine Version stamp missing v$VERSION"; exit 1; }
echo "  ok: canonical Engine Version stamp carries v$VERSION"

echo "== 3. equivalence: generated artifacts must match =="
for f in PROMPTKIT.md docs/STATE.md AGENTS.md; do
    if ! diff -q "$COURIER_DIR/$f" "$CANON_DIR/$f" >/dev/null; then
        echo "FAIL: $f differs between courier and canonical paths"
        diff "$COURIER_DIR/$f" "$CANON_DIR/$f" | head -20
        exit 1
    fi
    echo "  ok: $f identical"
done

for d in tasks specs adrs tests; do
    [ -d "$COURIER_DIR/docs/$d" ] || { echo "FAIL: missing docs/$d"; exit 1; }
    echo "  ok: docs/$d present"
done

echo "== 4. idempotency (directive count must remain 1) =="
(cd "$COURIER_DIR" && PROMPTKIT_NO_INTERACTIVE=1 node "$COURIER_BIN" --force --balanced "$COURIER_DIR")
COUNT="$(grep -c '<!-- PROMPTKIT_START -->' "$COURIER_DIR/AGENTS.md")"
[ "$COUNT" -eq 1 ] || { echo "FAIL: directive count = $COUNT (expected 1)"; exit 1; }
echo "  ok: directive count = 1"
[ -f "$COURIER_DIR/.promptkit/engine.json" ] || { echo "FAIL: engine.json lost on --force re-run"; exit 1; }
echo "  ok: engine.json present after --force re-run"
if ls -d "$COURIER_DIR"/.promptkit-backup-* "$COURIER_DIR"/.promptkit-staging-* >/dev/null 2>&1; then
    echo "FAIL: backup or staging directory left behind after successful courier run"
    exit 1
fi
if ls "$COURIER_DIR/.promptkit"/.promptkit-preflight-probe-* >/dev/null 2>&1; then
    echo "FAIL: preflight probe left behind in .promptkit/"
    exit 1
fi
echo "  ok: no backup, staging, or preflight probe leftovers"

echo "== 5. removal leaves nothing =="
rm -rf "$COURIER_DIR/.promptkit" "$COURIER_DIR/PROMPTKIT.md" "$COURIER_DIR/docs/STATE.md"
[ ! -d "$COURIER_DIR/.promptkit" ] || { echo "FAIL: .promptkit survived removal"; exit 1; }
echo "  ok: removal contract holds"

echo "SMOKE PASS (version $VERSION)"
