#!/usr/bin/env bash
# Behavioral Eval Self-Test Cleanup Lifetime Regression Tests (Bash)
# Run from repository root: bash scripts/tests/run-behavioral-eval-cleanup-tests.sh
#
# All fixtures are disposable sandboxes under an owned temporary root. Protected
# root checks call only the non-destructive self_test_cleanup_check predicate.
# Every self-test subprocess has tmp, TMP, TEMP and TMPDIR controlled by a
# fixture or explicitly cleared so an old defective EXIT trap cannot reach an
# inherited external path. Relative-target negative cases run from a dedicated
# disposable working directory.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/run-behavioral-eval.sh"

TEST_BASE_DEFAULT="${TMPDIR:-/tmp}"
TEST_BASE="$(cd -P -- "$TEST_BASE_DEFAULT" 2>/dev/null && pwd -P)" || {
    echo "HARNESS_FAILURE|cannot resolve test temporary base" >&2
    exit 1
}
TEST_SANDBOX="$(mktemp -d "$TEST_BASE/promptkit-b2c-cleanup-tests.XXXXXX")" || {
    echo "HARNESS_FAILURE|cannot create test sandbox" >&2
    exit 1
}

TESTS_PASSED=0
TESTS_FAILED=0

cleanup_test_sandbox() {
    local original_status=$?
    trap - EXIT
    case "$TEST_SANDBOX" in
        "$TEST_BASE"/promptkit-b2c-cleanup-tests.*)
            if [ -d "$TEST_SANDBOX" ] && [ ! -L "$TEST_SANDBOX" ]; then
                rm -rf -- "$TEST_SANDBOX"
            fi
            ;;
        *)
            echo "ERROR: refusing to remove unexpected test sandbox '${TEST_SANDBOX:-}'" >&2
            ;;
    esac
    exit "$original_status"
}
trap cleanup_test_sandbox EXIT

pass_check() {
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  ✅ PASS: $1"
}

fail_check() {
    TESTS_FAILED=$((TESTS_FAILED + 1))
    echo "  ❌ FAIL: $1${2:+ ($2)}" >&2
}

check_eq() {
    local actual="$1" expected="$2" desc="$3"
    if [ "$actual" = "$expected" ]; then
        pass_check "$desc"
    else
        fail_check "$desc" "expected [$expected], got [$actual]"
    fi
}

check_file() {
    if [ -f "$1" ]; then
        pass_check "$2"
    else
        fail_check "$2" "missing file $1"
    fi
}

check_absent() {
    if [ ! -e "$1" ] && [ ! -L "$1" ]; then
        pass_check "$2"
    else
        fail_check "$2" "unexpected path remains: $1"
    fi
}

check_contains() {
    if grep -Fq -- "$1" "$2"; then
        pass_check "$3"
    else
        fail_check "$3" "pattern [$1] not found in $2"
    fi
}

check_matches() {
    if grep -Eq -- "$1" "$2"; then
        pass_check "$3"
    else
        fail_check "$3" "pattern [$1] not found in $2"
    fi
}

check_empty_dir() {
    local dir="$1" desc="$2" count
    count="$(find "$dir" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')"
    check_eq "$count" "0" "$desc"
}

run_capture() {
    local out="$1"
    shift
    "$@" > "$out" 2>&1
    return $?
}

make_sentinel() {
    local path="$1" text="${2:-keep}"
    mkdir -p "$(dirname "$path")"
    printf '%s\n' "$text" > "$path"
}

make_owned_fixture() {
    local parent="$1" name="$2" token="$3"
    mkdir -p "$parent/$name"
    printf 'keep\n' > "$parent/$name/sentinel.txt"
    printf '%s\n' "$token" > "$parent/$name/.promptkit-self-test-owner"
}

[ -f "$SCRIPT" ] || {
    echo "HARNESS_FAILURE|missing $SCRIPT" >&2
    exit 1
}

# Source the script to exercise cleanup ownership predicates directly. The
# script's source guard must return before CLI parsing so ACTION never runs.
# shellcheck source=../run-behavioral-eval.sh
source "$SCRIPT"

echo "🧪 Behavioral eval cleanup-lifetime regressions"
echo "Sandbox: $TEST_SANDBOX"

# 1. Successful self-test cleanup and unrelated sibling preservation.
case1="$TEST_SANDBOX/case1"
base1="$case1/temp base"
mkdir -p "$base1"
make_sentinel "$case1/sibling/sentinel.txt"
out1="$case1/output.log"
run_capture "$out1" env -u tmp -u TMP -u TEMP TMPDIR="$base1" bash "$SCRIPT" --self-test
rc1=$?
check_eq "$rc1" "0" "successful self-test exits 0"
check_contains "Failed: 0" "$out1" "successful self-test reports zero failures"
check_matches '^Passed: [1-9][0-9]* \| Failed: 0$' "$out1" "successful self-test emits summary line"
check_empty_dir "$base1" "successful self-test removes its created directory"
check_file "$case1/sibling/sentinel.txt" "successful self-test preserves unrelated sibling directory"

# 2. Inherited lowercase tmp decoy cannot redirect cleanup.
case2="$TEST_SANDBOX/case2"
base2="$case2/base"
decoy2="$case2/decoy"
mkdir -p "$base2"
make_sentinel "$decoy2/sentinel.txt"
make_sentinel "$case2/sibling/sentinel.txt"
out2="$case2/output.log"
run_capture "$out2" env -u TMP -u TEMP tmp="$decoy2" TMPDIR="$base2" bash "$SCRIPT" --self-test
rc2=$?
check_eq "$rc2" "0" "self-test with inherited lowercase tmp exits 0"
check_file "$decoy2/sentinel.txt" "inherited lowercase tmp decoy sentinel survives"
check_empty_dir "$base2" "inherited lowercase tmp cannot redirect cleanup away from created directory"
check_file "$case2/sibling/sentinel.txt" "inherited lowercase tmp preserves sibling directory"

# 3. Unset and empty inherited lowercase tmp still clean the created directory.
case3="$TEST_SANDBOX/case3"
base3a="$case3/unset-base"
base3b="$case3/empty-base"
mkdir -p "$base3a" "$base3b"
out3a="$case3/unset-output.log"
out3b="$case3/empty-output.log"
run_capture "$out3a" env -u tmp -u TMP -u TEMP TMPDIR="$base3a" bash "$SCRIPT" --self-test
rc3a=$?
check_eq "$rc3a" "0" "self-test with unset inherited tmp exits 0"
check_empty_dir "$base3a" "unset inherited tmp still cleans created directory"
run_capture "$out3b" env -u TMP -u TEMP tmp= TMPDIR="$base3b" bash "$SCRIPT" --self-test
rc3b=$?
check_eq "$rc3b" "0" "self-test with empty inherited tmp exits 0"
check_empty_dir "$base3b" "empty inherited tmp still cleans created directory"

# 4. Child-scoped temporary overrides and paths containing spaces.
case4="$TEST_SANDBOX/case4"
base4="$case4/temp base with spaces"
decoy_tmp="$case4/decoy lower tmp"
decoy_TMP="$case4/decoy upper TMP"
decoy_TEMP="$case4/decoy upper TEMP"
mkdir -p "$base4"
make_sentinel "$base4/sibling sentinel.txt"
make_sentinel "$decoy_tmp/sentinel.txt"
make_sentinel "$decoy_TMP/sentinel.txt"
make_sentinel "$decoy_TEMP/sentinel.txt"
out4="$case4/output.log"
run_capture "$out4" env tmp="$decoy_tmp" TMP="$decoy_TMP" TEMP="$decoy_TEMP" TMPDIR="$base4" bash "$SCRIPT" --self-test
rc4=$?
check_eq "$rc4" "0" "self-test with spaced TMPDIR and child-scoped overrides exits 0"
check_file "$decoy_tmp/sentinel.txt" "child-scoped lowercase tmp decoy survives"
check_file "$decoy_TMP/sentinel.txt" "child-scoped TMP decoy survives"
check_file "$decoy_TEMP/sentinel.txt" "child-scoped TEMP decoy survives"
check_file "$base4/sibling sentinel.txt" "spaced TMPDIR preserves sibling sentinel"
remaining4="$(find "$base4" -mindepth 1 -maxdepth 1 ! -name 'sibling sentinel.txt' | wc -l | tr -d ' ')"
check_eq "$remaining4" "0" "path with spaces cleans only its owned temporary directory"

# 5. Failure-path cleanup preserves exit status and protects decoys/siblings.
case5="$TEST_SANDBOX/case5"
fail_repo="$case5/failing repo"
fail_base="$case5/base"
fail_decoy="$case5/inherited tmp decoy"
mkdir -p "$fail_repo/scripts/tests" "$fail_base" "$case5/sibling"
cp "$SCRIPT" "$fail_repo/scripts/run-behavioral-eval.sh"
cp -R "$REPO_ROOT/scripts/tests/eval-scenarios" "$fail_repo/scripts/tests/eval-scenarios"
cat > "$fail_repo/scripts/tests/eval-scenarios/zz-b2c-failure-fixture.md" <<'FIXTURE'
# Scenario zz-b2c-failure-fixture
## Prompt
Intentional failure fixture copied only into the disposable test sandbox.
## Directive
balanced
## Checks
- contains: B2C_NEVER_PRESENT_TEXT
## Threshold
all
## Transcript-PASS
This disposable PASS transcript intentionally lacks the required text.
## Transcript-FAIL
This disposable FAIL transcript also lacks the required text.
FIXTURE
make_sentinel "$fail_decoy/sentinel.txt"
make_sentinel "$case5/sibling/sentinel.txt"
out5="$case5/output.log"
run_capture "$out5" env -u TMP -u TEMP tmp="$fail_decoy" TMPDIR="$fail_base" bash "$fail_repo/scripts/run-behavioral-eval.sh" --self-test
rc5=$?
check_eq "$rc5" "1" "failing self-test preserves nonzero exit status 1"
check_contains "Failed: 1" "$out5" "failure-path self-test reports the failing fixture"
check_empty_dir "$fail_base" "failure-path self-test cleans its created directory"
check_file "$fail_decoy/sentinel.txt" "failure-path self-test preserves inherited lowercase tmp decoy"
check_file "$case5/sibling/sentinel.txt" "failure-path self-test preserves sibling directory"

# 6. Self-test creation failure reports error, preserves status, and protects decoy.
case6="$TEST_SANDBOX/case6"
missing_base="$case6/does-not-exist"
decoy6="$case6/inherited tmp decoy"
make_sentinel "$decoy6/sentinel.txt"
make_sentinel "$case6/sibling/sentinel.txt"
out6="$case6/output.log"
run_capture "$out6" env -u TMP -u TEMP tmp="$decoy6" TMPDIR="$missing_base" bash "$SCRIPT" --self-test
rc6=$?
check_eq "$rc6" "1" "unresolvable temporary base fails safely with status 1"
check_contains "cannot resolve self-test temporary base" "$out6" "unresolvable temporary base reports an error"
check_file "$decoy6/sentinel.txt" "creation failure preserves inherited lowercase tmp decoy"
check_file "$case6/sibling/sentinel.txt" "creation failure preserves sibling directory"

# 7. CLI error handling remains unchanged and creates no cleanup target.
case7="$TEST_SANDBOX/case7"
base7="$case7/base"
mkdir -p "$base7"
out7="$case7/output.log"
run_capture "$out7" env -u tmp -u TMP -u TEMP TMPDIR="$base7" bash "$SCRIPT" --input-mode invalid --self-test
rc7=$?
check_eq "$rc7" "2" "invalid --input-mode still exits 2"
check_contains "Invalid --input-mode" "$out7" "invalid --input-mode still reports usage error"
check_empty_dir "$base7" "CLI validation error creates no self-test directory"

# 8. Direct ownership validation: successful cleanup of an owned fixture and
# sibling preservation, using paths containing spaces.
case8="$TEST_SANDBOX/case8"
valid_parent="$case8/parent with spaces"
valid_token="valid-token-8"
valid_name="promptkit-behavioral-eval.Valid01"
make_owned_fixture "$valid_parent" "$valid_name" "$valid_token"
make_sentinel "$valid_parent/sibling/sentinel.txt"
valid_identity="$(self_test_dir_identity "$valid_parent/$valid_name")"
rc8id=$?
check_eq "$rc8id" "0" "directory identity is captured for the owned fixture"
if printf '%s' "$valid_identity" | grep -Eq '^[0-9]+:[0-9]+$'; then
    pass_check "captured directory identity is a device:inode pair"
else
    fail_check "captured directory identity is a device:inode pair" "got [$valid_identity]"
fi
out8="$case8/output.log"
run_capture "$out8" cleanup_self_test_dir "$valid_parent/$valid_name" "$valid_parent" "$valid_token" "$valid_identity"
rc8=$?
check_eq "$rc8" "0" "validated cleanup accepts the exact owned directory and identity"
check_absent "$valid_parent/$valid_name" "validated cleanup removes the owned directory"
check_file "$valid_parent/sibling/sentinel.txt" "validated cleanup preserves sibling directory"
check_file "$valid_parent/sibling/sentinel.txt" "validated cleanup test sentinel remains readable"

# 9. Refusal predicates for empty, relative, uncertain, and protected targets.
case9="$TEST_SANDBOX/case9"
parent9="$case9/parent"
token9="token-9"
make_sentinel "$case9/sibling/sentinel.txt"
out9="$case9/output.log"
run_capture "$out9" cleanup_self_test_dir "" "$parent9" "$token9"
rc9=$?
check_eq "$rc9" "1" "empty cleanup target is refused"
check_contains "refusing to remove self-test directory" "$out9" "empty cleanup refusal is reported"
check_contains "empty cleanup target" "$out9" "empty cleanup refusal names the reason"
relative_cwd9="$case9/relative-cwd"
mkdir -p "$relative_cwd9/promptkit-behavioral-eval.Relative1"
make_sentinel "$relative_cwd9/promptkit-behavioral-eval.Relative1/sentinel.txt"
(
    cd "$relative_cwd9" || exit 99
    cleanup_self_test_dir "promptkit-behavioral-eval.Relative1" "$parent9" "$token9"
) > "$out9" 2>&1
rc9=$?
check_eq "$rc9" "1" "relative cleanup target is refused in a disposable fixture working directory"
check_contains "relative cleanup target" "$out9" "relative cleanup refusal names the reason"
check_file "$relative_cwd9/promptkit-behavioral-eval.Relative1/sentinel.txt" "relative cleanup refusal leaves sandbox decoy intact"

for protected in "/" "/tmp" "/var/tmp" "/home" "/etc" "${HOME:-/root}"; do
    # Non-destructive predicate only: never pass a protected path to cleanup.
    run_capture "$out9" self_test_cleanup_check "$protected" "$parent9" "$token9" "0:0"
    rc9=$?
    check_eq "$rc9" "1" "protected shared-root predicate rejects $protected"
    check_contains "protected shared root" "$out9" "protected shared-root predicate reports $protected"
done
check_file "$case9/sibling/sentinel.txt" "protected-root predicate checks touch no disposable sibling"

# 10. Uncertain path component with a disposable target; sentinel must remain.
case10="$TEST_SANDBOX/case10"
parent10="$case10/parent"
token10="token-10"
name10="promptkit-behavioral-eval.Uncertain1"
make_owned_fixture "$parent10" "$name10" "$token10"
out10="$case10/output.log"
run_capture "$out10" cleanup_self_test_dir "$parent10/./$name10" "$parent10" "$token10"
rc10=$?
check_eq "$rc10" "1" "cleanup target with uncertain path component is refused"
check_contains "uncertain cleanup target" "$out10" "uncertain path refusal names the reason"
check_file "$parent10/$name10/sentinel.txt" "uncertain path refusal leaves disposable target intact"

# 11. Unexpected directory name.
case11="$TEST_SANDBOX/case11"
parent11="$case11/parent"
token11="token-11"
make_owned_fixture "$parent11" "not-a-self-test-dir" "$token11"
out11="$case11/output.log"
run_capture "$out11" cleanup_self_test_dir "$parent11/not-a-self-test-dir" "$parent11" "$token11"
rc11=$?
check_eq "$rc11" "1" "unexpected cleanup directory name is refused"
check_contains "unexpected directory name" "$out11" "unexpected directory name refusal is reported"
check_file "$parent11/not-a-self-test-dir/sentinel.txt" "unexpected directory refusal leaves target intact"

# 12. Redirected cleanup target by parent mismatch.
case12="$TEST_SANDBOX/case12"
parent12a="$case12/parent-a"
parent12b="$case12/parent-b"
token12="token-12"
name12="promptkit-behavioral-eval.Redirect01"
make_owned_fixture "$parent12a" "$name12" "$token12"
make_sentinel "$parent12b/sibling/sentinel.txt"
out12="$case12/output.log"
run_capture "$out12" cleanup_self_test_dir "$parent12a/$name12" "$parent12b" "$token12"
rc12=$?
check_eq "$rc12" "1" "redirected cleanup target with parent mismatch is refused"
check_contains "redirected cleanup target (parent mismatch)" "$out12" "redirected parent refusal names the reason"
check_file "$parent12a/$name12/sentinel.txt" "redirected target remains intact"
check_file "$parent12b/sibling/sentinel.txt" "redirected target refusal preserves unrelated sibling"

# 13. Redirected cleanup target by canonical-path mismatch through a symlinked parent.
case13="$TEST_SANDBOX/case13"
real_parent13="$case13/real parent"
link_parent13="$case13/linked parent"
token13="token-13"
name13="promptkit-behavioral-eval.Canonical1"
make_owned_fixture "$real_parent13" "$name13" "$token13"
ln -s "$real_parent13" "$link_parent13"
out13="$case13/output.log"
run_capture "$out13" cleanup_self_test_dir "$link_parent13/$name13" "$link_parent13" "$token13"
rc13=$?
check_eq "$rc13" "1" "redirected cleanup target via symlinked parent is refused"
check_contains "redirected cleanup target (canonical mismatch)" "$out13" "canonical mismatch refusal names the reason"
check_file "$real_parent13/$name13/sentinel.txt" "canonical mismatch leaves disposable target intact"

# 14. Missing and mismatched ownership markers.
case14="$TEST_SANDBOX/case14"
parent14="$case14/parent"
token14="token-14"
mkdir -p "$parent14/promptkit-behavioral-eval.NoMarker1"
printf 'keep\n' > "$parent14/promptkit-behavioral-eval.NoMarker1/sentinel.txt"
make_owned_fixture "$parent14" "promptkit-behavioral-eval.BadToken1" "$token14"
printf 'wrong-token\n' > "$parent14/promptkit-behavioral-eval.BadToken1/.promptkit-self-test-owner"
out14="$case14/output.log"
run_capture "$out14" cleanup_self_test_dir "$parent14/promptkit-behavioral-eval.NoMarker1" "$parent14" "$token14"
rc14=$?
check_eq "$rc14" "1" "cleanup target without ownership marker is refused"
check_contains "missing ownership marker" "$out14" "missing ownership marker refusal is reported"
check_file "$parent14/promptkit-behavioral-eval.NoMarker1/sentinel.txt" "missing-marker target remains intact"
run_capture "$out14" cleanup_self_test_dir "$parent14/promptkit-behavioral-eval.BadToken1" "$parent14" "$token14"
rc14=$?
check_eq "$rc14" "1" "cleanup target with mismatched marker is refused"
check_contains "ownership marker mismatch" "$out14" "mismatched ownership marker refusal is reported"
check_file "$parent14/promptkit-behavioral-eval.BadToken1/sentinel.txt" "mismatched-marker target remains intact"
run_capture "$out14" cleanup_self_test_dir "$parent14/promptkit-behavioral-eval.BadToken1" "$parent14" ""
rc14=$?
check_eq "$rc14" "1" "cleanup target with empty ownership token is refused"
check_contains "missing ownership token" "$out14" "empty ownership token refusal is reported"
check_file "$parent14/promptkit-behavioral-eval.BadToken1/sentinel.txt" "empty-token target remains intact"

# 15. Symlink and non-directory cleanup targets.
case15="$TEST_SANDBOX/case15"
parent15="$case15/parent"
token15="token-15"
symlink_target15="$parent15/decoy symlink target"
symlink_name15="promptkit-behavioral-eval.SymLink1"
make_owned_fixture "$parent15" "decoy symlink target" "$token15"
ln -s "$symlink_target15" "$parent15/$symlink_name15"
out15="$case15/output.log"
run_capture "$out15" cleanup_self_test_dir "$parent15/$symlink_name15" "$parent15" "$token15"
rc15=$?
check_eq "$rc15" "1" "symlink cleanup target is refused"
check_contains "cleanup target is a symbolic link" "$out15" "symlink refusal names the reason"
if [ -L "$parent15/$symlink_name15" ]; then pass_check "symlink target itself remains intact"; else fail_check "symlink target itself remains intact" "symlink removed"; fi
check_file "$symlink_target15/sentinel.txt" "symlink refusal preserves its disposable decoy target"
file_target15="$parent15/promptkit-behavioral-eval.NotADir1"
printf 'keep\n' > "$file_target15"
run_capture "$out15" cleanup_self_test_dir "$file_target15" "$parent15" "$token15"
rc15=$?
check_eq "$rc15" "1" "non-directory cleanup target is refused"
check_contains "cleanup target is not a directory" "$out15" "non-directory refusal names the reason"
check_file "$file_target15" "non-directory target remains intact"

# 16. Directory replacement at the same path, even with a copied ownership
# marker, is refused because the captured filesystem identity changed.
case16="$TEST_SANDBOX/case16"
parent16="$case16/parent"
token16="token-16"
name16="promptkit-behavioral-eval.Replaced1"
target16="$parent16/$name16"
make_owned_fixture "$parent16" "$name16" "$token16"
make_sentinel "$target16/original-sentinel.txt"
original_identity16="$(self_test_dir_identity "$target16")"
rc16id=$?
check_eq "$rc16id" "0" "original directory identity is captured before replacement"
mv -- "$target16" "$parent16/original-moved-aside"
mkdir -p "$target16"
printf '%s\n' "$token16" > "$target16/.promptkit-self-test-owner"
make_sentinel "$target16/sentinel.txt"
make_sentinel "$target16/nested/sentinel.txt"
make_sentinel "$parent16/sibling/sentinel.txt"
out16="$case16/output.log"
run_capture "$out16" cleanup_self_test_dir "$target16" "$parent16" "$token16" "$original_identity16"
rc16=$?
check_eq "$rc16" "1" "replaced directory with copied ownership marker is refused"
check_contains "directory identity mismatch" "$out16" "replacement refusal names directory identity mismatch"
check_file "$target16/sentinel.txt" "replacement target remains intact"
check_file "$target16/nested/sentinel.txt" "replacement nested sentinel remains intact"
check_file "$parent16/sibling/sentinel.txt" "replacement refusal preserves sibling directory"
check_file "$parent16/original-moved-aside/original-sentinel.txt" "replacement refusal preserves the original moved directory"

# 17. Missing, malformed and unreliable directory identity are refused.
case17="$TEST_SANDBOX/case17"
parent17="$case17/parent"
token17="token-17"
name17="promptkit-behavioral-eval.Identity1"
target17="$parent17/$name17"
make_owned_fixture "$parent17" "$name17" "$token17"
identity17="$(self_test_dir_identity "$target17")"
rc17id=$?
check_eq "$rc17id" "0" "identity is captured for the missing-identity fixture"
out17="$case17/output.log"
run_capture "$out17" cleanup_self_test_dir "$target17" "$parent17" "$token17"
rc17a=$?
check_eq "$rc17a" "1" "cleanup without captured directory identity is refused"
check_contains "missing directory identity" "$out17" "missing identity refusal names the reason"
check_file "$target17/sentinel.txt" "missing identity target remains intact"
run_capture "$out17" cleanup_self_test_dir "$target17" "$parent17" "$token17" "not-an-identity"
rc17b=$?
check_eq "$rc17b" "1" "cleanup with malformed directory identity is refused"
check_contains "uncertain directory identity" "$out17" "malformed identity refusal reports uncertainty"
check_file "$target17/sentinel.txt" "malformed identity target remains intact"
fake_stat_bin="$case17/fakebin"
mkdir -p "$fake_stat_bin"
printf '#!/bin/sh\nexit 1\n' > "$fake_stat_bin/stat"
chmod +x "$fake_stat_bin/stat"
(
    PATH="$fake_stat_bin:$PATH"
    cleanup_self_test_dir "$target17" "$parent17" "$token17" "$identity17"
) > "$out17" 2>&1
rc17c=$?
check_eq "$rc17c" "1" "cleanup with unreliable identity capture is refused"
check_contains "cannot establish directory identity" "$out17" "unreliable identity capture reports uncertainty"
check_file "$target17/sentinel.txt" "unreliable identity target remains intact"

# 18. Nested temporary-directory creation failures separate helper-level and
# caller-level fault testing. Helper-level tests call only self_test_mktemp_dir
# with failed or empty mktemp output and never use its captured output as a
# path. Caller-level tests inject a failure at the helper boundary that returns
# nonzero with an isolated sandbox decoy path, so removing a caller guard can
# only write inside the disposable sandbox. Both run_checks_control and the
# input-mode evidence creation path are covered through the full self-test.
case18="$TEST_SANDBOX/case18"
fakebin18_fail="$case18/fakebin-fail"
fakebin18_empty="$case18/fakebin-empty"
fake_targets18="$case18/fake-targets"
mkdir -p "$fakebin18_fail" "$fakebin18_empty" "$fake_targets18"
real_mktemp18="$(command -v mktemp)"
cat > "$fakebin18_fail/mktemp" <<EOF
#!/usr/bin/env bash
if [ "\$#" -eq 1 ] && [ "\$1" = "-d" ]; then
    decoy="\$("$real_mktemp18" -d "\${B2C_FAKE_MKTEMP_SANDBOX:?}/control.XXXXXX")" || exit 1
    printf '%s\n' "\$decoy"
    echo "simulated mktemp -d failure" >&2
    exit 1
fi
exec "$real_mktemp18" "\$@"
EOF
cat > "$fakebin18_empty/mktemp" <<EOF
#!/usr/bin/env bash
if [ "\$#" -eq 1 ] && [ "\$1" = "-d" ]; then
    exit 0
fi
exec "$real_mktemp18" "\$@"
EOF
chmod +x "$fakebin18_fail/mktemp" "$fakebin18_empty/mktemp"
helper_fail_out18="$(PATH="$fakebin18_fail:$PATH" B2C_FAKE_MKTEMP_SANDBOX="$fake_targets18" self_test_mktemp_dir 2>&1)"
helper_fail_rc18=$?
check_eq "$helper_fail_rc18" "1" "control temp-dir helper rejects failed mktemp even when it prints a path"
check_eq "$helper_fail_out18" "" "control temp-dir helper emits no path after failed mktemp"
helper_empty_out18="$(PATH="$fakebin18_empty:$PATH" self_test_mktemp_dir 2>&1)"
helper_empty_rc18=$?
check_eq "$helper_empty_rc18" "1" "control temp-dir helper rejects empty mktemp output"
check_eq "$helper_empty_out18" "" "control temp-dir helper emits no path for empty mktemp output"
wrapper18="$case18/run-self-test-helper-fault.sh"
cat > "$wrapper18" <<'WRAPPER'
#!/usr/bin/env bash
set -uo pipefail
script_path="$1"
decoy_base="$2"
real_mktemp="$3"
decoy_log="$4"
# shellcheck source=/dev/null
source "$script_path"
self_test_mktemp_dir() {
    local decoy=''
    decoy="$("$real_mktemp" -d "$decoy_base/control.XXXXXX")" || return 1
    printf '%s\n' "$decoy"
    printf '%s\n' "$decoy" >> "$decoy_log"
    return 1
}
run_self_test
WRAPPER
chmod +x "$wrapper18"
base18="$case18/base-fail"
mkdir -p "$base18"
make_sentinel "$case18/sibling-fail/sentinel.txt"
decoy_log18="$case18/decoy-paths.log"
: > "$decoy_log18"
out18="$case18/output-fail.log"
run_capture "$out18" env -u tmp -u TMP -u TEMP TMPDIR="$base18" bash "$wrapper18" "$SCRIPT" "$fake_targets18" "$real_mktemp18" "$decoy_log18"
rc18=$?
check_eq "$rc18" "1" "caller-level helper fault preserves self-test failure status 1"
check_matches '^Passed: [0-9]+ \| Failed: [1-9][0-9]*$' "$out18" "caller-level helper fault reports self-test failures"
check_contains "cannot create temporary directory for control" "$out18" "run_checks_control reports helper-boundary failure"
check_contains "cannot create temporary directory for input-mode evidence" "$out18" "input-mode evidence creation reports helper-boundary failure"
check_empty_dir "$base18" "caller-level helper fault still cleans owned self-test directory"
check_file "$case18/sibling-fail/sentinel.txt" "caller-level helper fault preserves sibling sentinel"
decoy_count18="$(wc -l < "$decoy_log18" | tr -d ' ')"
if [ "$decoy_count18" -gt 0 ]; then
    pass_check "caller-level helper fault created isolated decoy directories"
else
    fail_check "caller-level helper fault created isolated decoy directories" "decoy log is empty"
fi
decoy_contained18=1
decoy_untouched18=1
while IFS= read -r decoy18; do
    [ -n "$decoy18" ] || continue
    case "$decoy18" in
        "$fake_targets18"/control.*) ;;
        *) decoy_contained18=0 ;;
    esac
    if [ ! -d "$decoy18" ] || [ -L "$decoy18" ] || [ -n "$(find "$decoy18" -mindepth 1 -print -quit 2>/dev/null)" ]; then
        decoy_untouched18=0
    fi
done < "$decoy_log18"
check_eq "$decoy_contained18" "1" "caller-level helper-boundary decoys remain inside the disposable sandbox"
check_eq "$decoy_untouched18" "1" "caller-level helper-boundary decoys remain present and empty"
decoy_files18="$(find "$fake_targets18" -type f | wc -l | tr -d ' ')"
check_eq "$decoy_files18" "0" "isolated helper-boundary fault sandbox receives no files"

# 19. Self-test creation-time identity capture failure refuses cleanup and
# reports uncertainty instead of deleting an unvalidated directory.
case19="$TEST_SANDBOX/case19"
fake_stat_bin19="$case19/fakebin"
mkdir -p "$fake_stat_bin19"
printf '#!/bin/sh\nexit 1\n' > "$fake_stat_bin19/stat"
chmod +x "$fake_stat_bin19/stat"
base19="$case19/base"
mkdir -p "$base19"
out19="$case19/output.log"
run_capture "$out19" env -u tmp -u TMP -u TEMP TMPDIR="$base19" PATH="$fake_stat_bin19:$PATH" bash "$SCRIPT" --self-test
rc19=$?
check_eq "$rc19" "1" "creation-time identity capture failure exits 1"
check_contains "cannot establish identity of created self-test temporary directory" "$out19" "creation-time identity capture failure reports uncertainty"
check_contains "refusing cleanup" "$out19" "creation-time identity capture failure refuses cleanup"
remaining19="$(find "$base19" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')"
check_eq "$remaining19" "1" "creation-time identity capture failure leaves the unvalidated directory intact"

echo "==========================================================================="
echo "Passed: $TESTS_PASSED | Failed: $TESTS_FAILED"
[ "$TESTS_FAILED" -eq 0 ]
