#!/usr/bin/env bash
# Release-archive export fixture (issue #787).
#
# Extracts `git archive HEAD` - which honours the .gitattributes export-ignore
# rules - and asserts the consumer contract of the extracted archive:
#
#   1. Every maintainer-only tree is absent and the extracted file count drops
#      by more than 80% against the tracked tree.
#   2. No relative Markdown link in a shipped file targets an excluded tree.
#   3. Installing from the extracted tree with init.sh passes
#      check-setup-assert.sh, check-doctor.sh and validate-references.sh --strict.
#
# The PowerShell twin (run-release-archive-export-tests.ps1) asserts the same
# contract through init.ps1 and the .ps1 checkers.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/promptkit-archive-export.XXXXXX")"
trap 'rm -rf "$TEMP_ROOT"' EXIT

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf 'PASS|%s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL|%s\n' "$1" >&2; }

KIT="$TEMP_ROOT/kit"
PROJECT="$TEMP_ROOT/project"
mkdir -p "$KIT" "$PROJECT"

git -C "$REPO_ROOT" archive --format=tar HEAD | tar -xf - -C "$KIT"

EXCLUDED=(benchmarks docs/internal docs/releases docs/tasks docs/reviews docs/archive docs/tests scripts/tests .github)
for path in "${EXCLUDED[@]}"; do
    if [ -e "$KIT/$path" ]; then
        fail "excluded tree present in the archive: $path"
    else
        pass "excluded from the archive: $path"
    fi
done
if [ -e "$KIT/.gitattributes" ]; then
    fail 'the archive carries .gitattributes'
else
    pass 'excluded from the archive: .gitattributes'
fi

for path in init.sh init.ps1 PROMPTKIT.md README.md QUICKSTART.md FAQ.md LICENSE SECURITY.md; do
    if [ -f "$KIT/$path" ]; then
        pass "consumer path retained: $path"
    else
        fail "consumer path missing from the archive: $path"
    fi
done
for path in workflows protocols templates package docs/stacks docs/recipes docs/adrs; do
    if [ -d "$KIT/$path" ]; then
        pass "consumer directory retained: $path"
    else
        fail "consumer directory missing from the archive: $path"
    fi
done
if [ -f "$KIT/docs/references/checkpoint-examples.md" ]; then
    pass "consumer path retained: docs/references/checkpoint-examples.md"
else
    fail "consumer path missing from the archive: docs/references/checkpoint-examples.md"
fi
if [ -f "$KIT/docs/references/route-matrix-reference.md" ]; then
    pass "consumer path retained: docs/references/route-matrix-reference.md"
else
    fail "consumer path missing from the archive: docs/references/route-matrix-reference.md"
fi
if [ -f "$KIT/docs/references/design-system-reference.md" ]; then
    pass "consumer path retained: docs/references/design-system-reference.md"
else
    fail "consumer path missing from the archive: docs/references/design-system-reference.md"
fi

TRACKED=$(git -C "$REPO_ROOT" ls-tree -r --name-only HEAD | wc -l | tr -d ' ')
EXTRACTED=$(find "$KIT" -type f | wc -l | tr -d ' ')
if [ "$EXTRACTED" -gt $((TRACKED / 5)) ]; then
    fail "archive reduction is below 80%: extracted=$EXTRACTED tracked=$TRACKED"
else
    pass "archive reduction above 80%: extracted=$EXTRACTED tracked=$TRACKED"
fi

if python3 - "$KIT" "${EXCLUDED[@]}" <<'PY'
import os
import posixpath
import re
import sys

kit = sys.argv[1]
excluded = tuple(path + "/" for path in sys.argv[2:])
bad = []
for root, _dirs, files in os.walk(kit):
    for name in sorted(files):
        if not name.endswith(".md"):
            continue
        full = os.path.join(root, name)
        rel = os.path.relpath(full, kit).replace(os.sep, "/")
        with open(full, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
        for match in re.finditer(r"\]\(([^)\s]+)", text):
            target = match.group(1).split("#", 1)[0]
            if not target or target.startswith("/") or re.match(r"^[A-Za-z][A-Za-z0-9+.-]*:", target):
                continue
            resolved = posixpath.normpath(posixpath.join(posixpath.dirname(rel), target))
            if resolved.startswith("../"):
                continue
            if any(resolved == path.rstrip("/") or resolved.startswith(path) for path in excluded):
                bad.append(f"{rel} -> {target}")
for entry in bad:
    print(f"FAIL|relative link targets an excluded tree: {entry}")
sys.exit(1 if bad else 0)
PY
then
    pass 'no shipped relative link targets an excluded tree'
else
    FAIL=$((FAIL + 1))
fi

cp -R "$KIT" "$PROJECT/.promptkit"
if [ -f "$PROJECT/.promptkit/docs/references/checkpoint-examples.md" ]; then
    pass "installed path retained: .promptkit/docs/references/checkpoint-examples.md"
else
    fail "installed path missing: .promptkit/docs/references/checkpoint-examples.md"
fi
if [ -f "$PROJECT/.promptkit/docs/references/route-matrix-reference.md" ]; then
    pass "installed path retained: .promptkit/docs/references/route-matrix-reference.md"
else
    fail "installed path missing: .promptkit/docs/references/route-matrix-reference.md"
fi
if [ -f "$PROJECT/.promptkit/docs/references/design-system-reference.md" ]; then
    pass "installed path retained: .promptkit/docs/references/design-system-reference.md"
else
    fail "installed path missing: .promptkit/docs/references/design-system-reference.md"
fi
if ( cd "$PROJECT" && PROMPTKIT_NO_INTERACTIVE=1 bash .promptkit/init.sh --host=agents --balanced </dev/null >"$TEMP_ROOT/init.log" 2>&1 ); then
    pass 'init.sh installed the extracted archive'
else
    fail 'init.sh failed against the extracted archive'
    sed -n '1,40p' "$TEMP_ROOT/init.log" >&2
fi

if bash "$PROJECT/.promptkit/scripts/check-setup-assert.sh" "$PROJECT" "$PROJECT/.promptkit" .promptkit >"$TEMP_ROOT/assert.log" 2>&1; then
    pass 'check-setup-assert.sh passed inside the extracted tree'
else
    fail 'check-setup-assert.sh failed inside the extracted tree'
    sed -n '1,40p' "$TEMP_ROOT/assert.log" >&2
fi
if grep -Eq '^ASSERT\|[^|]+\|tree\|OK' "$TEMP_ROOT/assert.log"; then
    pass 'check-setup-assert.sh classified the install door and its tree as OK'
else
    fail 'check-setup-assert.sh did not report a passing install door'
fi

if bash "$PROJECT/.promptkit/scripts/check-doctor.sh" "$PROJECT" >"$TEMP_ROOT/doctor-missing.log" 2>&1; then
    fail 'check-doctor.sh certified a git-less install with no engine.json'
else
    if grep -q $'engine-identity\tMISSING\t' "$TEMP_ROOT/doctor-missing.log"; then
        pass 'check-doctor.sh fails closed with engine-identity MISSING when the courier record is absent'
    else
        fail 'check-doctor.sh did not report engine-identity MISSING for a git-less install'
        sed -n '1,40p' "$TEMP_ROOT/doctor-missing.log" >&2
    fi
fi

# #901: the courier writes .promptkit/engine.json at install time, which makes
# the same git-less install healthy. The record here is a fixture with version
# 0.0.0 so the archive smoke keeps asserting a clean doctor run.
printf '{\n  "version": "0.0.0",\n  "channel": "courier",\n  "release_tag": "v0.0.0",\n  "tarball_sha256": "%064d",\n  "installed_at": "2026-01-01T00:00:00.000Z"\n}\n' 0 > "$PROJECT/.promptkit/engine.json"
if bash "$PROJECT/.promptkit/scripts/check-doctor.sh" "$PROJECT" >"$TEMP_ROOT/doctor.log" 2>&1; then
    pass 'check-doctor.sh reported a healthy install once the identity record exists'
else
    fail 'check-doctor.sh reported an unhealthy install'
    sed -n '1,40p' "$TEMP_ROOT/doctor.log" >&2
fi

if bash "$PROJECT/.promptkit/scripts/validate-references.sh" "$PROJECT/.promptkit" --strict >"$TEMP_ROOT/references.log" 2>&1; then
    pass 'validate-references.sh --strict passed inside the extracted tree'
else
    fail 'validate-references.sh --strict failed inside the extracted tree'
    sed -n '1,40p' "$TEMP_ROOT/references.log" >&2
fi

printf 'SUMMARY|passed=%d|failed=%d\n' "$PASS" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi