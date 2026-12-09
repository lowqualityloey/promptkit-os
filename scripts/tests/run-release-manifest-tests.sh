#!/usr/bin/env bash
# Regression tests for the consumer release-status manifest contract (#884).
# Exercises clean manifests, every lifecycle state, stale status owners, and
# malformed-input handling in the Bash validator.
#
# Run from repository root: bash scripts/tests/run-release-manifest-tests.sh

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VALIDATOR="$REPO_ROOT/scripts/validate-release-manifest.sh"
FIXTURES="$REPO_ROOT/scripts/tests/fixtures/release-manifest"

PASS=0
FAIL=0
SKIP=0

pass() {
  echo "  ✅ PASS: $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  ❌ FAIL: $1"
  if [ -n "${2:-}" ]; then
    echo "     Output: $2"
  fi
  FAIL=$((FAIL + 1))
}

check() {
  local label="$1" expected="$2" actual="$3" out="$4"
  if [ "$actual" -eq "$expected" ]; then
    pass "$label"
  else
    fail "$label (expected exit $expected, got $actual)" "$out"
  fi
}

check_contains() {
  local label="$1" needle="$2" out="$3"
  if grep -Fq -- "$needle" <<< "$out"; then
    pass "$label"
  else
    fail "$label (missing: $needle)" "$out"
  fi
}

check_not_contains() {
  local label="$1" needle="$2" out="$3"
  if grep -Fq -- "$needle" <<< "$out"; then
    fail "$label (unexpected: $needle)" "$out"
  else
    pass "$label"
  fi
}

sed_i() {
  if sed --version >/dev/null 2>&1; then
    sed -i "$@"
  else
    sed -i '' "$@"
  fi
}

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/pk-release-manifest.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

copy_tree() {
  local fixture="$1"
  local name="$2"
  local dest="$TMP_ROOT/$name"
  mkdir -p "$dest"
  cp -R "$fixture/." "$dest/"
  printf '%s\n' "$dest"
}

tree_checksum() {
  find "$1" -type f -exec cksum {} + | sort
}

echo "=== Release Status Manifest Tests (Bash) ==="

# 1. Clean published manifest validates.
tree="$(copy_tree "$FIXTURES/valid" valid)"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "published manifest validates" 0 "$rc" "$out"
check_contains "published summary reports three owners" "VALID|MANIFEST=docs/releases/1.2.3.json|STATUS=published|OWNERS=3" "$out"

# 2. --print-block emits the managed projection.
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "--print-block succeeds" 0 "$rc" "$out"
check_contains "print-block emits version" "version: 1.2.3" "$out"
check_contains "print-block emits asset hash" "asset_sha256: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$out"
check_not_contains "print-block emits no diagnostics" "OWNER_FIELD|" "$out"

# 3. Every lifecycle state validates.
for state in candidate approved tagged; do
  tree="$(copy_tree "$FIXTURES/$state" "$state")"
  out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
  check "$state manifest validates" 0 "$rc" "$out"
  check_contains "$state summary reports state" "STATUS=$state" "$out"
done

# 4. A stale owner version fails.
tree="$(copy_tree "$FIXTURES/valid" stale-version)"
sed_i 's/^version: 1.2.3$/version: 1.2.2/' "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "stale owner version fails" 1 "$rc" "$out"
check_contains "stale version names the owner field" "OWNER_FIELD|docs/STATE.md|version|" "$out"

# 5. A stale owner asset hash fails.
tree="$(copy_tree "$FIXTURES/valid" stale-hash)"
sed_i 's/^asset_sha256: a\{64\}$/asset_sha256: bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/' "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "stale owner asset hash fails" 1 "$rc" "$out"
check_contains "stale hash names the owner field" "OWNER_FIELD|README.md|asset_sha256|" "$out"

# 6. A missing status block fails.
tree="$(copy_tree "$FIXTURES/valid" missing-block)"
sed_i '/RELEASE-STATUS:START/,/RELEASE-STATUS:END/d' "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "missing status block fails" 1 "$rc" "$out"
check_contains "missing block names the owner" "OWNER_FILE|docs/STATE.md|" "$out"

# 7. A duplicate status block fails.
tree="$(copy_tree "$FIXTURES/valid" duplicate-block)"
cat "$tree/docs/releases/v1.2.3.md" >> "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "duplicate status block fails" 1 "$rc" "$out"
check_contains "duplicate block is named" "duplicate RELEASE-STATUS blocks" "$out"

# 8. A duplicate status field fails.
tree="$(copy_tree "$FIXTURES/valid" duplicate-field)"
sed_i '/RELEASE-STATUS:END/i\version: 1.2.3' "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "duplicate status field fails" 1 "$rc" "$out"
check_contains "duplicate field is named" "OWNER_FIELD|README.md|version|duplicate status field" "$out"

# 9. An unknown status field fails.
tree="$(copy_tree "$FIXTURES/valid" unknown-field)"
sed_i '/RELEASE-STATUS:END/i\unknown_field: value' "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "unknown status field fails" 1 "$rc" "$out"
check_contains "unknown field is named" "OWNER_FIELD|README.md|unknown_field|" "$out"

# 10. A missing status field fails.
tree="$(copy_tree "$FIXTURES/valid" missing-field)"
sed_i '/^tag: v1.2.3$/d' "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "missing status field fails" 1 "$rc" "$out"
check_contains "missing field is named" "OWNER_FIELD|README.md|tag|missing status field" "$out"

# 11. A missing owner file fails.
tree="$(copy_tree "$FIXTURES/valid" missing-owner)"
rm "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "missing owner file fails" 1 "$rc" "$out"
check_contains "missing owner is named" "OWNER_FILE|docs/STATE.md|" "$out"

# 12. A symlinked owner file fails closed.
tree="$(copy_tree "$FIXTURES/valid" symlink-owner)"
rm "$tree/docs/STATE.md"
ln -s /dev/null "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "symlinked owner fails" 1 "$rc" "$out"
check_contains "symlinked owner is named" "OWNER_FILE|docs/STATE.md|" "$out"

# 13. A missing manifest key fails.
tree="$(copy_tree "$FIXTURES/valid" missing-key)"
sed_i '/"asset_sha256"/d' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "missing manifest key fails" 1 "$rc" "$out"
check_contains "missing key is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|asset_sha256|" "$out"

# 14. An unknown manifest key fails.
tree="$(copy_tree "$FIXTURES/valid" unknown-key)"
sed_i '/"status_owners"/i\  "unexpected_key": "value",' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "unknown manifest key fails" 1 "$rc" "$out"
check_contains "unknown key is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|unexpected_key|" "$out"

# 15. A duplicate manifest key fails closed.
tree="$(copy_tree "$FIXTURES/valid" duplicate-key)"
sed_i '/"status_owners"/i\  "status": "published",' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "duplicate manifest key exits 2" 2 "$rc" "$out"
check_contains "duplicate key is named" "duplicate manifest key" "$out"

# 16. Malformed JSON fails closed.
tree="$(copy_tree "$FIXTURES/valid" malformed)"
printf '{}\n' >> "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "malformed JSON exits 2" 2 "$rc" "$out"
check_contains "malformed JSON emits parse diagnostic" "MANIFEST_PARSE|" "$out"

# 16b. Leading-zero integers fail closed like RFC 8259.
tree="$(copy_tree "$FIXTURES/valid" leading-zero-number)"
sed_i 's/"asset_size_bytes": 123456/"asset_size_bytes": 0123456/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "leading-zero integer exits 2" 2 "$rc" "$out"
check_contains "leading-zero integer emits parse diagnostic" "MANIFEST_PARSE|" "$out"

# 17. A wrong field type fails.
tree="$(copy_tree "$FIXTURES/valid" wrong-type)"
sed_i 's/"asset_size_bytes": 123456/"asset_size_bytes": "123456"/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "wrong field type fails" 1 "$rc" "$out"
check_contains "wrong type is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|asset_size_bytes|" "$out"

# 18. A tag that does not match the version fails.
tree="$(copy_tree "$FIXTURES/valid" bad-tag)"
sed_i 's/"tag": "v1.2.3"/"tag": "1.2.3"/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "tag mismatch fails" 1 "$rc" "$out"
check_contains "tag mismatch is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|tag|" "$out"

# 19. An invalid commit SHA fails.
tree="$(copy_tree "$FIXTURES/valid" bad-commit)"
sed_i 's/0123456789abcdef0123456789abcdef01234567/xyz/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "invalid commit SHA fails" 1 "$rc" "$out"
check_contains "invalid commit is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|commit_sha|" "$out"

# 20. An impossible date fails.
tree="$(copy_tree "$FIXTURES/valid" bad-date)"
sed_i 's/2026-01-02T03:04:05Z/2026-02-30T03:04:05Z/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "impossible date fails" 1 "$rc" "$out"
check_contains "impossible date is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|created_at|" "$out"

# 21. Non-monotonic lifecycle timestamps fail.
tree="$(copy_tree "$FIXTURES/valid" non-monotonic)"
sed_i 's/2026-01-02T04:00:00Z/2026-01-01T00:00:00Z/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "non-monotonic timestamps fail" 1 "$rc" "$out"
check_contains "non-monotonic approval is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|approved_at|" "$out"

# 22. A published manifest cannot omit its asset.
tree="$(copy_tree "$FIXTURES/valid" published-no-asset)"
sed_i 's#"asset_path": "dist/consumer-app-1.2.3.tar.gz"#"asset_path": ""#' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "published manifest without asset fails" 1 "$rc" "$out"
check_contains "missing published asset is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|asset_path|required at published" "$out"

# 23. A candidate cannot carry an approval timestamp.
tree="$(copy_tree "$FIXTURES/candidate" candidate-approved)"
sed_i 's/"approved_at": ""/"approved_at": "2026-01-02T04:00:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "candidate with approval fails" 1 "$rc" "$out"
check_contains "candidate approval is named" "MANIFEST_FIELD|docs/releases/2.0.0.json|approved_at|must be empty at candidate" "$out"

# 24. Discovery fails closed with no manifest or multiple manifests.
tree="$(copy_tree "$FIXTURES/valid" no-manifest)"
rm "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "no manifest exits 2" 2 "$rc" "$out"

tree="$(copy_tree "$FIXTURES/valid" multiple-manifests)"
cp "$tree/docs/releases/1.2.3.json" "$tree/docs/releases/9.9.9.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "multiple manifests exit 2" 2 "$rc" "$out"

# 25. An explicit manifest path works; absolute and symlinked paths fail closed.
tree="$(copy_tree "$FIXTURES/valid" explicit-manifest)"
out="$(bash "$VALIDATOR" --root "$tree" --manifest docs/releases/1.2.3.json 2>&1)"; rc=$?
check "explicit relative manifest validates" 0 "$rc" "$out"

out="$(bash "$VALIDATOR" --root "$tree" --manifest "$tree/docs/releases/1.2.3.json" 2>&1)"; rc=$?
check "absolute manifest path exits 2" 2 "$rc" "$out"

out="$(bash "$VALIDATOR" --root "$tree" --manifest docs/releases/9.9.9.json 2>&1)"; rc=$?
check "missing explicit manifest exits 2" 2 "$rc" "$out"

# 25b. A manifest parent that resolves outside the root fails closed.
tree="$(copy_tree "$FIXTURES/valid" manifest-parent-outside)"
outside="$TMP_ROOT/outside-releases-$$"
mv "$tree/docs/releases" "$outside"
ln -s "$outside" "$tree/docs/releases"
out="$(bash "$VALIDATOR" --root "$tree" --manifest docs/releases/1.2.3.json 2>&1)"; rc=$?
check "manifest parent outside root exits 2" 2 "$rc" "$out"
check_contains "outside manifest parent is named" "manifest parent resolves outside the project root" "$out"

# 26. Owner path traversal fails.
tree="$(copy_tree "$FIXTURES/valid" traversal)"
sed_i 's/"docs\/STATE.md"/"..\/outside.md"/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "owner path traversal fails" 1 "$rc" "$out"
check_contains "traversal is named" "status_owners|invalid Markdown path" "$out"

# 27. An empty owner list fails.
tree="$(copy_tree "$FIXTURES/valid" empty-owners)"
sed_i 's/"status_owners": \[[^]]*\]/"status_owners": []/' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "empty status_owners fails" 1 "$rc" "$out"
check_contains "empty owner list reports zero owners" "OWNERS=0" "$out"

# 28. Help and unknown arguments behave predictably.
out="$(bash "$VALIDATOR" --help 2>&1)"; rc=$?
check "--help exits 0" 0 "$rc" "$out"
check_contains "--help shows usage" "Usage:" "$out"

out="$(bash "$VALIDATOR" --bogus 2>&1)"; rc=$?
check "unknown argument exits 2" 2 "$rc" "$out"

# 29. Validation is read-only.
tree="$(copy_tree "$FIXTURES/valid" read-only)"
before="$(tree_checksum "$tree")"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "read-only validation succeeds" 0 "$rc" "$out"
after="$(tree_checksum "$tree")"
if [ "$before" = "$after" ]; then
  pass "validation leaves the fixture byte-identical"
else
  fail "validation modified the fixture"
fi

# 30. Mismatched manifest filename stem fails exit 1.
tree="$(copy_tree "$FIXTURES/filename-mismatch" filename-mismatch)"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "filename stem mismatch fails" 1 "$rc" "$out"
check_contains "filename stem mismatch diagnostic" "MANIFEST_FIELD|docs/releases/v1.2.3.json|version|manifest filename stem 'v1.2.3' must equal version '1.2.3'|" "$out"

out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "filename stem mismatch fails in --print-block" 1 "$rc" "$out"

# 31. Unregistered RELEASE-STATUS:START block fails exit 1 with OWNER_UNREGISTERED.
tree="$(copy_tree "$FIXTURES/unregistered-owner" unregistered-owner)"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "unregistered status owner fails" 1 "$rc" "$out"
check_contains "unregistered owner emits OWNER_UNREGISTERED" "OWNER_UNREGISTERED|docs/STALE.md|-|file contains RELEASE-STATUS:START block but is not listed in status_owners|" "$out"

out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "--print-block ignores owner files even with unregistered block" 0 "$rc" "$out"

# 32. Skipped dirs, symlinks, and inline prose mentions do not trigger OWNER_UNREGISTERED.
tree="$(copy_tree "$FIXTURES/valid" scan-skips)"
for skip_dir in .git node_modules .promptkit vendor dist build; do
  mkdir -p "$tree/$skip_dir"
  printf '<!-- RELEASE-STATUS:START -->\nversion: 0.0.1\n<!-- RELEASE-STATUS:END -->\n' > "$tree/$skip_dir/IGNORED.md"
done
printf 'Mentioning \x60<!-- RELEASE-STATUS:START -->\x60 inline in prose.\n' > "$tree/docs/GUIDE.md"
outside_md="$TMP_ROOT/outside-note-$$.md"
printf '<!-- RELEASE-STATUS:START -->\nversion: 0.0.1\n<!-- RELEASE-STATUS:END -->\n' > "$outside_md"
ln -s "$outside_md" "$tree/docs/LINKED.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "skipped dirs, symlinks, and inline mentions validate cleanly" 0 "$rc" "$out"
check_not_contains "no OWNER_UNREGISTERED on skipped/symlink/inline" "OWNER_UNREGISTERED|" "$out"

# 33. A stale visible Shipped:/Current release: line behind a fresh block fails (#897).
tree="$(copy_tree "$FIXTURES/valid" visible-readme-stale)"
printf '\nCurrent release: 1.2.2\nShipped: 1.2.2\n' >> "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "stale visible README line fails" 1 "$rc" "$out"
check_contains "stale visible line names README and old value" "OWNER_FIELD|README.md|visible-status|" "$out"
check_contains "stale visible line names the old version" "names 1.2.2, manifest version is 1.2.3" "$out"

# 34. A stale STATE Status line outside the block fails (#897).
tree="$(copy_tree "$FIXTURES/valid" visible-state-stale)"
state_body="$(cat "$tree/docs/STATE.md")"
printf 'Status: PUBLISHED 1.2.2\n\n%s\n' "$state_body" > "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "stale visible STATE Status line fails" 1 "$rc" "$out"
check_contains "stale STATE line names file and value" "OWNER_FIELD|docs/STATE.md|visible-status|" "$out"

# 35. A stale release-note visible status fails (#897).
tree="$(copy_tree "$FIXTURES/valid" visible-note-stale)"
printf '\nStatus: SHIPPED 1.2.2\n' >> "$tree/docs/releases/v1.2.3.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "stale visible release-note line fails" 1 "$rc" "$out"
check_contains "stale note line names file" "OWNER_FIELD|docs/releases/v1.2.3.md|visible-status|" "$out"

# 36. An existing mandatory surface omitted from status_owners fails (#897).
tree="$(copy_tree "$FIXTURES/valid" mandatory-omitted)"
sed_i 's/"README.md", //' "$tree/docs/releases/1.2.3.json"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "omitted mandatory README fails" 1 "$rc" "$out"
check_contains "omitted README emits OWNER_MISSING" "OWNER_MISSING|README.md|-|mandatory current-status surface exists but is not listed in status_owners|" "$out"

# 37a. A status-projecting CHECKLIST/docs-index/PROMPTKIT surface must be registered (#897).
tree="$(copy_tree "$FIXTURES/valid" conditional-missing)"
printf '# Checklist\n\nStatus: 1.2.2\n' > "$tree/CHECKLIST.md"
printf '# Docs index\n\nCurrent release: 1.2.2\n' > "$tree/docs/index.md"
printf 'profile: balanced\n\nShipped: 1.2.2\n' > "$tree/PROMPTKIT.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "unregistered status-projecting surfaces fail" 1 "$rc" "$out"
check_contains "CHECKLIST omission is named" "OWNER_MISSING|CHECKLIST.md|-|status-projecting surface exists" "$out"
check_contains "docs index omission is named" "OWNER_MISSING|docs/index.md|-|status-projecting surface exists" "$out"
check_contains "PROMPTKIT omission is named" "OWNER_MISSING|PROMPTKIT.md|-|status-projecting surface exists" "$out"

# 37b. Conditional surfaces without status content do not force registration (#897).
tree="$(copy_tree "$FIXTURES/valid" conditional-quiet)"
printf '# Checklist\n\nNo release status here.\n' > "$tree/CHECKLIST.md"
printf 'profile: balanced\n' > "$tree/PROMPTKIT.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "quiet conditional surfaces validate cleanly" 0 "$rc" "$out"

# 38. Historical mentions stay green: old release note + STATE-ARCHIVE are unscanned (#897).
tree="$(copy_tree "$FIXTURES/valid" historical-negative)"
printf '# Release 1.2.2\n\nCurrent release: 1.2.2\nShipped: 1.2.2\nStatus: PUBLISHED 1.2.2\n' > "$tree/docs/releases/1.2.2.md"
printf '# Archive\n\nStatus: PUBLISHED 1.2.2\nShipped: 1.2.2\n' > "$tree/docs/STATE-ARCHIVE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "historical mentions validate cleanly" 0 "$rc" "$out"
check_not_contains "no visible-status diagnostic on historical files" "visible-status" "$out"

# 39. Visible lines agreeing with the manifest pass; validation stays read-only (#897).
tree="$(copy_tree "$FIXTURES/valid" visible-clean)"
printf '\nCurrent release: 1.2.3\nShipped: 1.2.3\n' >> "$tree/README.md"
state_clean="$(cat "$tree/docs/STATE.md")"
printf 'Status: PUBLISHED 1.2.3\n\n%s\n' "$state_clean" > "$tree/docs/STATE.md"
before="$(tree_checksum "$tree")"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "matching visible lines validate" 0 "$rc" "$out"
after="$(tree_checksum "$tree")"
if [ "$before" = "$after" ]; then
  pass "visible-line validation leaves the fixture byte-identical"
else
  fail "visible-line validation modified the fixture"
fi

# 40. An unpublished-status claim fails even when the version agrees (#897).
# Regression: a Status line naming the manifest version but claiming it is
# not yet published must fail a published manifest; version agreement and
# unpublished wording are independent signals.
tree="$(copy_tree "$FIXTURES/valid" unpublished-wording)"
printf '\nStatus: 1.2.3 - not yet published\n' >> "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "unpublished wording with agreeing version fails" 1 "$rc" "$out"
check_contains "unpublished claim is named" "OWNER_FIELD|README.md|visible-status|" "$out"
check_contains "unpublished claim states the reason" "claims unpublished, manifest status is published" "$out"

tree="$(copy_tree "$FIXTURES/valid" unpublished-word)"
printf '\nStatus: SHIPPED 1.2.3 but unpublished\n' >> "$tree/docs/STATE.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "bare unpublished wording fails" 1 "$rc" "$out"
check_contains "bare unpublished claim is named" "OWNER_FIELD|docs/STATE.md|visible-status|" "$out"

# 41. Bold/italic visible labels are checked exactly like plain labels (#897).
tree="$(copy_tree "$FIXTURES/valid" bold-label-stale)"
printf '\n**Shipped**: 1.2.2\n' >> "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "bold stale visible line fails" 1 "$rc" "$out"
check_contains "bold stale line names the old version" "names 1.2.2, manifest version is 1.2.3" "$out"

tree="$(copy_tree "$FIXTURES/valid" bold-label-clean)"
printf '\n**Status**: PUBLISHED 1.2.3\n' >> "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "bold agreeing visible line validates" 0 "$rc" "$out"

# Bold labels also count as status-projecting for conditional surfaces.
tree="$(copy_tree "$FIXTURES/valid" bold-conditional)"
printf '# Checklist\n\n**Status**: 1.2.2\n' > "$tree/CHECKLIST.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "unregistered bold status-projecting surface fails" 1 "$rc" "$out"
check_contains "bold CHECKLIST omission is named" "OWNER_MISSING|CHECKLIST.md|-|status-projecting surface exists" "$out"

# 42. Pre-publication lifecycle: last-published visible lines stay green (#897).
# While the manifest is candidate/approved/tagged, visible lines are not
# version-checked: owners still project the last published release, so an
# older version is not stale merely because a newer candidate exists, and
# not-published wording is expected. The published-manifest stale-version
# regression (test 4) still fails as before.
for candidate_state in candidate approved tagged; do
  tree="$(copy_tree "$FIXTURES/$candidate_state" "lifecycle-$candidate_state")"
  printf '\nCurrent release: 1.2.3\nShipped: 1.2.3\nStatus: PUBLISHED 1.2.3\n' >> "$tree/README.md"
  out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
  check "$candidate_state manifest keeps last-published visible lines green" 0 "$rc" "$out"
  check_not_contains "no visible-status diagnostic under $candidate_state" "visible-status" "$out"
done

# 44-64. Issue #898: schema v2 waivers, approval provenance, and split
# publication surfaces. Negative cases run with --print-block so the manifest
# rules are exercised without owner noise; the valid case audits owners too.

# 44. A valid v2 waiver manifest validates and reports its waived gates.
tree="$(copy_tree "$FIXTURES/v2-waiver" v2-waiver)"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "schema_version 2 waiver manifest validates" 0 "$rc" "$out"
check_contains "waiver count is reported" "WAIVERS=1" "$out"
check_contains "waived gate is named" "WAIVED_GATES=W1" "$out"
check_contains "defer target is reported" "DEFERRED_TO=2.0.1" "$out"

# 45. v1 keeps its fixed key set: v2 evidence keys are unknown fields.
tree="$(copy_tree "$FIXTURES/v2-waiver" v2-as-v1)"
sed_i 's/"schema_version": "2"/"schema_version": "1"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "schema_version 1 rejects v2 evidence keys" 1 "$rc" "$out"
check_contains "v1 names waivers as unknown" "|waivers|unknown field|" "$out"
check_contains "v1 names source_published_at as unknown" "|source_published_at|unknown field|" "$out"
check_contains "v1 names approval_recorded_at as unknown" "|approval_recorded_at|unknown field|" "$out"

# 46. Waiver missing defer_to fails naming the gate and field.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-no-defer)"
sed_i '/"defer_to"/d' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "waiver without defer_to fails" 1 "$rc" "$out"
check_contains "missing defer_to names gate and field" "waivers[W1].defer_to|missing required field defer_to" "$out"

# 47. Waiver missing approved_by fails.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-no-approved-by)"
sed_i '/"approved_by"/d' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "waiver without approved_by fails" 1 "$rc" "$out"
check_contains "missing approved_by names gate and field" "waivers[W1].approved_by|missing required field approved_by" "$out"

# 48. status passed is rejected: a waiver is never converted to a pass.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-status-passed)"
sed_i 's/"status": "waived"/"status": "passed"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "waiver with status passed fails" 1 "$rc" "$out"
check_contains "status passed names gate and field" "waivers[W1].status|must be" "$out"
check_contains "status passed explains it is not a pass" "a waiver is not a passed gate" "$out"

# 49. defer_to equal to version is not a later release.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-defer-equal)"
sed_i 's/"defer_to": "2.0.1"/"defer_to": "2.0.0"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "defer_to equal to version fails" 1 "$rc" "$out"
check_contains "defer direction names gate and field" "waivers[W1].defer_to|must be greater than version 2.0.0" "$out"

# 50. defer_to older than version is rejected.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-defer-older)"
sed_i 's/"defer_to": "2.0.1"/"defer_to": "1.9.9"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "defer_to older than version fails" 1 "$rc" "$out"
check_contains "older defer names gate and field" "waivers[W1].defer_to|must be greater than version 2.0.0" "$out"

# 51. Duplicate waiver gate fails.
out="$(bash "$VALIDATOR" --root "$FIXTURES/v2-waiver-duplicate" --print-block 2>&1)"; rc=$?
check "duplicate waiver gate fails" 1 "$rc" "$out"
check_contains "duplicate gate is named" "waivers[W1].gate|duplicate waiver gate: W1" "$out"

# 52. Source-only publication surface validates.
tree="$(copy_tree "$FIXTURES/v2-waiver" surface-source-only)"
sed_i 's#"mirror_url": "[^"]*"#"mirror_url": ""#' "$tree/docs/releases/2.0.0.json"
sed_i '/"mirror_published_at"/d' "$tree/docs/releases/2.0.0.json"
sed_i 's/"published_at": "2026-02-01T03:05:00Z"/"published_at": "2026-02-01T03:00:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "source-only publication surface validates" 0 "$rc" "$out"

# 53. Mirror-only surface timestamp fails when the source URL is recorded.
tree="$(copy_tree "$FIXTURES/v2-waiver" surface-mirror-only)"
sed_i '/"source_published_at"/d' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "mirror-only surface timestamp fails" 1 "$rc" "$out"
check_contains "mirror-only names source_published_at" "source_published_at|required at published when source_url is recorded" "$out"

# 54. Equal source and mirror times are allowed (mirror at or after source).
tree="$(copy_tree "$FIXTURES/v2-waiver" surface-equal)"
sed_i 's/"mirror_published_at": "2026-02-01T03:05:00Z"/"mirror_published_at": "2026-02-01T03:00:00Z"/' "$tree/docs/releases/2.0.0.json"
sed_i 's/"published_at": "2026-02-01T03:05:00Z"/"published_at": "2026-02-01T03:00:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "equal publication surface times validate" 0 "$rc" "$out"

# 55. A mirror before its source is out of order.
tree="$(copy_tree "$FIXTURES/v2-waiver" surface-out-of-order)"
sed_i 's/"mirror_published_at": "2026-02-01T03:05:00Z"/"mirror_published_at": "2026-02-01T02:59:59Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "mirror before source fails" 1 "$rc" "$out"
check_contains "out-of-order mirror names the field" "mirror_published_at|must not precede source_published_at" "$out"

# 56. A source before the tag is rejected.
tree="$(copy_tree "$FIXTURES/v2-waiver" surface-before-tag)"
sed_i 's/"source_published_at": "2026-02-01T03:00:00Z"/"source_published_at": "2026-02-01T01:59:59Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "source before tag fails" 1 "$rc" "$out"
check_contains "source before tag names the field" "source_published_at|must not precede tagged_at" "$out"

# 57. Publication before approval is rejected.
tree="$(copy_tree "$FIXTURES/v2-waiver" surface-before-approval)"
sed_i 's/"approved_at": "2026-02-01T01:00:00Z"/"approved_at": "2026-02-01T02:00:00Z"/' "$tree/docs/releases/2.0.0.json"
sed_i '0,/"approval_recorded_at": "2026-02-01T01:00:00Z"/s//"approval_recorded_at": "2026-02-01T02:00:00Z"/' "$tree/docs/releases/2.0.0.json"
sed_i 's/"source_published_at": "2026-02-01T03:00:00Z"/"source_published_at": "2026-02-01T01:30:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "publication before approval fails" 1 "$rc" "$out"
check_contains "pre-approval publication names the field" "source_published_at|must not precede approved_at" "$out"

# 58. Missing approval time at published fails.
tree="$(copy_tree "$FIXTURES/v2-waiver" missing-approval)"
sed_i 's/"approved_at": "2026-02-01T01:00:00Z"/"approved_at": ""/' "$tree/docs/releases/2.0.0.json"
sed_i 's/"approval_recorded_at": "2026-02-01T01:00:00Z"/"approval_recorded_at": ""/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "missing approval time fails" 1 "$rc" "$out"
check_contains "missing approval names approved_at" "approved_at|required at published" "$out"

# 59. Same-instant approval and tag need explicit approval_recorded_at.
tree="$(copy_tree "$FIXTURES/v2-waiver" same-instant-no-record)"
sed_i 's/"approved_at": "2026-02-01T01:00:00Z"/"approved_at": "2026-02-01T02:00:00Z"/' "$tree/docs/releases/2.0.0.json"
sed_i '/"approval_recorded_at"/d' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "same-instant approval without provenance fails" 1 "$rc" "$out"
check_contains "same-instant names approval_recorded_at" "approval_recorded_at|required when approved_at equals tagged_at" "$out"

# 60. Same-instant approval and tag with matching provenance validates.
tree="$(copy_tree "$FIXTURES/v2-waiver" same-instant-recorded)"
sed_i 's/"approved_at": "2026-02-01T01:00:00Z"/"approved_at": "2026-02-01T02:00:00Z"/' "$tree/docs/releases/2.0.0.json"
sed_i 's/"approval_recorded_at": "2026-02-01T01:00:00Z"/"approval_recorded_at": "2026-02-01T02:00:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "same-instant approval with provenance validates" 0 "$rc" "$out"

# 61. approval_ref must point at evidence, not a bare owner label.
tree="$(copy_tree "$FIXTURES/v2-waiver" bare-approval-ref)"
sed_i 's#"approval_ref": "[^"]*"#"approval_ref": "owner"#' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "bare approval_ref fails" 1 "$rc" "$out"
check_contains "bare approval_ref names the field" "approval_ref|must reference human authorization evidence" "$out"

# 62. Unknown waiver fields are a parse error naming the field.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-unknown-field)"
sed_i 's/      "gate": "W1",/      "gate": "W1",\n      "extra": "x",/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "unknown waiver field fails" 2 "$rc" "$out"
check_contains "unknown waiver field names the field" "unknown waiver field: extra" "$out"

# 63. Missing waiver evidence_ref fails.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-no-evidence)"
sed_i 's/"evidence_ref": "[^"]*"/"evidence_ref": ""/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "waiver without evidence_ref fails" 1 "$rc" "$out"
check_contains "missing evidence_ref names gate and field" "waivers[W1].evidence_ref|missing required field evidence_ref" "$out"

# 64. published_at must equal the latest declared surface.
tree="$(copy_tree "$FIXTURES/v2-waiver" published-at-mismatch)"
sed_i 's/"published_at": "2026-02-01T03:05:00Z"/"published_at": "2026-02-01T03:00:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "published_at before the latest surface fails" 1 "$rc" "$out"
check_contains "published_at names the completion rule" "published_at|must equal the latest declared publication surface" "$out"

# 65. The waiver list is bounded at 50 gates in both twins.
for waiver_total in 50 51; do
  tree="$(copy_tree "$FIXTURES/v2-waiver" "waiver-cap-$waiver_total")"
  python3 - "$tree/docs/releases/2.0.0.json" "$waiver_total" <<'EOF'
import json, sys
path, total = sys.argv[1], int(sys.argv[2])
with open(path, encoding="utf-8") as f:
    d = json.load(f)
d["waivers"] = [{
    "gate": "W%d" % i,
    "status": "waived",
    "reason": "deferred verification",
    "approved_by": "owner",
    "approved_at": "2026-02-01T01:00:00Z",
    "defer_to": "2.0.1",
    "evidence_ref": "docs/plan.md",
} for i in range(1, total + 1)]
with open(path, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
EOF
  out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
  if [ "$waiver_total" -eq 50 ]; then
    check "50 waivers validate" 0 "$rc" "$out"
  else
    check "51 waivers fail" 2 "$rc" "$out"
    check_contains "waiver cap is named" "waivers may list at most 50 gates" "$out"
  fi
done

# 66. Waiver literals are case-sensitive in both twins: "Waived" is not
# "waived", and HTTPS:// is not the required lowercase https:// scheme.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-case)"
sed_i 's/"status": "waived"/"status": "Waived"/; s#"evidence_ref": "[^"]*"#"evidence_ref": "HTTPS://example.com/evidence"#' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "case-variant waiver status fails" 1 "$rc" "$out"
check_contains "case-variant status names the field" 'waivers[W1].status|must be "waived"' "$out"
check_contains "uppercase evidence scheme fails" 'waivers[W1].evidence_ref|must reference waiver evidence' "$out"

# 67. Top-level JSON keys and waiver field names are case-sensitive.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-top-key-case)"
sed_i 's/"waivers": \[/"Waivers": [/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "uppercase top-level Waivers fails" 1 "$rc" "$out"
check_contains "uppercase top-level key is unknown" '|Waivers|unknown field|' "$out"

tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-field-name-case)"
sed_i 's/"gate": "W1"/"Gate": "W1"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "uppercase waiver field name fails" 2 "$rc" "$out"
check_contains "uppercase waiver field is unknown" 'unknown waiver field: Gate' "$out"

# 68. Gate identity is case-sensitive: W1 and w1 are two distinct gates.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-gate-case)"
python3 - "$tree/docs/releases/2.0.0.json" <<'EOF'
import copy, json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    d = json.load(f)
second = copy.deepcopy(d["waivers"][0])
second["gate"] = "w1"
d["waivers"].append(second)
with open(path, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
EOF
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "case-distinct waiver gates validate" 0 "$rc" "$out"
check_contains "case-distinct gates are both reported" "WAIVED_GATES=W1,w1" "$out"

# 69. A non-array `waivers` value is a schema error in both twins: exit 1
# with the field diagnostic, not a JSON parse error (exit 2).
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-not-array)"
python3 - "$tree/docs/releases/2.0.0.json" <<'EOF'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    d = json.load(f)
d["waivers"] = {}
with open(path, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
EOF
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "non-array waivers is a schema error" 1 "$rc" "$out"
check_contains "non-array waivers names the field" '|waivers|must be a JSON array of waiver objects|' "$out"

# 70. An empty waiver entry reaches the per-field diagnostics in both twins.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-empty-entry)"
python3 - "$tree/docs/releases/2.0.0.json" <<'EOF'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    d = json.load(f)
d["waivers"] = [{}]
with open(path, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
EOF
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "empty waiver entry is a schema error" 1 "$rc" "$out"
check_contains "empty waiver entry names the gate field" 'waivers[#1].gate|waiver 1 is missing required field gate' "$out"
check_contains "empty waiver entry names the status field" 'waivers[#1].status|missing required field status' "$out"

# 71. A malformed number under `waivers` stays a JSON parse error (exit 2) in
# both twins; the schema layer never sees a partially consumed number.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-malformed-number)"
python3 - "$tree/docs/releases/2.0.0.json" <<'EOF'
import re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
updated = re.sub(r'"waivers"\s*:\s*\[.*?\n\s*\]', '"waivers": 1.2.3', text, count=1, flags=re.S)
assert updated != text, "waiver block not found"
open(path, "w", encoding="utf-8").write(updated)
EOF
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "malformed waivers number is a parse error" 2 "$rc" "$out"
check_contains "malformed waivers number reports a parse failure" 'MANIFEST_PARSE' "$out"

# 72. Waivers are rejected at candidate in both twins.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-candidate)"
python3 - "$tree/docs/releases/2.0.0.json" <<'EOF'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    d = json.load(f)
d["status"] = "candidate"
for key in ("approved_at", "tagged_at", "published_at", "approval_recorded_at", "source_published_at", "mirror_published_at"):
    d[key] = ""
with open(path, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
EOF
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "waivers at candidate fail" 1 "$rc" "$out"
check_contains "candidate waiver names the field" '|waivers|must be empty at candidate|' "$out"

# 73. A waiver approved at the release approval instant validates.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-at-approval)"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "waiver at approval instant validates" 0 "$rc" "$out"
check_contains "waiver at approval instant is counted" "WAIVERS=1" "$out"

# 74. A waiver approved after release approval is rejected as retrospective.
tree="$(copy_tree "$FIXTURES/v2-waiver" waiver-after-approval)"
sed_i 's/^      "approved_at": "2026-02-01T01:00:00Z"/      "approved_at": "2026-02-01T02:00:00Z"/' "$tree/docs/releases/2.0.0.json"
out="$(bash "$VALIDATOR" --root "$tree" --print-block 2>&1)"; rc=$?
check "waiver after approval fails" 1 "$rc" "$out"
check_contains "retrospective waiver names gate and field" 'waivers[W1].approved_at|must not be later than manifest approved_at' "$out"

# 43. Non-canonical label case is ignored identically in both twins (#897).
# Only canonical `Current release:` / `Shipped:` / `Status:` labels project
# status; lowercase or uppercase variants are prose, not labels.
tree="$(copy_tree "$FIXTURES/valid" label-case)"
printf '\nstatus: 1.2.2\nSTATUS: SHIPPED 1.2.2\n' >> "$tree/README.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "non-canonical label case validates" 0 "$rc" "$out"
check_not_contains "no visible-status diagnostic for label case" "visible-status" "$out"

tree="$(copy_tree "$FIXTURES/valid" label-case-conditional)"
printf '# Checklist\n\nstatus: 1.2.2\n' > "$tree/CHECKLIST.md"
out="$(bash "$VALIDATOR" --root "$tree" 2>&1)"; rc=$?
check "lowercase-only CHECKLIST is not status-projecting" 0 "$rc" "$out"
check_not_contains "no OWNER_MISSING for lowercase CHECKLIST" "OWNER_MISSING|CHECKLIST.md" "$out"

echo ""
echo "Passed: $PASS | Failed: $FAIL | Skipped: $SKIP"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
