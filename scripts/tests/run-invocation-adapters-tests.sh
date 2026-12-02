#!/usr/bin/env bash
# PromptKit OS - host invocation-adapter fixtures (issue #857).
#
# Proves the invocation-gating contract end to end:
#   1. the manifest validator fails closed on drift, orphans, and bad classes;
#   2. the adapter installer renders exactly the user-only workflows, is
#      byte-identical on re-run, detects drift, and refuses to touch a file it
#      did not create or a path that escapes the project root;
#   3. the OpenCode path stays advisory and never writes opencode.json;
#   4. pk:doctor reports the opt-in as absent on a default install, passes a
#      healthy install, and flags a tampered adapter;
#   5. init.sh, init.ps1 and the npm courier never reference the installer
#      (T1 invariant I3: nothing installs enforcement by default).
#
# Every case runs in a throwaway tree under a temp root. Nothing here touches the
# checkout it runs from.

set -euo pipefail
export LC_ALL=C

repo_root="$(builtin cd -- "$(dirname -- "$0")/../.." && pwd -P)"
validator_sh="$repo_root/scripts/validate-workflow-invocation.sh"
installer_sh="$repo_root/scripts/install-invocation-adapters.sh"
doctor_sh="$repo_root/scripts/check-doctor.sh"
manifest_src="$repo_root/scripts/workflow-invocation-classes.txt"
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

expect_not_contains() {
    local name="$1" needle="$2" haystack="$3"
    case "$haystack" in
        *"$needle"*) fail "$name (unexpected: $needle)" ;;
        *) pass "$name" ;;
    esac
}

expect_equal() {
    local name="$1" want="$2" got="$3"
    if [ "$want" = "$got" ]; then pass "$name"; else fail "$name (got $got, want $want)"; fi
}

# A minimal project root the installer and doctor both accept: the manifest, the
# workflow bodies it points at, and the PROMPTKIT.md doctor requires.
make_root() {
    local dir="$1"
    mkdir -p "$dir/scripts" "$dir/workflows" "$dir/docs/tasks"
    cp "$manifest_src" "$dir/scripts/workflow-invocation-classes.txt"
    local name
    for name in auto commit onboard pr ship api auth checkpoint data debug design-system doctor fix perf plan profile refactor reflect research review route sync tasks test tutor verify-bootstrap; do
        printf '# %s Workflow\n' "$name" > "$dir/workflows/$name.md"
    done
    printf 'profile: balanced\n' > "$dir/PROMPTKIT.md"
}

# The five user-only workflows, LC_ALL=C sorted, as the manifest declares them.
USER_ONLY_NAMES='auto commit onboard pr ship'

run_installer() {
    local dir="$1"; shift
    local status=0
    OUT="$(bash "$installer_sh" --root "$dir" "$@" 2>&1)" || status=$?
    STATUS=$status
}

run_validator() {
    local dir="$1"; shift
    local status=0
    OUT="$(bash "$validator_sh" --root "$dir" "$@" 2>&1)" || status=$?
    STATUS=$status
}

run_doctor() {
    local dir="$1"; shift
    local status=0
    OUT="$(bash "$doctor_sh" "$dir" "$@" 2>&1)" || status=$?
    STATUS=$status
}

# Doctor rows for the invocation scope only, so an unrelated check in a minimal
# fixture cannot mask the row this suite is asserting on.
invocation_rows() {
    printf '%s\n' "$1" | awk -F'\t' '$1 == "invocation" || $1 ~ /^invocation:/'
}

tree_hash() {
    ( builtin cd -- "$1" && find . -type f -print0 | sort -z | xargs -0 sha256sum ) | sha256sum | cut -d' ' -f1
}

# --- 1. manifest validation ------------------------------------------------

clean="$tmp/clean"
make_root "$clean"
run_validator "$clean"
expect_exit 'validator passes on the shipped manifest' 0 "$STATUS"
expect_contains 'validator reports the row split' '26 rows (5 user-only, 21 model-invocable)' "$OUT"

unclassified="$tmp/unclassified"
make_root "$unclassified"
printf '# extra\n' > "$unclassified/workflows/extra.md"
run_validator "$unclassified"
expect_exit 'validator fails on an unclassified workflow' 1 "$STATUS"
expect_contains 'validator names the unclassified workflow' 'unclassified|VIOLATION|extra' "$OUT"

orphan="$tmp/orphan"
make_root "$orphan"
printf 'ghost|model-invocable\n' >> "$orphan/scripts/workflow-invocation-classes.txt"
run_validator "$orphan"
expect_exit 'validator fails on an orphan manifest row' 1 "$STATUS"
expect_contains 'validator names the orphan row' 'orphan|VIOLATION|ghost' "$OUT"

badclass="$tmp/badclass"
make_root "$badclass"
printf 'extra|sometimes\n' >> "$badclass/scripts/workflow-invocation-classes.txt"
printf '# extra\n' > "$badclass/workflows/extra.md"
run_validator "$badclass"
expect_exit 'validator fails closed on an unknown class' 2 "$STATUS"
expect_contains 'validator reports the unknown class' 'unknown class "sometimes"' "$OUT"

nomanifest="$tmp/nomanifest"
mkdir -p "$nomanifest/workflows"
run_validator "$nomanifest"
expect_exit 'validator fails closed when the manifest is missing' 2 "$STATUS"

# --- 2. adapter install / check / remove -----------------------------------

for host in claude cursor codex; do
    root="$tmp/host-$host"
    make_root "$root"

    run_installer "$root" --host "$host" --install
    expect_exit "$host: install succeeds" 0 "$STATUS"

    case "$host" in
        claude) skills='.claude/skills' ;;
        cursor) skills='.cursor/skills' ;;
        codex) skills='.agents/skills' ;;
    esac

    count=0
    for name in $USER_ONLY_NAMES; do
        if [ -f "$root/$skills/pk-$name/SKILL.md" ]; then count=$((count + 1)); fi
    done
    expect_equal "$host: an adapter exists for every user-only workflow" 5 "$count"

    leaked=0
    for name in api auth checkpoint data debug design-system doctor fix perf plan profile refactor reflect research review route sync tasks test tutor verify-bootstrap; do
        if [ -e "$root/$skills/pk-$name" ]; then leaked=$((leaked + 1)); fi
    done
    expect_equal "$host: no adapter exists for a model-invocable workflow" 0 "$leaked"

    if [ "$host" = 'codex' ]; then
        policies=0
        for name in $USER_ONLY_NAMES; do
            if grep -q 'allow_implicit_invocation: false' "$root/$skills/pk-$name/agents/openai.yaml" 2>/dev/null; then
                policies=$((policies + 1))
            fi
        done
        expect_equal 'codex: every adapter carries the implicit-invocation gate' 5 "$policies"
    else
        gates=0
        for name in $USER_ONLY_NAMES; do
            if grep -q '^disable-model-invocation: true$' "$root/$skills/pk-$name/SKILL.md" 2>/dev/null; then
                gates=$((gates + 1))
            fi
        done
        expect_equal "$host: every adapter carries disable-model-invocation" 5 "$gates"
    fi

    first_hash="$(tree_hash "$root")"
    run_installer "$root" --host "$host" --install
    expect_exit "$host: re-install succeeds" 0 "$STATUS"
    expect_contains "$host: re-install reports no change" 'RESULT|CURRENT' "$OUT"
    expect_equal "$host: re-install is byte-identical" "$first_hash" "$(tree_hash "$root")"

    run_installer "$root" --host "$host" --check
    expect_exit "$host: check passes on a clean install" 0 "$STATUS"
    expect_contains "$host: check reports current" 'RESULT|CURRENT' "$OUT"

    # Drift: append a line to one managed adapter and the check must fail.
    printf '\nhand edit\n' >> "$root/$skills/pk-pr/SKILL.md"
    run_installer "$root" --host "$host" --check
    expect_exit "$host: check fails on drift" 1 "$STATUS"
    expect_contains "$host: check names the drifted file" 'DRIFT|' "$OUT"

    # A hand-edited managed file must not be deleted, and the refusal must be
    # atomic: nothing else in the tree may disappear.
    before_refusal="$(tree_hash "$root")"
    run_installer "$root" --host "$host" --remove
    expect_exit "$host: remove refuses a hand-edited managed file" 2 "$STATUS"
    expect_contains "$host: refusal explains itself" 'refusing to delete a managed file a human edited' "$OUT"
    expect_equal "$host: refusal leaves the tree untouched" "$before_refusal" "$(tree_hash "$root")"

    # Restore, then a clean remove must delete every managed file and prune the
    # directories it created.
    run_installer "$root" --host "$host" --install
    expect_exit "$host: install repairs the drift" 0 "$STATUS"
    run_installer "$root" --host "$host" --remove
    expect_exit "$host: remove succeeds on a clean install" 0 "$STATUS"
    expect_contains "$host: remove reports removal" 'RESULT|REMOVED' "$OUT"
    if [ -e "$root/$skills" ]; then
        fail "$host: remove prunes the skills directory it created"
    else
        pass "$host: remove prunes the skills directory it created"
    fi

    run_installer "$root" --host "$host" --check
    expect_exit "$host: check passes once the adapters are gone" 0 "$STATUS"
    expect_contains "$host: check reports the opt-in as absent" 'RESULT|ABSENT' "$OUT"
done

# --- 2b. fail-closed refusals ----------------------------------------------

foreign="$tmp/foreign"
make_root "$foreign"
mkdir -p "$foreign/.claude/skills/pk-auto"
printf 'user content\n' > "$foreign/.claude/skills/pk-auto/SKILL.md"
run_installer "$foreign" --host claude --install
expect_exit 'installer refuses to overwrite a file it did not create' 2 "$STATUS"
expect_contains 'refusal names the foreign file' 'refusing to overwrite a file PromptKit OS did not create' "$OUT"
expect_equal 'refusal leaves the foreign file intact' 'user content' "$(cat "$foreign/.claude/skills/pk-auto/SKILL.md")"

symlinked="$tmp/symlinked"
make_root "$symlinked"
mkdir -p "$symlinked/outside"
ln -s "$symlinked/outside" "$symlinked/.claude"
run_installer "$symlinked" --host claude --install
expect_exit 'installer refuses to write through a symlinked directory' 2 "$STATUS"
expect_contains 'symlink refusal explains itself' 'refusing to write through a symlink' "$OUT"
if [ -z "$(ls -A "$symlinked/outside")" ]; then
    pass 'symlink refusal wrote nothing through the link'
else
    fail 'symlink refusal wrote nothing through the link'
fi

escaping="$tmp/escaping"
make_root "$escaping"
mkdir -p "$escaping/.cursor" "$tmp/escape-target"
ln -s "$tmp/escape-target" "$escaping/.cursor/skills"
run_installer "$escaping" --host cursor --install
expect_exit 'installer refuses a path that escapes the project root' 2 "$STATUS"
if [ -z "$(ls -A "$tmp/escape-target")" ]; then
    pass 'out-of-root refusal wrote nothing outside the root'
else
    fail 'out-of-root refusal wrote nothing outside the root'
fi

badhost="$tmp/badhost"
make_root "$badhost"
run_installer "$badhost" --host nope --install
expect_exit 'installer rejects an unknown host' 2 "$STATUS"
expect_contains 'unknown-host refusal lists the supported hosts' 'unknown host: nope' "$OUT"

noaction="$tmp/noaction"
make_root "$noaction"
run_installer "$noaction" --host claude
expect_exit 'installer requires an action' 2 "$STATUS"

# --- 3. OpenCode stays advisory --------------------------------------------

opencode="$tmp/opencode"
make_root "$opencode"
printf '{\n  "$schema": "https://opencode.ai/config.json"\n}\n' > "$opencode/opencode.json"
opencode_before="$(sha256sum "$opencode/opencode.json" | cut -d' ' -f1)"

run_installer "$opencode" --print-opencode-snippet
expect_exit 'opencode snippet exits 0' 0 "$STATUS"
snippet="$OUT"
if printf '%s' "$snippet" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>{JSON.parse(d);});' 2>/dev/null; then
    pass 'opencode snippet is valid JSON'
else
    fail 'opencode snippet is valid JSON'
fi
denies=0
for name in $USER_ONLY_NAMES; do
    if printf '%s' "$snippet" | grep -q "\"pk-$name\": \"deny\""; then denies=$((denies + 1)); fi
done
expect_equal 'opencode snippet denies every user-only workflow' 5 "$denies"
expect_not_contains 'opencode snippet denies no model-invocable workflow' '"pk-review": "deny"' "$snippet"

run_installer "$opencode" --host opencode --install
expect_exit 'opencode install is advisory and exits 0' 0 "$STATUS"
expect_contains 'opencode install says it is advisory' 'ADVISORY' "$OUT"
expect_contains 'opencode install points at the snippet' '--print-opencode-snippet' "$OUT"
expect_equal 'opencode install never modifies opencode.json' "$opencode_before" "$(sha256sum "$opencode/opencode.json" | cut -d' ' -f1)"
if [ -e "$opencode/.opencode/skills" ]; then
    fail 'opencode install creates no adapter directory'
else
    pass 'opencode install creates no adapter directory'
fi

# --- 4. pk:doctor integration ----------------------------------------------

doctor_default="$tmp/doctor-default"
make_root "$doctor_default"
run_doctor "$doctor_default"
rows="$(invocation_rows "$OUT")"
expect_contains 'doctor reports the opt-in as absent on a default install' 'SKIP(opt-in absent)' "$rows"
expect_not_contains 'doctor never fails a default install over invocation gating' 'DIVERGED' "$rows"

doctor_ok="$tmp/doctor-ok"
make_root "$doctor_ok"
run_installer "$doctor_ok" --host claude --install >/dev/null 2>&1 || true
run_installer "$doctor_ok" --host codex --install >/dev/null 2>&1 || true
run_doctor "$doctor_ok"
rows="$(invocation_rows "$OUT")"
expect_contains 'doctor sees the installed claude adapters' 'invocation:.claude/skills/pk-pr/SKILL.md' "$rows"
expect_contains 'doctor sees the installed codex adapters' 'invocation:.agents/skills/pk-ship/SKILL.md' "$rows"
expect_not_contains 'doctor passes a healthy adapter install' 'DIVERGED' "$rows"

doctor_drift="$tmp/doctor-drift"
make_root "$doctor_drift"
run_installer "$doctor_drift" --host claude --install >/dev/null 2>&1 || true
sed -i 's/^disable-model-invocation: true$/disable-model-invocation: false/' "$doctor_drift/.claude/skills/pk-pr/SKILL.md"
run_doctor "$doctor_drift"
rows="$(invocation_rows "$OUT")"
expect_contains 'doctor flags a tampered host gate' 'DIVERGED' "$rows"
expect_contains 'doctor names the tampered adapter' 'invocation:.claude/skills/pk-pr/SKILL.md' "$rows"

doctor_symlink="$tmp/doctor-symlink"
make_root "$doctor_symlink"
run_installer "$doctor_symlink" --host claude --install >/dev/null 2>&1 || true
mv "$doctor_symlink/.claude/skills/pk-pr/SKILL.md" "$doctor_symlink/outside-leaf.md"
ln -s "$doctor_symlink/outside-leaf.md" "$doctor_symlink/.claude/skills/pk-pr/SKILL.md"
run_doctor "$doctor_symlink"
rows="$(invocation_rows "$OUT")"
expect_contains 'doctor flags a symlinked adapter' 'adapter path is or contains a symlink' "$rows"

# --- 5. I3: nothing installs an adapter by default -------------------------

for courier in init.sh init.ps1 package/bin/promptkit-os.js; do
    if [ -f "$repo_root/$courier" ]; then
        if grep -q 'install-invocation-adapters' "$repo_root/$courier"; then
            fail "I3: $courier must not reference the invocation-adapter installer"
        else
            pass "I3: $courier does not reference the invocation-adapter installer"
        fi
    else
        fail "I3: $courier is missing from the checkout"
    fi
done

# --- summary ---------------------------------------------------------------

if [ "$failed" -eq 0 ]; then
    printf 'INVOCATION_ADAPTER_TESTS|PASS|%s passed\n' "$passed"
    exit 0
fi
printf 'INVOCATION_ADAPTER_TESTS|FAIL|%s failed, %s passed\n' "$failed" "$passed" >&2
exit 1
