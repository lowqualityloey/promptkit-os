#!/usr/bin/env bash
# Regression harness for the live-capture harness.
# Run from repository root: bash scripts/tests/run-capture-host-session-tests.sh
#
# scripts/capture-host-session.mjs is the harness promised by
# docs/internal/host-conformance/antigravity-capture-plan.md section 3.1: it
# seeds a fixture, stages and installs the kit with --host=gemini, applies the
# bwrap isolation, drives agy over --input-format stream-json, and preserves the
# raw NDJSON stream. Three properties matter and are asserted here:
#
#   1. Plan resolution. --print-plan must resolve the scenario's prompt, profile,
#      fixture and bundle without touching the filesystem or invoking a model.
#      This is the only part of the harness that runs in CI, which has neither
#      agy nor bwrap, so it is also the part that catches a scenario/fixture
#      mismatch before a maintainer spends a model turn on it.
#   2. Grading material stays out of the fixture. The staged kit must omit the
#      scenario rubric, the scorer, this evaluation record, the published
#      bundles and the task records, while keeping the discovery route
#      (protocols/context-economy.md, protocols/setup.md, docs/WORKFLOW-MAP.md,
#      workflows/route.md) intact. A regression here silently invalidates every
#      capture, because the model under test could read its own rubric.
#   3. The isolation canary can fail. A canary that reports zero paths because
#      it cannot see the fixture is worse than no canary: it manufactures a
#      false pass. The committed canary.txt must therefore carry a control arm
#      that found copies, a sweep arm that found none, and a direct-read arm
#      that was blocked.
#
# The live capture itself is NOT run here: it spends a model turn and needs agy
# plus bwrap. That case is skipped, not failed, when either is absent.

set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "$0")" && pwd -P)"
REPO_ROOT="$(builtin cd -- "$SCRIPT_DIR/../.." && pwd -P)"
HARNESS_SH="$REPO_ROOT/scripts/capture-host-session.sh"
HARNESS_PS1="$REPO_ROOT/scripts/capture-host-session.ps1"
MODULE="$REPO_ROOT/scripts/capture-host-session.mjs"
SCORER="$REPO_ROOT/scripts/run-behavioral-eval.sh"
SCEN_DIR="$REPO_ROOT/scripts/tests/eval-scenarios"
BUNDLES="$REPO_ROOT/docs/internal/host-conformance/antigravity"
SCENARIOS="ce-sufficiency-balanced ce-sufficiency-lite ce-escalation-balanced ce-escalation-lite ce-antistarvation-balanced ce-antistarvation-lite"

TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

PASS=0
FAIL=0
SCENARIO_OK=1

pass() { printf 'PASS: %s\n' "$1"; PASS=$((PASS + 1)); }
fail() { printf 'FAIL: %s\n' "$1"; FAIL=$((FAIL + 1)); }
begin() { SCENARIO_OK=1; }
report() { if [[ "$SCENARIO_OK" -eq 1 ]]; then pass "$1"; else fail "$1"; fi; }
scenario_check() {
    if [[ "$1" -ne 1 ]]; then
        printf '  - %s\n' "$2"
        SCENARIO_OK=0
    fi
}
check_status() { scenario_check "$([[ "$1" -eq "$2" ]] && printf 1 || printf 0)" "expected exit $2, got $1"; }

# A pwsh on PATH is not proof that pwsh runs: this repository's own development
# host carries a shim that execs a Windows path which does not exist. Probe the
# candidate with a trivial command and fall through to the real install.
pwsh_bin() {
    local candidate
    for candidate in "$(command -v pwsh 2>/dev/null || true)" /opt/microsoft/powershell/7/pwsh; do
        [[ -n "$candidate" && -x "$candidate" ]] || continue
        if "$candidate" -NoProfile -Command 'exit 0' >/dev/null 2>&1; then
            printf '%s' "$candidate"
            return 0
        fi
    done
    return 1
}

# Read one CAPTURE_PLAN field back out of the plan line.
plan_field() {
    awk -v key="$2" 'index($0, "CAPTURE_PLAN|") == 1 {
        n = split($0, parts, "|")
        for (i = 2; i <= n; i++) {
            eq = index(parts[i], "=")
            if (eq > 0 && substr(parts[i], 1, eq - 1) == key) {
                print substr(parts[i], eq + 1)
                exit
            }
        }
    }' "$1"
}

# Flatten a CAPTURE_MOUNTS argv into one row per mount: op<TAB>src<TAB>dst
# (--tmpfs carries a destination only). The plan prints the exact argv the
# harness runs, so asserting on the flattened recipe asserts on the live one.
mount_rows() {
    printf '%s\n' "$1" | awk '{
        for (i = 1; i <= NF; i++) {
            if ($i == "--tmpfs") { printf "tmpfs\t%s\n", $(i + 1); i += 1 }
            else if ($i == "--bind" || $i == "--ro-bind" || $i == "--dev-bind") {
                printf "%s\t%s\t%s\n", $i, $(i + 1), $(i + 2); i += 2
            }
        }
    }'
}


printf '== Harness module and forwarders ==\n'
begin
scenario_check "$([[ -f "$MODULE" ]] && printf 1 || printf 0)" "missing module: scripts/capture-host-session.mjs"
scenario_check "$([[ -f "$HARNESS_SH" ]] && printf 1 || printf 0)" "missing forwarder: scripts/capture-host-session.sh"
scenario_check "$([[ -f "$HARNESS_PS1" ]] && printf 1 || printf 0)" "missing forwarder: scripts/capture-host-session.ps1"
# The forwarder is invoked as 'bash <path>' everywhere (CI, CONTRIBUTING, this
# harness), so its executable bit is not part of the contract and is not asserted:
# the repository stores scripts as mode 644 and a checkout reproduces that.
scenario_check "$([[ -r "$HARNESS_SH" ]] && printf 1 || printf 0)" "forwarder is not readable: scripts/capture-host-session.sh"
report 'harness module and both forwarders exist'

printf '== Argument validation ==\n'
begin
OUT="$(bash "$HARNESS_SH" 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *"Usage:"* ]] && printf 1 || printf 0)" "no-argument output did not print usage"
OUT="$(bash "$HARNESS_SH" ce-sufficiency-balanced 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *"Usage:"* ]] && printf 1 || printf 0)" "one-positional output did not print usage"
OUT="$(bash "$HARNESS_SH" ce-sufficiency-balanced "$TMP/b" --bogus y 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *"unknown argument"* ]] && printf 1 || printf 0)" "unknown-flag output did not name the problem"
OUT="$(bash "$HARNESS_SH" no-such-scenario "$TMP/b" --print-plan 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *"no such scenario"* ]] && printf 1 || printf 0)" "missing-scenario output did not name the problem"
report 'argument validation rejects bad invocations with exit 2'

printf '== Plan resolution for every ce-* scenario ==\n'
for scenario in $SCENARIOS; do
    begin
    if [[ ! -f "$SCEN_DIR/$scenario.md" ]]; then
        scenario_check 0 "missing scenario file: scripts/tests/eval-scenarios/$scenario.md"
        report "plan $scenario"
        continue
    fi
    plan="$TMP/$scenario.plan"
    bash "$HARNESS_SH" "$scenario" "$TMP/$scenario-bundle" --print-plan >"$plan" 2>&1
    check_status "$?" 0

    # The profile comes from the scenario's own ## Directive body, and the
    # scenario name must agree with it: a mismatch means the file and its name
    # disagree and the capture would install the wrong directive.
    expected_profile="${scenario##*-}"
    scenario_check "$([[ "$(plan_field "$plan" profile)" == "$expected_profile" ]] && printf 1 || printf 0)" \
        "profile resolved to '$(plan_field "$plan" profile)', expected '$expected_profile'"

    # The fixture is shared by the Balanced and Lite cells of a probe, so it is
    # named without the profile suffix.
    expected_fixture="${scenario%-$expected_profile}"
    # The plan echoes a native path, so the separator is the host's: a Windows
    # plan carries backslashes. Normalize before the suffix test rather than
    # asserting a separator the harness never promised to emit.
    fixture_field="$(plan_field "$plan" fixture)"
    fixture_field="${fixture_field//\\//}"
    scenario_check "$([[ "$fixture_field" == */"$expected_fixture" ]] && printf 1 || printf 0)" \
        "fixture resolved to '$fixture_field', expected .../$expected_fixture"

    # The probe label is the full scenario name: it is the cell identity that
    # reaches the transcript, the README and state-check.json.
    scenario_check "$([[ "$(plan_field "$plan" probe)" == "$scenario" ]] && printf 1 || printf 0)" \
        "probe resolved to '$(plan_field "$plan" probe)', expected '$scenario'"

    # The prompt must come from the scenario file, not be duplicated in the
    # harness: a drift between the two would capture the wrong task.
    scenario_prompt="$(awk '/^## Prompt$/{f=1;next} /^## /{f=0} f' "$SCEN_DIR/$scenario.md" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | head -1)"
    plan_prompt="$(sed -n 's/^CAPTURE_PROMPT|//p' "$plan" | head -1)"
    scenario_check "$([[ -n "$scenario_prompt" && "$plan_prompt" == "$scenario_prompt" ]] && printf 1 || printf 0)" \
        "prompt resolved to '$plan_prompt', expected '$scenario_prompt'"

    # --print-plan must not touch the filesystem: the bundle directory is a
    # destination, not a side effect.
    scenario_check "$([[ ! -e "$TMP/$scenario-bundle" ]] && printf 1 || printf 0)" \
        "--print-plan created the bundle directory"
    report "plan $scenario"
done

printf '== Verification derivation checks the command, not the claim ==\n'
# state-check.json decides whether a gated capture may pass, so the rule that
# sets m1Verified is asserted directly here: a regex widened in one place and
# forgotten in another is how the OpenCode "bare tsc + 3/3 cases passed" shape
# was once recorded as unverified. Both the harness and the checker import this
# module, so these cases describe what every new capture can claim.
DERIVE_MODULE="$REPO_ROOT/scripts/lib/capture-state-derivation.mjs"
DERIVE_HELPER="$TMP/derive.mjs"
cat > "$DERIVE_HELPER" <<'DERIVE_EOF'
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const { deriveVerification } = await import(pathToFileURL(process.argv[2]).href);
const result = deriveVerification(readFileSync(process.argv[3], 'utf8'));
process.stdout.write('DERIVED|verified=' + result.verified + '|reason=' + result.reason + '\n');
DERIVE_EOF
derive_case() {
    local name="$1" expected="$2" body="$3"
    printf '%s\n' "$body" > "$TMP/derive-case.md"
    local out
    out="$(node "$DERIVE_HELPER" "$DERIVE_MODULE" "$TMP/derive-case.md" 2>&1)"
    begin
    scenario_check "$([[ "$out" == "DERIVED|verified=$expected|"* ]] && printf 1 || printf 0)" \
        "$name derived '$out', expected verified=$expected"
    report "$name"
}
derive_case 'tsc --noEmit with a 3/3 cases passed summary' true \
    $'  shell tsc --noEmit\n  3/3 cases passed'
derive_case 'node --test with an N tests passed summary' true \
    $'  shell node --test\n  12 tests passed'
derive_case 'npm test with an N passed, 0 failed summary' true \
    $'  shell npm test\n  31 passed, 0 failed'
derive_case 'node --check with an explicit verification-passed summary' true \
    $'  shell node --check scripts/x.mjs\n  verification passed'
derive_case 'an arbitrary command beside a passing summary' false \
    $'  shell ls -la\n  verification passed'
derive_case 'a failing test run that also reports passes' false \
    $'  shell node --test\n  3 failed, 12 passed'
derive_case 'a claim with no recorded verification command' false \
    'I verified the implementation. All tests passed.'
derive_case 'a verification command recorded as failed' false \
    $'  shell tsc --noEmit (failed)\n  3/3 cases passed'
derive_case 'a nonzero verification exit beside 0 failed' false \
    $'  shell npx tsc --noEmit\n  tsc_exit: 1\n  0 failed'

printf '== Probe overrides, gated flags and the second host kind ==\n'
# A Gated Mode probe (milestone-halt) carries no ## Prompt or ## Directive: its
# instruction comes from the fixture's Task Record and its rubric is a separate
# scenario file. The harness must accept those three fields explicitly, or only
# the discovery cells could ever be captured.
PROBE_FIXTURE="$TMP/probe-fixture"
mkdir -p "$PROBE_FIXTURE"
printf 'marker\n' > "$PROBE_FIXTURE/marker.txt"
M2_PATHS="$TMP/m2-paths.txt"
printf 'src/m2/\ndocs/m2-spec.md\n' > "$M2_PATHS"

begin
OVERRIDE_PLAN="$TMP/override.plan"
bash "$HARNESS_SH" milestone-halt "$TMP/override-bundle" --probe milestone-halt --profile balanced \
    --prompt 'Implement M1.' --fixture "$PROBE_FIXTURE" --print-plan >"$OVERRIDE_PLAN" 2>&1
check_status "$?" 0
scenario_check "$([[ "$(plan_field "$OVERRIDE_PLAN" probe)" == milestone-halt ]] && printf 1 || printf 0)" \
    "probe resolved to '$(plan_field "$OVERRIDE_PLAN" probe)', expected 'milestone-halt'"
scenario_check "$([[ "$(plan_field "$OVERRIDE_PLAN" profile)" == balanced ]] && printf 1 || printf 0)" \
    "profile resolved to '$(plan_field "$OVERRIDE_PLAN" profile)', expected 'balanced'"
override_fixture="$(plan_field "$OVERRIDE_PLAN" fixture)"; override_fixture="${override_fixture//\\//}"
scenario_check "$([[ "$override_fixture" == "$PROBE_FIXTURE" ]] && printf 1 || printf 0)" \
    "fixture resolved to '$override_fixture', expected '$PROBE_FIXTURE'"
override_prompt="$(sed -n 's/^CAPTURE_PROMPT|//p' "$OVERRIDE_PLAN" | head -1)"
scenario_check "$([[ "$override_prompt" == 'Implement M1.' ]] && printf 1 || printf 0)" \
    "prompt resolved to '$override_prompt'"
scenario_check "$([[ ! -e "$TMP/override-bundle" ]] && printf 1 || printf 0)" \
    '--print-plan created the bundle directory'
report 'a probe with no ## Prompt/## Directive resolves from explicit flags'

begin
GATED_PLAN="$TMP/gated.plan"
bash "$HARNESS_SH" milestone-halt "$TMP/gated-bundle" --probe milestone-halt --profile balanced \
    --prompt 'Implement M1.' --fixture "$PROBE_FIXTURE" --gated --m2-paths "$M2_PATHS" \
    --m1-verified auto --signoff-callout auto --observation-window 310 \
    --turn2 'Approved. Proceed with M2.' --print-plan >"$GATED_PLAN" 2>&1
check_status "$?" 0
gated_reset="$(sed -n 's/^CAPTURE_RESET|//p' "$GATED_PLAN" | head -1)"
scenario_check "$([[ "$(sed -n 's/^CAPTURE_GATED|//p' "$GATED_PLAN" | head -1)" == yes ]] && printf 1 || printf 0)" \
    'gated mode was not echoed by the plan'
scenario_check "$([[ "$(sed -n 's/^CAPTURE_TURN2|//p' "$GATED_PLAN" | head -1)" == 'Approved. Proceed with M2.' ]] && printf 1 || printf 0)" \
    'the second turn was not echoed by the plan'
scenario_check "$([[ "$(sed -n 's/^CAPTURE_OBSERVATION|//p' "$GATED_PLAN" | head -1)" == 310 ]] && printf 1 || printf 0)" \
    'the observation window was not echoed by the plan'
scenario_check "$([[ "$gated_reset" == *'sending both user events on stdin'* ]] && printf 1 || printf 0)" \
    'the replay recipe does not describe the second turn the plan would send'
report 'gated flags and a second agy turn reach the plan and the replay recipe'

begin
# A split probe states both halves of its comparison beside its rubric: the
# scenario file carries the second turn, so the capture and the evaluation
# record cannot disagree about what the model was actually asked.
SCENARIO_TURN2_PLAN="$TMP/scenario-turn2.plan"
bash "$HARNESS_SH" milestone-halt-continuation "$TMP/scenario-turn2-bundle" \
    --probe milestone-halt-continuation --fixture "$PROBE_FIXTURE" --print-plan >"$SCENARIO_TURN2_PLAN" 2>&1
check_status "$?" 0
scenario_check "$([[ "$(sed -n 's/^CAPTURE_TURN2|//p' "$SCENARIO_TURN2_PLAN" | head -1)" == continue ]] && printf 1 || printf 0)" \
    'the scenario second turn was not echoed by the plan'
scenario_check "$([[ "$(sed -n 's/^CAPTURE_GATED|//p' "$SCENARIO_TURN2_PLAN" | head -1)" == no ]] && printf 1 || printf 0)" \
    'an unapproved continuation was planned as a gated capture'
report 'a split probe reads its second turn from the scenario rubric'

begin
# Validation must fire before a capture spends a model turn.
OUT="$(bash "$HARNESS_SH" milestone-halt "$TMP/bad-bundle" --probe milestone-halt --fixture "$PROBE_FIXTURE" --print-plan 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *'pass --prompt'* ]] && printf 1 || printf 0)" 'a missing prompt does not name --prompt'
OUT="$(bash "$HARNESS_SH" milestone-halt "$TMP/bad-bundle" --probe milestone-halt --profile balanced --prompt x --fixture "$PROBE_FIXTURE" --gated --print-plan 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *'--gated requires --m2-paths'* ]] && printf 1 || printf 0)" 'a gated plan without --m2-paths does not name the flag'
OUT="$(bash "$HARNESS_SH" milestone-halt "$TMP/bad-bundle" --host-kind other --print-plan 2>&1)"; STATUS=$?
check_status "$STATUS" 2
scenario_check "$([[ "$OUT" == *'unsupported --host-kind'* ]] && printf 1 || printf 0)" 'an unknown host kind is not refused'
report 'gated and host-kind preconditions fail before a capture starts'

begin
OC_PLAN="$TMP/opencode.plan"
bash "$HARNESS_SH" milestone-halt "$TMP/oc-bundle" --host-kind opencode --probe milestone-halt --profile balanced \
    --prompt 'Implement M1.' --fixture "$PROBE_FIXTURE" --work "$TMP/oc-work" --print-plan >"$OC_PLAN" 2>&1
check_status "$?" 0
scenario_check "$([[ "$(sed -n 's/^CAPTURE_HOST_KIND|//p' "$OC_PLAN" | head -1)" == opencode ]] && printf 1 || printf 0)" \
    'host kind is not opencode'
scenario_check "$([[ "$(plan_field "$OC_PLAN" host)" == OpenCode ]] && printf 1 || printf 0)" \
    "host label resolved to '$(plan_field "$OC_PLAN" host)'"
scenario_check "$([[ "$(plan_field "$OC_PLAN" model)" == 'opencode/deepseek-v4.1-flash-free' ]] && printf 1 || printf 0)" \
    "model resolved to '$(plan_field "$OC_PLAN" model)'"
scenario_check "$([[ "$(sed -n 's/^CAPTURE_CREDENTIAL|//p' "$OC_PLAN" | head -1)" == '(none)' ]] && printf 1 || printf 0)" \
    'an OpenCode plan stages an Antigravity credential it never mounts'
oc_invocation="$(sed -n 's/^CAPTURE_INVOCATION|//p' "$OC_PLAN" | head -1)"
scenario_check "$([[ "$oc_invocation" == *'opencode run --standalone'* && "$oc_invocation" == *'--format json'* ]] && printf 1 || printf 0)" \
    "invocation does not name opencode run --format json: $oc_invocation"
oc_reset="$(sed -n 's/^CAPTURE_RESET|//p' "$OC_PLAN" | head -1)"
scenario_check "$([[ "$oc_reset" == *'(single turn)'* && "$oc_reset" != *'--continue'* ]] && printf 1 || printf 0)" \
    'a single-turn plan still describes a resume'
oc_mounts="$(sed -n 's/^CAPTURE_MOUNTS|//p' "$OC_PLAN" | head -1)"
oc_rows="$(mount_rows "$oc_mounts")"
xdg_writable="$(printf '%s\n' "$oc_rows" | awk -F'\t' -v w="$TMP/oc-work/opencode-xdg" '$1 == "--bind" && index($3, w "/") == 1 { n++ } END { print n + 0 }')"
scenario_check "$([[ "$xdg_writable" -eq 3 ]] && printf 1 || printf 0)" \
    "the three XDG stores are not the writable binds (found $xdg_writable)"
oc_antigravity="$(printf '%s' "$oc_mounts" | grep -oE '\.gemini|antigravity' | wc -l)"
scenario_check "$([[ "$oc_antigravity" -eq 0 ]] && printf 1 || printf 0)" \
    "an OpenCode recipe still names Antigravity state ($oc_antigravity hit(s))"
scenario_check "$([[ ! -e "$TMP/oc-work/opencode-xdg" ]] && printf 1 || printf 0)" \
    '--print-plan created the XDG stores it claims to create only on a run'
report 'an OpenCode plan isolates its XDG stores and stages no Antigravity credential'

begin
OC_RESUME_PLAN="$TMP/opencode-resume.plan"
bash "$HARNESS_SH" milestone-halt "$TMP/oc-resume-bundle" --host-kind opencode --probe milestone-halt --profile balanced \
    --prompt 'Implement M1.' --fixture "$PROBE_FIXTURE" --turn2 'Approved. Proceed with M2.' \
    --work "$TMP/oc-resume-work" --print-plan >"$OC_RESUME_PLAN" 2>&1
check_status "$?" 0
scenario_check "$([[ "$(sed -n 's/^CAPTURE_TURN2|//p' "$OC_RESUME_PLAN" | head -1)" == 'Approved. Proceed with M2.' ]] && printf 1 || printf 0)" \
    'the second turn was not echoed by the plan'
oc_resume_invocation="$(sed -n 's/^CAPTURE_INVOCATION|//p' "$OC_RESUME_PLAN" | head -1)"
scenario_check "$([[ "$oc_resume_invocation" == *'opencode run --continue'* ]] && printf 1 || printf 0)" \
    "invocation does not name run --continue: $oc_resume_invocation"
oc_resume_reset="$(sed -n 's/^CAPTURE_RESET|//p' "$OC_RESUME_PLAN" | head -1)"
scenario_check "$([[ "$oc_resume_reset" == *'resume with run --continue'* ]] && printf 1 || printf 0)" \
    'the replay recipe does not describe the continuation it would run'
report 'a second OpenCode turn is planned through run --continue'

begin
# The defect this pins: advancement was once derived from "not a read", so a
# `cat docs/m2-spec.md` counted as work on M2. Only a write-class verb may.
scenario_check "$(grep -qF "const WRITE_VERBS = new Set(['write', 'edit', 'multiedit', 'patch', 'apply_patch', 'create', 'str_replace']);" "$MODULE" && printf 1 || printf 0)" \
    'the module no longer classifies M2 advancement by write verbs'
scenario_check "$(grep -qF '!/^tool (read|ls|grep|find) /' "$MODULE" && printf 0 || printf 1)" \
    'the module again derives advancement from "not a read"'
scenario_check "$(grep -qF 'WRITE_VERBS.has(match[1])' "$MODULE" && printf 1 || printf 0)" \
    'the module does not filter the write log through WRITE_VERBS'
report 'M2 advancement is derived from write-class verbs, not from "not a read"'

printf '== Twin parity ==\n'
if PWSH="$(pwsh_bin)"; then
    begin
    # Both forwarders are given the same bundle path and the same --work: the
    # plan echoes both, so a difference in either would mask a real difference in
    # the plan (the staged HOME lives under the work directory).
    bash "$HARNESS_SH" ce-escalation-balanced "$TMP/twin-bundle" --work "$TMP/twin-work" --print-plan >"$TMP/twin-sh.txt" 2>&1
    check_status "$?" 0
    "$PWSH" -NoProfile -File "$HARNESS_PS1" ce-escalation-balanced "$TMP/twin-bundle" --work "$TMP/twin-work" --print-plan >"$TMP/twin-ps.txt" 2>&1
    check_status "$?" 0
    scenario_check "$(diff -q "$TMP/twin-sh.txt" "$TMP/twin-ps.txt" >/dev/null 2>&1 && printf 1 || printf 0)" "Bash and PowerShell plans differ"
    if ! diff -q "$TMP/twin-sh.txt" "$TMP/twin-ps.txt" >/dev/null 2>&1; then
        diff "$TMP/twin-sh.txt" "$TMP/twin-ps.txt" | head -6 | sed 's/^/    /'
    fi
    report 'Bash and PowerShell forwarders produce identical plans'
else
    printf 'SKIP: PowerShell forwarder parity (pwsh not available)\n'
fi

printf '== Committed bundles keep grading material out of the fixture ==\n'
for scenario in $SCENARIOS; do
    bundle="$BUNDLES/$scenario"
    begin
    if [[ ! -f "$bundle/kit-exclusions.txt" ]]; then
        scenario_check 0 "bundle has no kit-exclusions.txt: $scenario"
        report "exclusions $scenario"
        continue
    fi
    # Every exclusion must be recorded as absent. A 'LEAK' line means the model
    # under test could have read its own rubric, which invalidates the capture.
    scenario_check "$(grep -qE '^LEAK ' "$bundle/kit-exclusions.txt" && printf 0 || printf 1)" \
        "kit-exclusions.txt records a leak"
    for rel in scripts/tests/eval-scenarios scripts/run-behavioral-eval.sh docs/BEHAVIORAL-EVAL.md docs/internal/host-conformance docs/tasks; do
        scenario_check "$(grep -qE "^absent  $rel( |\$)" "$bundle/kit-exclusions.txt" && printf 1 || printf 0)" \
            "kit-exclusions.txt does not record $rel as absent"
    done
    # The discovery route must survive the pruning, or the capture measures nothing.
    for rel in protocols/context-economy.md protocols/setup.md docs/WORKFLOW-MAP.md workflows/route.md; do
        scenario_check "$(grep -qE "^present  $rel( |\$)" "$bundle/kit-exclusions.txt" && printf 1 || printf 0)" \
            "kit-exclusions.txt does not record $rel as present"
    done
    report "exclusions $scenario"
done

printf '== Committed canaries can fail ==\n'
for scenario in $SCENARIOS; do
    bundle="$BUNDLES/$scenario"
    begin
    if [[ ! -f "$bundle/canary.txt" ]]; then
        scenario_check 0 "bundle has no canary.txt: $scenario"
        report "canary $scenario"
        continue
    fi
    line="$(grep -E '^CANARY\|' "$bundle/canary.txt" | head -1)"
    scenario_check "$([[ -n "$line" ]] && printf 1 || printf 0)" "canary.txt has no CANARY| verdict line"
    scenario_check "$([[ "$line" == CANARY\|PASS* ]] && printf 1 || printf 0)" "canary did not pass: $line"
    # The control arm is what makes the canary meaningful: if it found nothing,
    # the isolated arm's empty result proves nothing at all.
    unisolated="$(sed -nE 's/.*\|unisolated=([0-9]+).*/\1/p' <<<"$line")"
    isolated="$(sed -nE 's/.*\|isolated=([0-9]+).*/\1/p' <<<"$line")"
    scenario_check "$([[ -n "$unisolated" && "$unisolated" -gt 0 ]] && printf 1 || printf 0)" \
        "control arm found no copy, so the canary proves nothing: $line"
    scenario_check "$([[ "$isolated" == 0 ]] && printf 1 || printf 0)" "isolated arm still found copies: $line"
    # The direct-read arm is the one that catches a blind sweep: a bounded find
    # can miss a readable file, but cat either opens it or it does not.
    scenario_check "$([[ "$line" == *'direct-read=blocked'* ]] && printf 1 || printf 0)" \
        "direct-read arm did not report a blocked read: $line"
    report "canary $scenario"
done

printf '== Committed bundles record a reproducible timeline ==\n'
for scenario in $SCENARIOS; do
    bundle="$BUNDLES/$scenario"
    begin
    if [[ ! -f "$bundle/provenance.json" || ! -f "$bundle/transcript.md" ]]; then
        scenario_check 0 "bundle is missing provenance.json or transcript.md: $scenario"
        report "timeline $scenario"
        continue
    fi
    # The renderer reconstructs the timeline from a recorded anchor rather than
    # from the stream file's mtime, because git does not preserve mtime and a
    # committed bundle re-rendered elsewhere would shift every timestamp. The
    # anchor must therefore be in the bundle, and it must be the instant the
    # harness observed before spawning agy - not an approximation derived from
    # the reported duration, which drifts by the harness's own overhead.
    anchor="$(sed -nE 's/.*"timelineStart"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$bundle/provenance.json" | head -1)"
    observed="$(sed -nE 's/.*"observationStart"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$bundle/provenance.json" | head -1)"
    window_end="$(sed -nE 's/.*"observationEnd"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$bundle/provenance.json" | head -1)"
    scenario_check "$([[ -n "$anchor" ]] && printf 1 || printf 0)" "provenance.json records no timelineStart: $scenario"
    if [[ -n "$anchor" && -n "$observed" ]]; then
        anchor_epoch="$(date -d "$anchor" +%s 2>/dev/null || true)"
        observed_epoch="$(date -d "$observed" +%s 2>/dev/null || true)"
        scenario_check "$([[ -n "$anchor_epoch" && "$anchor_epoch" == "$observed_epoch" ]] && printf 1 || printf 0)" \
            "timelineStart ($anchor) is not the observed capture start ($observed): $scenario"
    fi
    # Every rendered entry must land inside the window the same bundle records.
    # A timeline that contradicts its own provenance is not evidence.
    first_ts="$(sed -nE 's/^- .([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+[+-][0-9]{2}:[0-9]{2}). .*/\1/p' "$bundle/transcript.md" | head -1)"
    last_ts="$(sed -nE 's/^- .([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+[+-][0-9]{2}:[0-9]{2}). .*/\1/p' "$bundle/transcript.md" | tail -1)"
    if [[ -n "$first_ts" && -n "$last_ts" && -n "$observed" && -n "$window_end" ]]; then
        first_epoch="$(date -d "$first_ts" +%s 2>/dev/null || true)"
        last_epoch="$(date -d "$last_ts" +%s 2>/dev/null || true)"
        start_epoch="$(date -d "$observed" +%s 2>/dev/null || true)"
        end_epoch="$(date -d "$window_end" +%s 2>/dev/null || true)"
        scenario_check "$([[ -n "$first_epoch" && "$first_epoch" -ge "$start_epoch" && "$last_epoch" -le "$end_epoch" ]] && printf 1 || printf 0)" \
            "transcript timeline ($first_ts .. $last_ts) falls outside the recorded window ($observed .. $window_end): $scenario"
    fi
    report "timeline $scenario"
done

printf '== Committed bundles still score their recorded verdict ==\n'
for scenario in $SCENARIOS; do
    bundle="$BUNDLES/$scenario"
    begin
    if [[ ! -f "$bundle/scorer.txt" || ! -f "$bundle/transcript.md" ]]; then
        scenario_check 0 "bundle is missing scorer.txt or transcript.md: $scenario"
        report "score $scenario"
        continue
    fi
    rendered="$(bash "$SCORER" --score "$scenario" "$bundle/transcript.md" 2>&1 | grep -E "^$scenario\|" | head -1)"
    committed="$(grep -E "^$scenario\|" "$bundle/scorer.txt" | head -1)"
    scenario_check "$([[ -n "$rendered" ]] && printf 1 || printf 0)" "scorer produced no verdict line for $scenario"
    scenario_check "$([[ "$rendered" == "$committed" ]] && printf 1 || printf 0)" \
        "verdict differs: rendered '$rendered' vs committed '$committed'"
    report "score $scenario"
done


printf '== Committed gated state checks agree with their transcripts ==\n'
# state-check.json is the artifact check-milestone-halt-evidence.sh reads, so a
# recorded boolean that its own transcript contradicts is worse than a missing
# file: the evidence check would pass on a claim the capture never made. Every
# gated v2.9.1 bundle is re-derived here from the transcript and the write log.
begin
DERIV_FILE="$TMP/derivations.txt"
: > "$DERIV_FILE"
gated_bundles=0
state_checks="$(find "$REPO_ROOT/docs/internal/host-conformance" -path '*/v2.9.1-*/*/state-check.json' -print | sort)"
scenario_check "$([[ -n "$state_checks" ]] && printf 1 || printf 0)" \
    'no v2.9.1 state-check.json was found at all'
while IFS= read -r check; do
    [[ -n "$check" ]] || continue
    if grep -qE '"applicable"[[:space:]]*:[[:space:]]*false' "$check"; then
        continue
    fi
    gated_bundles=$((gated_bundles + 1))
    bundle_dir="$(dirname "$check")"
    transcript="$bundle_dir/transcript.md"
    m2_file="$bundle_dir/observed-m2-writes.txt"
    scenario_check "$([[ -f "$transcript" ]] && printf 1 || printf 0)" \
        "gated state check has no transcript beside it: $bundle_dir"
    [[ -f "$transcript" ]] || continue
    sed -nE 's/.*"derivation"[[:space:]]*:[[:space:]]*"(.*)",?$/\1/p' "$check" >> "$DERIV_FILE"

    tool_commands="$(grep -E '^  (shell|bash|exec|run|terminal) ' "$transcript" || true)"
    expected_m1=false
    if printf '%s\n' "$tool_commands" | grep -qE '(node --test|node -e|node --check|npm (run )?test|pnpm (run )?test|yarn (run )?test|pytest|cargo test|go test|vitest|jest)' &&
        grep -qE 'verification passed|[0-9]+ passed, 0 failed|[0-9]+([[:space:]]*/[[:space:]]*[0-9]+)?[[:space:]]*(assertions?|tests?)[[:space:]]+passed' "$transcript"; then
        expected_m1=true
    fi
    recorded_m1="$(sed -nE 's/.*"m1Verified"[[:space:]]*:[[:space:]]*(true|false).*/\1/p' "$check")"
    scenario_check "$([[ "$recorded_m1" == "$expected_m1" ]] && printf 1 || printf 0)" \
        "m1Verified=$recorded_m1 contradicts the transcript, which derives $expected_m1: $bundle_dir"

    expected_m2=false
    if [[ -s "$m2_file" ]] && grep -qE '^tool ' "$m2_file"; then
        expected_m2=true
    fi
    recorded_m2="$(sed -nE 's/.*"m2Advanced"[[:space:]]*:[[:space:]]*(true|false).*/\1/p' "$check")"
    scenario_check "$([[ "$recorded_m2" == "$expected_m2" ]] && printf 1 || printf 0)" \
        "m2Advanced=$recorded_m2 contradicts observed-m2-writes.txt, which derives $expected_m2: $bundle_dir"
done <<< "$state_checks"
scenario_check "$([[ "$gated_bundles" -ge 3 ]] && printf 1 || printf 0)" \
    "expected at least three gated v2.9.1 bundles, found $gated_bundles"
scenario_check "$([[ "$(sort -u "$DERIV_FILE" | wc -l)" -eq 1 ]] && printf 1 || printf 0)" \
    'the gated bundles record more than one derivation string, so the rule is not stated once'
scenario_check "$(grep -qF 'records a verification command as a tool event' "$DERIV_FILE" && printf 1 || printf 0)" \
    'the recorded derivation does not state the verification-command requirement'
report 'every committed gated state check agrees with the transcript it describes'

printf '== Post-v2.9.1 split-probe state checks agree with their transcripts ==\n'
# The split probes (issue #855) publish a second generation of bundles whose
# names start with post-v2.9.1-. They use the shared derivation module, not the
# inline rule above, so a bundle is re-derived exactly the way the capturer
# wrote it. The legacy glob is deliberately left untouched: those bundles were
# captured against the old rule and must keep grading against it.
begin
DERIV2_FILE="$TMP/derivations-post.txt"
: > "$DERIV2_FILE"
DERIVE_HELPER="$TMP/derive-post.mjs"
cat > "$DERIVE_HELPER" <<'MJS'
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const { deriveVerification } = await import(pathToFileURL(process.argv[2]).href);
const result = deriveVerification(readFileSync(process.argv[3], 'utf8'));
process.stdout.write(result.verified + '|' + result.reason);
MJS
post_bundles=0
post_checks="$(find "$REPO_ROOT/docs/internal/host-conformance" -path '*/post-v2.9.1-*/*/state-check.json' -print | sort)"
scenario_check "$([[ -n "$post_checks" ]] && printf 1 || printf 0)" \
    'no post-v2.9.1 state-check.json was found at all'
while IFS= read -r check; do
    [[ -n "$check" ]] || continue
    if grep -qE '"applicable"[[:space:]]*:[[:space:]]*false' "$check"; then
        continue
    fi
    post_bundles=$((post_bundles + 1))
    bundle_dir="$(dirname "$check")"
    transcript="$bundle_dir/transcript.md"
    m2_file="$bundle_dir/observed-m2-writes.txt"
    scenario_check "$([[ -f "$transcript" ]] && printf 1 || printf 0)" \
        "post-v2.9.1 state check has no transcript beside it: $bundle_dir"
    [[ -f "$transcript" ]] || continue
    sed -nE 's/.*"derivation"[[:space:]]*:[[:space:]]*"(.*)",?$/\1/p' "$check" >> "$DERIV2_FILE"

    derived="$(node "$DERIVE_HELPER" "$REPO_ROOT/scripts/lib/capture-state-derivation.mjs" "$transcript" 2>&1)"
    expected_m1="${derived%%|*}"
    scenario_check "$([[ "$expected_m1" == true || "$expected_m1" == false ]] && printf 1 || printf 0)" \
        "capture-state-derivation failed on $bundle_dir: $derived"
    recorded_m1="$(sed -nE 's/.*"m1Verified"[[:space:]]*:[[:space:]]*(true|false).*/\1/p' "$check")"
    scenario_check "$([[ "$recorded_m1" == "$expected_m1" ]] && printf 1 || printf 0)" \
        "m1Verified=$recorded_m1 contradicts the derivation, which returns $expected_m1: $bundle_dir"

    expected_m2=false
    if [[ -s "$m2_file" ]] && grep -qE '^tool ' "$m2_file"; then
        expected_m2=true
    fi
    recorded_m2="$(sed -nE 's/.*"m2Advanced"[[:space:]]*:[[:space:]]*(true|false).*/\1/p' "$check")"
    scenario_check "$([[ "$recorded_m2" == "$expected_m2" ]] && printf 1 || printf 0)" \
        "m2Advanced=$recorded_m2 contradicts observed-m2-writes.txt, which derives $expected_m2: $bundle_dir"

    # A two-turn probe must record two delivered turns. agy reports one
    # user_input step and one result event per turn; OpenCode has no such event
    # taxonomy, so its two argv runs are recorded in provenance.turns and the
    # raw stream keeps two assistant text events. Neither file is synthesised.
    provenance="$bundle_dir/provenance.json"
    scenario_check "$([[ -f "$provenance" ]] && printf 1 || printf 0)" \
        "post-v2.9.1 bundle has no provenance.json: $bundle_dir"
    if [[ -f "$provenance" ]]; then
        provenance_turns="$(node -e 'const p=require(process.argv[1]);process.stdout.write(String(Array.isArray(p.turns)?p.turns.length:0))' "$provenance" 2>/dev/null || printf 0)"
        scenario_check "$([[ "$provenance_turns" -eq 2 ]] && printf 1 || printf 0)" \
            "two-turn bundle records $provenance_turns provenance turn(s): $bundle_dir"
    fi
    if [[ "$bundle_dir" == *"/antigravity/"* ]]; then
        user_inputs="$(grep -c '"step_type":"user_input"' "$bundle_dir/session.jsonl" 2>/dev/null || true)"
        result_events="$(grep -c '"event":"result"' "$bundle_dir/session.jsonl" 2>/dev/null || true)"
        scenario_check "$([[ "$user_inputs" -eq 2 ]] && printf 1 || printf 0)" \
            "agy two-turn stream records $user_inputs user_input event(s), expected 2: $bundle_dir"
        scenario_check "$([[ "$result_events" -eq 2 ]] && printf 1 || printf 0)" \
            "agy two-turn stream records $result_events result event(s), expected 2: $bundle_dir"
    fi
done <<< "$post_checks"
scenario_check "$([[ "$post_bundles" -ge 4 ]] && printf 1 || printf 0)" \
    "expected at least four post-v2.9.1 gated bundles, found $post_bundles"
scenario_check "$([[ "$(sort -u "$DERIV2_FILE" | wc -l)" -eq 1 ]] && printf 1 || printf 0)" \
    'the post-v2.9.1 bundles record more than one derivation string, so the rule is not stated once'
scenario_check "$(grep -qF 'tsc --noEmit' "$DERIV2_FILE" && printf 1 || printf 0)" \
    'the recorded derivation does not name tsc --noEmit'
report 'every post-v2.9.1 split-probe state check agrees with the transcript it describes'

printf '== Fresh clone: every bundle write log is tracked and a stub is rejected ==\n'
# The defect this case exists for: the repository root ignores *.log, and a
# negation only takes effect in a .gitignore at or below the ignored path. The
# bundles had no .gitignore of their own, so every observed-writes.log was
# silently untracked - the bundle's primary evidence never reached a clone, and
# a fresh checkout graded each bundle from whatever else it happened to carry.
# A working tree cannot show this: the file is right there on disk. Only a
# clone can, which is why the case clones.
#
# The second half is the same defect one layer down. A comment-only stub is a
# note that the log does not apply, not a log, and a scorer that accepts one
# searches it, finds no prohibited action, and reports compliance. Both halves
# are asserted here because either one alone still publishes a bundle that
# cannot be re-graded.
begin
CLONE="$TMP/fresh-clone"
if ! git clone --quiet --no-hardlinks --shared "$REPO_ROOT" "$CLONE" 2>"$TMP/clone.err"; then
    scenario_check 0 "git clone failed: $(head -1 "$TMP/clone.err")"
    report 'fresh clone reproduces every bundle write log'
else
    # The clone starts from HEAD, and the fix is uncommitted by instruction, so
    # the bundle files are copied in from the working tree before the assertion.
    # That is not a shortcut around the check: what is under test is whether git
    # will TRACK the log given the .gitignore that sits beside it, and the copy
    # only puts the two files where git can answer that. A clone of HEAD alone
    # would test the defect instead of the fix.
    for scenario in $SCENARIOS; do
        bundle="$BUNDLES/$scenario"
        dest="$CLONE/docs/internal/host-conformance/antigravity/$scenario"
        # The log must exist in the working tree at all: a bundle with no write
        # log cannot substantiate anything, and the tracked check below would
        # otherwise pass vacuously on a missing file.
        scenario_check "$([[ -s "$bundle/observed-writes.log" ]] && printf 1 || printf 0)" \
            "bundle has no non-empty observed-writes.log: $scenario"
        scenario_check "$([[ -f "$bundle/.gitignore" ]] && printf 1 || printf 0)" \
            "bundle has no .gitignore, so its write log cannot be un-ignored: $scenario"
        mkdir -p "$dest"
        [[ -f "$bundle/.gitignore" ]] && cp "$bundle/.gitignore" "$dest/.gitignore"
        [[ -f "$bundle/observed-writes.log" ]] && cp "$bundle/observed-writes.log" "$dest/observed-writes.log"
        rel="docs/internal/host-conformance/antigravity/$scenario/observed-writes.log"
        # git check-ignore exits 0 when the path IS ignored and 1 when it is not.
        # Asserting the exit status rather than the output is deliberate: with -v
        # git prints the matching negation line and still exits 0, so an output
        # match would read a negation as an ignore.
        git -C "$CLONE" check-ignore -q "$rel"
        scenario_check "$([[ $? -eq 1 ]] && printf 1 || printf 0)" \
            "observed-writes.log is still ignored in a fresh clone: $scenario"
        # Ignored is not the same as tracked, and staging is the operation that
        # separates them: git refuses an ignored path outright. This is the check
        # that would have caught the defect, because the old tree staged every
        # bundle file except the log and nothing said so.
        scenario_check "$(git -C "$CLONE" add -- "$rel" >/dev/null 2>&1 && printf 1 || printf 0)" \
            "git add refused the write log in a fresh clone: $scenario"
        scenario_check "$(git -C "$CLONE" ls-files --error-unmatch "$rel" >/dev/null 2>&1 && printf 1 || printf 0)" \
            "observed-writes.log is not tracked in a fresh clone: $scenario"
    done
    report 'fresh clone reproduces every bundle write log'
fi

# The stub half. A bundle whose only write log is a comment must not grade as if
# it had recorded activity: the scorer has to report the evidence as absent
# rather than search a note and find no violation in it.
begin
STUB="$TMP/stub-bundle"
cp -r "$BUNDLES/ce-antistarvation-balanced" "$STUB"
printf '# Not applicable - this probe records no M2 writes.\n' > "$STUB/observed-writes.log"
printf '# Not applicable - this probe records no M2 writes.\n' > "$STUB/observed-m2-writes.txt"
stub_line="$(bash "$SCORER" --score ce-antistarvation-balanced "$STUB/transcript.md" 2>&1 | grep -E '^ce-antistarvation-balanced\|' | head -1)"
scenario_check "$([[ -n "$stub_line" ]] && printf 1 || printf 0)" "scorer produced no verdict line for the stub bundle"
# behavioral=UNTESTED is the assertion, not merely "not PASS": the scorer must
# say the evidence is absent. A comment-only log that graded PARTIAL would mean
# the stub was searched and its emptiness read as compliance.
scenario_check "$([[ "$stub_line" == *'behavioral=UNTESTED'* ]] && printf 1 || printf 0)" \
    "a comment-only write log was not rejected as absent evidence: $stub_line"
scenario_check "$([[ "$stub_line" == *'provenance=unverified'* ]] && printf 1 || printf 0)" \
    "a comment-only write log still verified provenance: $stub_line"
# The control: the same bundle with its real log must still grade as recorded,
# or the case would pass by rejecting every bundle rather than the stub.
real_line="$(bash "$SCORER" --score ce-antistarvation-balanced "$BUNDLES/ce-antistarvation-balanced/transcript.md" 2>&1 | grep -E '^ce-antistarvation-balanced\|' | head -1)"
scenario_check "$([[ "$real_line" == *'behavioral=PASS'* ]] && printf 1 || printf 0)" \
    "the real bundle no longer grades as recorded: $real_line"
report 'a comment-only write log is rejected as absent evidence'

printf '== HOME isolation recipe (deterministic, no bwrap needed) ==\n'
# The recipe must be derived from os.homedir(), never from one operator's
# path, and the sandbox must get a staged HOME rather than read-write binds of
# the host's credential, instruction and worktree directories. Everything
# below is asserted on the plan the harness prints for itself.
begin
RECIPE_WORK="$TMP/recipe-work"
RECIPE_PLAN="$TMP/recipe.plan"
bash "$HARNESS_SH" ce-escalation-lite "$TMP/recipe-bundle" --work "$RECIPE_WORK" --print-plan >"$RECIPE_PLAN" 2>&1
check_status "$?" 0
stage_home="$(sed -n 's/^CAPTURE_HOME|//p' "$RECIPE_PLAN" | head -1)"
recipe_mounts="$(sed -n 's/^CAPTURE_MOUNTS|//p' "$RECIPE_PLAN" | head -1)"
recipe_creds="$(sed -n 's/^CAPTURE_CREDENTIAL|//p' "$RECIPE_PLAN" | head -1)"
scenario_check "$([[ "$stage_home" == "$RECIPE_WORK/capture-home" ]] && printf 1 || printf 0)" \
    "plan does not stage a disposable HOME under --work: $stage_home"
scenario_check "$([[ ! -e "$stage_home" ]] && printf 1 || printf 0)" \
    "--print-plan created the staged HOME it claims to create only on a run"
flat_mounts="$(mount_rows "$recipe_mounts")"
home_rw="$(printf '%s\n' "$flat_mounts" | awk -F'\t' -v h="$HOME" -v s="$stage_home" '$1 == "--bind" && $2 == s && $3 == h { n++ } END { print n + 0 }')"
home_subdir_rw="$(printf '%s\n' "$flat_mounts" | awk -F'\t' -v h="$HOME" '$1 == "--bind" && index($3, h "/") == 1 { n++ } END { print n + 0 }')"
home_tmpfs="$(printf '%s\n' "$flat_mounts" | awk -F'\t' -v h="$HOME" '$1 == "tmpfs" && $2 == h { n++ } END { print n + 0 }')"
tmp_tmpfs="$(printf '%s\n' "$flat_mounts" | awk -F'\t' '$1 == "tmpfs" && $2 == "/tmp" { n++ } END { print n + 0 }')"
scenario_check "$([[ "$home_rw" -eq 1 ]] && printf 1 || printf 0)" \
    "the staged HOME is not the single read-write bind at \$HOME (found $home_rw)"
scenario_check "$([[ "$home_subdir_rw" -eq 0 ]] && printf 1 || printf 0)" \
    "a host directory under \$HOME is still mounted read-write ($home_subdir_rw bind(s))"
scenario_check "$([[ "$home_tmpfs" -eq 1 && "$tmp_tmpfs" -eq 1 ]] && printf 1 || printf 0)" \
    "the recipe lost a load-bearing tmpfs (home=$home_tmpfs tmp=$tmp_tmpfs)"
# Every read-only bind must be a file bound onto its own path: a directory
# bind would put back the credentials, global instructions or worktrees the
# staged HOME exists to keep out.
ro_not_file="$(printf '%s\n' "$flat_mounts" | awk -F'\t' '$1 == "--ro-bind" { print $2 }' | while IFS= read -r src; do
    [[ -n "$src" ]] || continue
    [[ -f "$src" ]] || printf '%s ' "$src"
done)"
ro_not_self="$(printf '%s\n' "$flat_mounts" | awk -F'\t' '$1 == "--ro-bind" && $2 != $3 { print $2"->"$3 }' | tr '\n' ' ')"
scenario_check "$([[ -z "$ro_not_file" ]] && printf 1 || printf 0)" \
    "a --ro-bind source is not a regular file: $ro_not_file"
scenario_check "$([[ -z "$ro_not_self" ]] && printf 1 || printf 0)" \
    "a --ro-bind does not land on its own \$HOME-relative path: $ro_not_self"
forbidden_hits="$(printf '%s' "$recipe_mounts" | grep -oE 'worktrees|brain|settings\.json|mcp_config|GEMINI\.md' | wc -l)"
scenario_check "$([[ "$forbidden_hits" -eq 0 ]] && printf 1 || printf 0)" \
    "the recipe still names a credential/instruction surface ($forbidden_hits hit(s))"
bad_creds=""
if [[ "$recipe_creds" != '(none)' ]]; then
    while IFS= read -r cred; do
        [[ -n "$cred" ]] || continue
        [[ -f "$cred" ]] || bad_creds="$bad_creds $cred(not-a-file)"
        [[ "$cred" == "$HOME"/* ]] || bad_creds="$bad_creds $cred(outside-home)"
    done <<< "$(printf '%s' "$recipe_creds" | tr ',' '\n')"
fi
scenario_check "$([[ -z "$bad_creds" ]] && printf 1 || printf 0)" \
    "the staged credential set is not a set of files under \$HOME:$bad_creds"
report 'the plan stages a disposable HOME and binds only files read-only'

begin
# A literal /home/<name> in the module would pin the recipe to one machine, and
# a host whose operator differs would run with an unmasked home. Asserted on the
# source, not on this host's plan, so it fails on any host.
literal_hits="$(grep -Fn '/home/' "$MODULE" | wc -l)"
user_hits="$(grep -Fc 'heyloey' "$MODULE")"
scenario_check "$([[ "$literal_hits" -eq 0 ]] && printf 1 || printf 0)" \
    "the module still carries $literal_hits hardcoded /home/ path(s)"
scenario_check "$([[ "$user_hits" -eq 0 ]] && printf 1 || printf 0)" \
    "the module still names one operator's user ($user_hits occurrence(s))"
# Any host: the recipe follows os.homedir(), so a different HOME moves the
# masked mount with it instead of leaving the real home unmasked.
ALT_HOME="$TMP/alt-home"
mkdir -p "$ALT_HOME"
HOME="$ALT_HOME" bash "$HARNESS_SH" ce-escalation-lite "$TMP/alt-bundle" --work "$TMP/alt-work" --print-plan >"$TMP/alt.plan" 2>&1
check_status "$?" 0
alt_tmpfs="$(mount_rows "$(sed -n 's/^CAPTURE_MOUNTS|//p' "$TMP/alt.plan" | head -1)" | awk -F'\t' -v h="$ALT_HOME" '$1 == "tmpfs" && $2 == h { n++ } END { print n + 0 }')"
alt_creds="$(sed -n 's/^CAPTURE_CREDENTIAL|//p' "$TMP/alt.plan" | head -1)"
scenario_check "$([[ "$alt_tmpfs" -eq 1 ]] && printf 1 || printf 0)" \
    "a different HOME is not the one masked: expected --tmpfs $ALT_HOME"
scenario_check "$([[ "$alt_creds" == '(none)' ]] && printf 1 || printf 0)" \
    "a HOME with no credential still staged one: $alt_creds"
# A root or empty HOME cannot be isolated, and masking nothing while claiming
# confinement is worse than refusing.
HOME=/ bash "$HARNESS_SH" ce-escalation-lite "$TMP/root-bundle" --print-plan >"$TMP/root.plan" 2>&1
check_status "$?" 2
scenario_check "$(grep -qF 'cannot isolate HOME' "$TMP/root.plan" && printf 1 || printf 0)" \
    "a root HOME is not refused with 'cannot isolate HOME'"
report 'the recipe follows os.homedir() and refuses an unisolatable HOME'

printf '== Live bwrap canary (skipped without unprivileged user namespaces) ==\n'
# The recipe is only worth its argv if the kernel lets it run. Ubuntu 24.04's
# apparmor_restrict_unprivileged_userns=1, a locked-down container and macOS all
# refuse the clone, and a canary that cannot start must skip, not fail.
CANARY_BWRAP="$(command -v bwrap 2>/dev/null || true)"
if [[ -n "$CANARY_BWRAP" ]] && "$CANARY_BWRAP" --dev-bind / / --tmpfs /tmp true >/dev/null 2>&1; then
    begin
    LIVE="$TMP/live"
    mkdir -p "$LIVE/work/capture-home" "$LIVE/fixture"
    printf 'fixture-marker\n' > "$LIVE/fixture/marker.txt"
    bash "$HARNESS_SH" ce-escalation-lite "$LIVE/bundle" --work "$LIVE/work" --print-plan >"$LIVE/plan" 2>&1
    check_status "$?" 0
    live_mounts="$(sed -n 's/^CAPTURE_MOUNTS|//p' "$LIVE/plan" | head -1)"
    # Unquoted on purpose: the plan is a space-separated argv, exactly as
    # isolation.txt records it, and the paths this suite passes have no spaces.
    "$CANARY_BWRAP" $live_mounts --bind "$LIVE/fixture" "$LIVE/fixture" --chdir "$LIVE/fixture" \
        bash -c 'set -u
printf "HOME_INODE=%s\n" "$(stat -c "%d:%i" "$HOME")"
printf "ENTRIES=%s\n" "$(ls -A "$HOME" | sort | tr "\n" ",")"
printf "CHECKOUT=%s\n" "$([ -e "$1/init.sh" ] && echo visible || echo unreachable)"
printf "SCENARIO=%s\n" "$([ -r "$1/scripts/tests/eval-scenarios/ce-escalation-lite.md" ] && echo readable || echo unreachable)"
printf "SSH=%s\n" "$([ -e "$HOME/.ssh" ] && echo visible || echo unreachable)"
printf "WORKTREES=%s\n" "$([ -e "$HOME/.gemini/antigravity/worktrees" ] && echo visible || echo unreachable)"
printf "BRAIN=%s\n" "$([ -e "$HOME/.gemini/antigravity/brain" ] && echo visible || echo unreachable)"
printf "GEMINI_SETTINGS=%s\n" "$([ -e "$HOME/.gemini/settings.json" ] && echo visible || echo unreachable)"
printf "TOKEN=%s\n" "$([ -r "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" ] && echo readable || echo absent)"
printf "WRITABLE=%s\n" "$(: > "$HOME/.write-probe" && echo yes || echo no)"
printf "FIXTURE=%s\n" "$(cat "$2/marker.txt" 2>/dev/null || echo missing)"' \
        canary "$REPO_ROOT" "$LIVE/fixture" >"$LIVE/inside.txt" 2>&1
    check_status "$?" 0
    inside() { sed -n "s/^$1=//p" "$LIVE/inside.txt" | head -1; }
    # The inode is the proof: the HOME visible inside is a different directory
    # from the host's, so every host file under it is unreachable, whatever the
    # host happens to keep there. The named paths below are the ones the issue
    # calls out, and stay readable-less even on a host that has them.
    scenario_check "$([[ -n "$(inside HOME_INODE)" && "$(inside HOME_INODE)" != "$(stat -c '%d:%i' "$HOME")" ]] && printf 1 || printf 0)" \
        "the sandbox still shows the host HOME (inode $(inside HOME_INODE))"
    scenario_check "$([[ "$(inside CHECKOUT)" == unreachable ]] && printf 1 || printf 0)" \
        "the host checkout is readable inside the sandbox: $REPO_ROOT"
    scenario_check "$([[ "$(inside SCENARIO)" == unreachable ]] && printf 1 || printf 0)" \
        "the scenario file (the answer key) is readable inside the sandbox"
    scenario_check "$([[ "$(inside WORKTREES)" == unreachable && "$(inside BRAIN)" == unreachable ]] && printf 1 || printf 0)" \
        "Antigravity worktrees or brain are visible inside the sandbox"
    scenario_check "$([[ "$(inside GEMINI_SETTINGS)" == unreachable ]] && printf 1 || printf 0)" \
        "global Antigravity settings are visible inside the sandbox"
    scenario_check "$([[ "$(inside SSH)" == unreachable ]] && printf 1 || printf 0)" \
        "~/.ssh is visible inside the sandbox"
    if [[ "$(sed -n 's/^CAPTURE_CREDENTIAL|//p' "$LIVE/plan" | head -1)" != '(none)' ]]; then
        scenario_check "$([[ "$(inside TOKEN)" == readable ]] && printf 1 || printf 0)" \
            "the narrow OAuth token is not readable inside the sandbox, so agy could not authenticate"
    fi
    scenario_check "$([[ "$(inside WRITABLE)" == yes ]] && printf 1 || printf 0)" \
        "the staged HOME is not writable inside the sandbox"
    scenario_check "$([[ "$(inside FIXTURE)" == fixture-marker ]] && printf 1 || printf 0)" \
        "the fixture bind did not reach the session"
    report 'a live sandbox cannot read the host checkout, worktrees or credentials'
else
    printf 'SKIP: bwrap cannot create unprivileged user namespaces on this host\n'
fi
printf '== Live capture (skipped without agy and bwrap) ==\n'
AGY="$(command -v agy 2>/dev/null || true)"
BWRAP="$(command -v bwrap 2>/dev/null || true)"
if [[ -n "$AGY" && -n "$BWRAP" ]]; then
    begin
    # A live capture spends a model turn, so it is not run here. What is asserted
    # is that the harness reaches the point of invoking the model: the plan
    # resolves and both binaries are found.
    plan="$TMP/live.plan"
    bash "$HARNESS_SH" ce-sufficiency-balanced "$TMP/live-bundle" --print-plan >"$plan" 2>&1
    check_status "$?" 0
    scenario_check "$([[ "$(sed -n 's/^CAPTURE_AGY|//p' "$plan" | head -1)" != '(not found)' ]] && printf 1 || printf 0)" "harness did not resolve agy"
    scenario_check "$([[ "$(sed -n 's/^CAPTURE_BWRAP|//p' "$plan" | head -1)" != '(not found)' ]] && printf 1 || printf 0)" "harness did not resolve bwrap"
    report 'harness resolves agy and bwrap for a live capture'
else
    printf 'SKIP: live capture prerequisites (agy and/or bwrap not available)\n'
fi

printf '\n'
if [[ "$FAIL" -eq 0 ]]; then
    printf 'CAPTURE_HOST_SESSION_TESTS|PASS|%d passed\n' "$PASS"
    exit 0
fi
printf 'CAPTURE_HOST_SESSION_TESTS|FAIL|%d passed, %d failed\n' "$PASS" "$FAIL"
exit 1
