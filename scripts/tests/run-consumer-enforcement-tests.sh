#!/usr/bin/env bash
# PromptKit OS - consumer enforcement fixtures (T2 pilot, issue #856).
#
# Proves the six idempotency properties from the enforcement spec section 6.1
# plus the exit-code contract from section 5.4, against a real git repository:
#   marker-managed, re-entrant, reversible, drift-detectable,
#   non-destructive on conflict, deterministic body.
#
# Every case runs in a throwaway repository under a temp root. Nothing here
# touches the checkout it runs from.

set -euo pipefail

repo_root="$(builtin cd -- "$(dirname -- "$0")/../.." && pwd -P)"
checker_sh="$repo_root/scripts/check-consumer-enforcement.sh"
checker_mjs="$repo_root/scripts/check-consumer-enforcement.mjs"
installer_sh="$repo_root/scripts/install-enforcement-hook.sh"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

passed=0
failed=0

pass() { passed=$((passed + 1)); printf 'PASS|%s\n' "$1"; }
fail() { failed=$((failed + 1)); printf 'FAIL|%s\n' "$1" >&2; }

expect_exit() {
    local name="$1" want="$2" got="$3"
    if [ "$got" -eq "$want" ]; then pass "$name"; else fail "$name (exit $got, want $want)"; fi
}

expect_contains() {
    local name="$1" needle="$2" haystack="$3"
    case "$haystack" in
        *"$needle"*) pass "$name" ;;
        *) fail "$name (missing: $needle)" ;;
    esac
}

expect_equal() {
    local name="$1" want="$2" got="$3"
    if [ "$want" = "$got" ]; then pass "$name"; else fail "$name (got $got, want $want)"; fi
}

# A tree that satisfies every consumer check.
make_valid_tree() {
    local dir="$1"
    mkdir -p "$dir/templates" "$dir/workflows" "$dir/protocols" "$dir/docs"
    printf '%s\n' '<!-- PROMPTKIT_START -->' 'directive' '<!-- PROMPTKIT_END -->' > "$dir/AGENTS.md"
    printf '%s\n' 'profile: balanced' > "$dir/PROMPTKIT.md"
    printf '%s\n' '# directive' > "$dir/templates/agent-directive-template.md"
    printf '%s\n' '# plan' > "$dir/workflows/plan.md"
    printf '%s\n' '# gate' > "$dir/protocols/code-quality-gate.md"
    printf '%s\n' '# state' > "$dir/docs/STATE.md"
}

# A git repository carrying the shipped checker and installer.
make_repo() {
    local dir="$1"
    mkdir -p "$dir/scripts"
    git -C "$dir" init -q .
    git -C "$dir" config user.email "fixture@example.invalid"
    git -C "$dir" config user.name "Fixture"
    git -C "$dir" config commit.gpgsign false
    rm -f "$dir"/.git/hooks/*
    cp "$checker_mjs" "$dir/scripts/"
    cp "$checker_sh" "$dir/scripts/"
    cp "$repo_root/scripts/install-enforcement-hook.mjs" "$dir/scripts/"
    cp "$installer_sh" "$dir/scripts/"
    chmod +x "$dir/scripts/check-consumer-enforcement.sh" "$dir/scripts/install-enforcement-hook.sh"
}

hooks_dir() { git -C "$1" rev-parse --path-format=absolute --git-path hooks; }

tree_hash() {
    ( builtin cd -- "$1" && find . -type f -print0 | sort -z | xargs -0 sha256sum ) | sha256sum | cut -d" " -f1
}

commit_exit() {
    local dir="$1"
    git -C "$dir" add -A >/dev/null 2>&1 || true
    if git -C "$dir" commit -q -m "fixture commit" >/dev/null 2>&1; then
        printf "0"
    else
        printf "%s" "$?"
    fi
}

# --- entry point contract -------------------------------------------------

valid="$tmp/valid"
make_valid_tree "$valid"
rc=0
out="$(bash "$checker_sh" --root "$valid" 2>&1)" || rc=$?
expect_exit "entry point passes a valid tree" 0 "$rc"
expect_contains "entry point reports the directive check" "directive|PASS" "$out"
expect_contains "entry point reports the profile check" "profile|PASS balanced" "$out"
expect_contains "entry point reports the engine check" "engine|PASS" "$out"
expect_contains "entry point reports the state check" "state|PASS" "$out"
expect_contains "entry point reports the attribution check" "attribution|PASS" "$out"
expect_contains "entry point ends with result|PASS" "result|PASS" "$out"

empty="$tmp/empty"
mkdir -p "$empty"
rc=0
out="$(bash "$checker_sh" --root "$empty" 2>&1)" || rc=$?
expect_exit "entry point fails a violating tree" 1 "$rc"
expect_contains "violating tree reports result|VIOLATION" "result|VIOLATION" "$out"
expect_contains "violating tree names the missing directive" "directive|VIOLATION" "$out"

rc=0
out="$(bash "$checker_sh" --root "$tmp/does-not-exist" 2>&1)" || rc=$?
expect_exit "entry point errors on a missing root" 2 "$rc"
expect_contains "missing root reports result|ERROR" "result|ERROR" "$out"

rc=0
out="$(bash "$checker_sh" --bogus 2>&1)" || rc=$?
expect_exit "entry point errors on an unknown argument" 2 "$rc"

rc=0
out="$(bash "$checker_sh" --help 2>&1)" || rc=$?
expect_exit "entry point help exits 0" 0 "$rc"
expect_contains "help documents the exit contract" "Exit codes" "$out"

before="$(tree_hash "$valid")"
bash "$checker_sh" --root "$valid" >/dev/null 2>&1 || true
after="$(tree_hash "$valid")"
expect_equal "entry point writes nothing" "$before" "$after"

rc=0
out="$(env -i PATH=/nonexistent /bin/bash "$checker_sh" --root "$valid" 2>&1)" || rc=$?
expect_exit "entry point fails closed without node" 2 "$rc"
expect_contains "missing node is reported on stderr" "node is required" "$out"

if command -v bwrap >/dev/null 2>&1 && bwrap --unshare-net --dev-bind / / --chdir / true >/dev/null 2>&1; then
    rc=0
    out="$(bwrap --unshare-net --dev-bind / / --chdir "$valid" node "$checker_mjs" --root "$valid" 2>&1)" || rc=$?
    expect_exit "entry point runs with no network" 0 "$rc"
    expect_contains "network-isolated run still passes" "result|PASS" "$out"
else
    fail "entry point runs with no network (bwrap unavailable)"
fi

# --- installer: marker-managed, re-entrant, reversible ---------------------

repo="$tmp/repo"
make_repo "$repo"
make_valid_tree "$repo"
hooks="$(hooks_dir "$repo")"
hook="$hooks/pre-commit"

rc=0
out="$(bash "$installer_sh" --root "$repo" --with-hooks 2>&1)" || rc=$?
expect_exit "installer installs into a repository without a hook" 0 "$rc"
expect_contains "installer reports INSTALLED" "enforcement-hook|INSTALLED|" "$out"
if [ -x "$hook" ]; then pass "installed hook is executable"; else fail "installed hook is executable"; fi

first_hash="$(sha256sum "$hook" | cut -d" " -f1)"
rc=0
out="$(bash "$installer_sh" --root "$repo" --with-hooks 2>&1)" || rc=$?
expect_exit "installer re-run exits 0" 0 "$rc"
expect_contains "installer re-run reports UNCHANGED" "enforcement-hook|UNCHANGED|" "$out"
expect_equal "installer re-run is byte-identical" "$first_hash" "$(sha256sum "$hook" | cut -d" " -f1)"

rc=0
out="$(bash "$installer_sh" --root "$repo" --check 2>&1)" || rc=$?
expect_exit "check reports a current install" 0 "$rc"
expect_contains "check reports CURRENT" "enforcement-hook|CURRENT|" "$out"

rc=0
out="$(bash "$installer_sh" --root "$repo" --remove 2>&1)" || rc=$?
expect_exit "remove exits 0" 0 "$rc"
expect_contains "remove reports REMOVED" "enforcement-hook|REMOVED|" "$out"
if [ -e "$hook" ]; then fail "remove deletes a hook it created"; else pass "remove deletes a hook it created"; fi

rc=0
out="$(bash "$installer_sh" --root "$repo" --remove 2>&1)" || rc=$?
expect_exit "remove on an absent hook exits 0" 0 "$rc"
expect_contains "remove on an absent hook reports ABSENT" "enforcement-hook|ABSENT|" "$out"

# --- installer: preserves and restores a pre-existing hook ----------------

repo2="$tmp/repo2"
make_repo "$repo2"
make_valid_tree "$repo2"
hooks2="$(hooks_dir "$repo2")"
hook2="$hooks2/pre-commit"
printf '%s\n' '#!/bin/sh' 'echo pre-existing hook' 'exit 0' > "$hook2"
chmod 0700 "$hook2"
original_hash="$(sha256sum "$hook2" | cut -d" " -f1)"
original_mode="$(stat -c "%a" "$hook2")"

rc=0
out="$(bash "$installer_sh" --root "$repo2" --with-hooks 2>&1)" || rc=$?
expect_exit "installer installs over a pre-existing hook" 0 "$rc"
if [ -f "$hook2.promptkit-enforcement-orig" ]; then pass "installer preserves the original in a sidecar"; else fail "installer preserves the original in a sidecar"; fi
expect_equal "sidecar holds the original bytes" "$original_hash" "$(sha256sum "$hook2.promptkit-enforcement-orig" | cut -d" " -f1)"
expect_equal "sidecar holds the original mode" "$original_mode" "$(stat -c "%a" "$hook2.promptkit-enforcement-orig")"
expect_contains "managed region is present" "# >>> PROMPTKIT_CONSUMER_ENFORCEMENT >>>" "$(cat "$hook2")"
expect_contains "pre-existing content survives" "echo pre-existing hook" "$(cat "$hook2")"

rc=0
out="$(bash "$installer_sh" --root "$repo2" --remove 2>&1)" || rc=$?
expect_exit "remove over a pre-existing hook exits 0" 0 "$rc"
expect_equal "remove restores the original bytes" "$original_hash" "$(sha256sum "$hook2" | cut -d" " -f1)"
expect_equal "remove restores the original mode" "$original_mode" "$(stat -c "%a" "$hook2")"
if [ -e "$hook2.promptkit-enforcement-orig" ]; then fail "remove deletes the sidecar"; else pass "remove deletes the sidecar"; fi

# --- installer: drift detection and non-destructive conflict --------------

repo3="$tmp/repo3"
make_repo "$repo3"
make_valid_tree "$repo3"
hooks3="$(hooks_dir "$repo3")"
hook3="$hooks3/pre-commit"
bash "$installer_sh" --root "$repo3" --with-hooks >/dev/null 2>&1
# Edit a line inside the managed region, not around it.
sed -i 's/^pk_module=""$/pk_module="hand-edited"/' "$hook3"
edited_hash="$(sha256sum "$hook3" | cut -d" " -f1)"

rc=0
out="$(bash "$installer_sh" --root "$repo3" --check 2>&1)" || rc=$?
expect_exit "check detects drift" 1 "$rc"
expect_contains "check reports DRIFT" "enforcement-hook|DRIFT|" "$out"

rc=0
out="$(bash "$installer_sh" --root "$repo3" --remove 2>&1)" || rc=$?
expect_exit "remove refuses an edited region" 2 "$rc"
expect_contains "remove reports REFUSED" "enforcement-hook|REFUSED|" "$out"
expect_equal "refused remove leaves the file untouched" "$edited_hash" "$(sha256sum "$hook3" | cut -d" " -f1)"

# --- installer: deterministic body ----------------------------------------

repo4="$tmp/repo4"
make_repo "$repo4"
make_valid_tree "$repo4"
bash "$installer_sh" --root "$repo4" --with-hooks >/dev/null 2>&1
hook4="$(hooks_dir "$repo4")/pre-commit"
expect_equal "managed body is deterministic across repositories" "$first_hash" "$(sha256sum "$hook4" | cut -d" " -f1)"

# --- installer: error paths -----------------------------------------------

rc=0
out="$(bash "$installer_sh" --root "$tmp/not-a-repo" --with-hooks 2>&1)" || rc=$?
expect_exit "installer errors outside a git repository" 2 "$rc"

rc=0
out="$(bash "$installer_sh" --root "$repo" 2>&1)" || rc=$?
expect_exit "installer requires an action" 2 "$rc"

rc=0
out="$(env -i PATH=/nonexistent /bin/bash "$installer_sh" --root "$repo" --with-hooks 2>&1)" || rc=$?
expect_exit "installer fails closed without node" 2 "$rc"

# --- the hook actually blocks ---------------------------------------------

blocked="$tmp/blocked"
make_repo "$blocked"
mkdir -p "$blocked/docs"
printf '%s\n' '# state' > "$blocked/docs/STATE.md"
bash "$installer_sh" --root "$blocked" --with-hooks >/dev/null 2>&1
expect_exit "hook blocks a commit on a violating tree" 1 "$(commit_exit "$blocked")"

allowed="$tmp/allowed"
make_repo "$allowed"
make_valid_tree "$allowed"
bash "$installer_sh" --root "$allowed" --with-hooks >/dev/null 2>&1
expect_exit "hook allows a commit on a valid tree" 0 "$(commit_exit "$allowed")"

# A pre-existing hook that exits 0 early must not defeat the check.
early="$tmp/early"
make_repo "$early"
mkdir -p "$early/docs"
printf '%s\n' '# state' > "$early/docs/STATE.md"
early_hook="$(hooks_dir "$early")/pre-commit"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$early_hook"
chmod 0755 "$early_hook"
bash "$installer_sh" --root "$early" --with-hooks >/dev/null 2>&1
expect_exit "hook fires before a pre-existing exit 0" 1 "$(commit_exit "$early")"

# Exit 2 from the checker must block, not allow (fail-closed). The hook runs
# the module directly, so the module is what has to fail here.
failclosed="$tmp/failclosed"
make_repo "$failclosed"
make_valid_tree "$failclosed"
printf '%s\n' 'process.exit(2);' > "$failclosed/scripts/check-consumer-enforcement.mjs"
bash "$installer_sh" --root "$failclosed" --with-hooks >/dev/null 2>&1
expect_exit "hook blocks when the checker exits 2" 1 "$(commit_exit "$failclosed")"

# A consumer archive preserves the tracked file mode, and the tracked mode of
# the forwarders is 0644. The hook must still work when nothing under scripts/
# is executable, otherwise every commit in a real install is blocked.
nonexec="$tmp/nonexec"
make_repo "$nonexec"
make_valid_tree "$nonexec"
chmod 0644 "$nonexec/scripts/check-consumer-enforcement.sh" "$nonexec/scripts/check-consumer-enforcement.mjs"
bash "$installer_sh" --root "$nonexec" --with-hooks >/dev/null 2>&1
expect_exit "hook works when the shipped scripts are not executable" 0 "$(commit_exit "$nonexec")"

# --- summary --------------------------------------------------------------

if [ "$failed" -eq 0 ]; then
    printf 'CONSUMER_ENFORCEMENT_TESTS|PASS|%s passed\n' "$passed"
    exit 0
fi
printf 'CONSUMER_ENFORCEMENT_TESTS|FAIL|%s failed, %s passed\n' "$failed" "$passed" >&2
exit 1
