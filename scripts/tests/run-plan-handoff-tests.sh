#!/usr/bin/env bash
# Regression tests for the digest-backed plan handoff validator (#900).
# Run from repository root: bash scripts/tests/run-plan-handoff-tests.sh
set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VALIDATOR="$REPO_ROOT/scripts/validate-plan-handoff.sh"

PASS=0; FAIL=0; SKIP=0
pass() { echo "  ✅ PASS: $1"; PASS=$((PASS+1)); }
fail() { echo "  ❌ FAIL: $1"; [ -n "${2:-}" ] && echo "     Output: $2"; FAIL=$((FAIL+1)); }
skip() { echo "  ⏭️ SKIP: $1"; SKIP=$((SKIP+1)); }
check() { local l="$1" e="$2" a="$3" o="$4"; if [ "$a" -eq "$e" ]; then pass "$l"; else fail "$l (expected exit $e, got $a)" "$o"; fi; }
check_contains() { local l="$1" n="$2" o="$3"; if grep -Fq -- "$n" <<< "$o"; then pass "$l"; else fail "$l (missing: $n)" "$o"; fi; }
check_not_contains() { local l="$1" n="$2" o="$3"; if grep -Fq -- "$n" <<< "$o"; then fail "$l (unexpected: $n)" "$o"; else pass "$l"; fi; }

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/pk-plan-handoff.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

sha_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}';
  elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}';
  else python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"; fi
}
bytes_of() { wc -c < "$1" | tr -d ' '; }

# T1 intact plan -> VALID exit 0
D1="$TMP_ROOT/t1"; mkdir -p "$D1/docs/specs"
printf '# Plan\n\nApproved content here.\n' > "$D1/docs/specs/2026-12-08-spec-foo.md"
B1="$(bytes_of "$D1/docs/specs/2026-12-08-spec-foo.md")"; S1="$(sha_of "$D1/docs/specs/2026-12-08-spec-foo.md")"
OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/2026-12-08-spec-foo.md --sha256 "$S1" --bytes "$B1" --approver owner --approval-event "chat 2026-12-08" 2>&1)"; CODE=$?
check "T1 intact plan exits 0" 0 "$CODE" "$OUT"
check_contains "T1 reports VALID" "PLAN-HANDOFF|VALID" "$OUT"

# T2 one-byte-truncated file -> BLOCKED byte-mismatch
D2="$TMP_ROOT/t2"; mkdir -p "$D2/docs/specs"
printf '# Plan\n\nApproved content here.\n' > "$D2/docs/specs/plan.md"
B2="$(bytes_of "$D2/docs/specs/plan.md")"; S2="$(sha_of "$D2/docs/specs/plan.md")"
head -c $((B2 - 1)) "$D2/docs/specs/plan.md" > "$D2/docs/specs/plan.tmp" && mv "$D2/docs/specs/plan.tmp" "$D2/docs/specs/plan.md"
OUT="$(bash "$VALIDATOR" --root "$D2" --plan docs/specs/plan.md --sha256 "$S2" --bytes "$B2" --approver owner --approval-event e 2>&1)"; CODE=$?
check "T2 truncated file exits 1" 1 "$CODE" "$OUT"
check_contains "T2 names byte-mismatch" "byte-mismatch" "$OUT"

# T3 inline copy shorter than approved -> BLOCKED truncated-inline
OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/2026-12-08-spec-foo.md --sha256 "$S1" --bytes "$B1" --approver owner --approval-event e --inline-bytes 3 2>&1)"; CODE=$?
check "T3 truncated inline exits 1" 1 "$CODE" "$OUT"
check_contains "T3 names truncated-inline" "truncated-inline" "$OUT"

# T4 changed heading, same length -> BLOCKED digest-mismatch
D4="$TMP_ROOT/t4"; mkdir -p "$D4/docs"
printf 'AAAA' > "$D4/docs/plan.md"
B4="$(bytes_of "$D4/docs/plan.md")"; S4="$(sha_of "$D4/docs/plan.md")"
printf 'AAAB' > "$D4/docs/plan.md"
OUT="$(bash "$VALIDATOR" --root "$D4" --plan docs/plan.md --sha256 "$S4" --bytes "$B4" --approver owner --approval-event e 2>&1)"; CODE=$?
check "T4 changed heading exits 1" 1 "$CODE" "$OUT"
check_contains "T4 names digest-mismatch or byte-mismatch" "mismatch" "$OUT"

# T5 missing file -> BLOCKED missing-file
OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/nope.md --sha256 "$S1" --bytes "$B1" --approver owner --approval-event e 2>&1)"; CODE=$?
check "T5 missing file exits 1" 1 "$CODE" "$OUT"
check_contains "T5 names missing-file" "missing-file" "$OUT"

# T6 valid re-approval after edit -> new digest VALID
D6="$TMP_ROOT/t6"; mkdir -p "$D6/docs"
printf 'version one\n' > "$D6/docs/plan.md"
printf 'version two!\n' > "$D6/docs/plan.md"
B6="$(bytes_of "$D6/docs/plan.md")"; S6="$(sha_of "$D6/docs/plan.md")"
OUT="$(bash "$VALIDATOR" --root "$D6" --plan docs/plan.md --sha256 "$S6" --bytes "$B6" --approver owner --approval-event "re-approval 2026-12-08" 2>&1)"; CODE=$?
check "T6 re-approval exits 0" 0 "$CODE" "$OUT"
check_contains "T6 reports VALID" "PLAN-HANDOFF|VALID" "$OUT"

# T7 traversal rejected
OUT="$(bash "$VALIDATOR" --root "$D1" --plan ../outside.md --sha256 "$S1" --bytes "$B1" --approver o --approval-event e 2>&1)"; CODE=$?
check "T7 traversal exits 1" 1 "$CODE" "$OUT"
check_contains "T7 names unsafe-path" "unsafe-path" "$OUT"

# T8 absolute path rejected
OUT="$(bash "$VALIDATOR" --root "$D1" --plan /etc/passwd --sha256 "$S1" --bytes "$B1" --approver o --approval-event e 2>&1)"; CODE=$?
check "T8 absolute exits 1" 1 "$CODE" "$OUT"
check_contains "T8 names unsafe-path" "unsafe-path" "$OUT"

# T9 symlink escape rejected (skip where symlinks unavailable)
OUTSIDE="$TMP_ROOT/secret.md"; printf 'secret\n' > "$OUTSIDE"
if ln -s "$OUTSIDE" "$D1/docs/specs/link.md" 2>/dev/null && test -L "$D1/docs/specs/link.md"; then
  LB="$(bytes_of "$OUTSIDE")"; LS="$(sha_of "$OUTSIDE")"
  OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/link.md --sha256 "$LS" --bytes "$LB" --approver o --approval-event e 2>&1)"; CODE=$?
  check "T9 symlink escape exits 1" 1 "$CODE" "$OUT"
  check_contains "T9 names symlink-escape" "symlink-escape" "$OUT"
else
  skip "T9 symlink escape (symlinks unavailable)"
fi

# T10 legacy plan without digest -> LEGACY-UNVERIFIED exit 0, never VALID
OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/2026-12-08-spec-foo.md --legacy 2>&1)"; CODE=$?
check "T10 legacy exits 0" 0 "$CODE" "$OUT"
check_contains "T10 reports LEGACY-UNVERIFIED" "LEGACY-UNVERIFIED" "$OUT"
check_not_contains "T10 never VALID" "PLAN-HANDOFF|VALID" "$OUT"

# T11 missing approver -> BLOCKED incomplete-identity
OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/2026-12-08-spec-foo.md --sha256 "$S1" --bytes "$B1" 2>&1)"; CODE=$?
check "T11 missing identity exits 1" 1 "$CODE" "$OUT"
check_contains "T11 names incomplete-identity" "incomplete-identity" "$OUT"

# T12 --legacy must still reject a symlink escape (never LEGACY-UNVERIFIED)
if test -L "$D1/docs/specs/link.md"; then
  OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/link.md --legacy 2>&1)"; CODE=$?
  check "T12 legacy symlink escape exits 1" 1 "$CODE" "$OUT"
  check_contains "T12 names symlink-escape" "symlink-escape" "$OUT"
  check_not_contains "T12 never LEGACY-UNVERIFIED" "LEGACY-UNVERIFIED" "$OUT"
else
  skip "T12 legacy symlink escape (symlinks unavailable)"
fi

# T13 whitespace-only approver -> BLOCKED incomplete-identity
OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/2026-12-08-spec-foo.md --sha256 "$S1" --bytes "$B1" --approver '   ' --approval-event e 2>&1)"; CODE=$?
check "T13 whitespace approver exits 1" 1 "$CODE" "$OUT"
check_contains "T13 names incomplete-identity" "incomplete-identity" "$OUT"

# T14 chained symlink escape (link -> link -> outside) rejected
CHAIN_OUTSIDE="$TMP_ROOT/chain-secret.md"; printf 'chain-secret\n' > "$CHAIN_OUTSIDE"
if ln -s "$CHAIN_OUTSIDE" "$D1/docs/specs/chain-a.md" 2>/dev/null && ln -s "chain-a.md" "$D1/docs/specs/chain-b.md" 2>/dev/null && test -L "$D1/docs/specs/chain-b.md"; then
  CB="$(bytes_of "$CHAIN_OUTSIDE")"; CS="$(sha_of "$CHAIN_OUTSIDE")"
  OUT="$(bash "$VALIDATOR" --root "$D1" --plan docs/specs/chain-b.md --sha256 "$CS" --bytes "$CB" --approver o --approval-event e 2>&1)"; CODE=$?
  check "T14 chained symlink escape exits 1" 1 "$CODE" "$OUT"
  check_contains "T14 names symlink-escape" "symlink-escape" "$OUT"
else
  skip "T14 chained symlink escape (symlinks unavailable)"
fi

echo ""
echo "Passed: $PASS | Failed: $FAIL | Skipped: $SKIP"
[ "$FAIL" -eq 0 ]
