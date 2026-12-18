#!/usr/bin/env bash
# End-to-end regression suite for PromptKit OS CI change classification and
# targeted governance validation (W1.1). Exercises the actual production
# classifier (scripts/classify-ci-changes.sh) together with production
# validators (validate-execution-control.sh, validate-release-manifest.sh).
#
# Run from repository root: bash scripts/tests/run-ci-classification-tests.sh

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CLASSIFIER="$REPO_ROOT/scripts/classify-ci-changes.sh"
EXEC_VALIDATOR="$REPO_ROOT/scripts/validate-execution-control.sh"
MANIFEST_VALIDATOR="$REPO_ROOT/scripts/validate-release-manifest.sh"
RELEASE_RECORDS_VALIDATOR="$REPO_ROOT/scripts/validate-release-records.sh"
VALID_SEED="$REPO_ROOT/scripts/tests/fixtures/execution-control/valid/docs"
MANIFEST_VALID_FIXTURE="$REPO_ROOT/scripts/tests/fixtures/release-manifest/valid"

PASS=0
FAIL=0

pass_case() {
  echo "  PASS: $1"
  PASS=$((PASS + 1))
}

fail_case() {
  echo "  FAIL: $1 ($2)"
  FAIL=$((FAIL + 1))
}

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    pass_case "$label"
  else
    fail_case "$label" "expected '$expected', got '$actual'"
  fi
}

assert_exit() {
  local label="$1" expected="$2" actual="$3" out="${4:-}"
  if [ "$expected" -eq "$actual" ]; then
    pass_case "$label"
  else
    fail_case "$label" "expected exit $expected, got $actual :: $out"
  fi
}

get_kv() {
  local payload="$1" key="$2"
  printf '%s\n' "$payload" | sed -n "s/^${key}=//p" | head -n 1 | tr -d '\r'
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

init_seeded_repo() {
  local dir="$1"
  mkdir -p "$dir/scripts" "$dir/docs/tasks" "$dir/docs/releases"
  cp "$REPO_ROOT/scripts/validate-authorization-evidence.sh" "$dir/scripts/"
  cp "$REPO_ROOT/scripts/validate-authorization-evidence.ps1" "$dir/scripts/"
  cp -R "$VALID_SEED"/. "$dir/docs/"
  printf '# Repo README\n' > "$dir/README.md"
  printf '# Historical Release\n' > "$dir/docs/releases/2026-09-10-v1.1.0-evaluation.md"
  printf '# Eval Scenario\n' > "$dir/scripts/placeholder.txt"
  (
    cd "$dir" &&
    git init -q . &&
    git config user.email test@example.com &&
    git config user.name TestUser &&
    git add -A &&
    git commit -q -m "chore: seed baseline" &&
    git rev-parse HEAD
  )
}

run_classifier() {
  local repo="$1" event="$2" base="$3" head="$4"
  bash "$CLASSIFIER" --root "$repo" --event "$event" --base "$base" --head "$head" 2>&1
}

echo "=== CI Change-Classification & Targeted Validation Tests (Bash) ==="

# 1. Ordinary README.md edit -> lightweight docs lane (no gov_* flags)
R1="$WORK/readme-only"
b1=$(init_seeded_repo "$R1")
printf '\nDocs tweak.\n' >> "$R1/README.md"
h1=$(cd "$R1" && git add README.md && git commit -q -m "docs: update readme" && git rev-parse HEAD)
out1=$(run_classifier "$R1" pull_request "$b1" "$h1"); rc1=$?
assert_exit "1. Ordinary README edit classifier exit 0" 0 "$rc1" "$out1"
assert_eq "1. README edit stays on lane=docs" "docs" "$(get_kv "$out1" lane)"
assert_eq "1. README edit keeps gov_exec_control=false" "false" "$(get_kv "$out1" gov_exec_control)"
assert_eq "1. README edit keeps gov_state=false" "false" "$(get_kv "$out1" gov_state)"
assert_eq "1. README edit keeps gov_release_manifest=false" "false" "$(get_kv "$out1" gov_release_manifest)"
assert_eq "1. README edit without manifest keeps release_manifest_present=false" "false" "$(get_kv "$out1" release_manifest_present)"

# 2. Valid Task Record -> lane=docs + gov_exec_control=true, validator PASSES
R2="$WORK/valid-task"
b2=$(init_seeded_repo "$R2")
sed 's/completed/completed/' "$R2/docs/tasks/TASK-2026-09-08-validator.md" > "$R2/docs/tasks/TASK-2026-09-08-validator.md.tmp"
printf '\n<!-- benign note -->\n' >> "$R2/docs/tasks/TASK-2026-09-08-validator.md.tmp"
mv "$R2/docs/tasks/TASK-2026-09-08-validator.md.tmp" "$R2/docs/tasks/TASK-2026-09-08-validator.md"
h2=$(cd "$R2" && git add docs/tasks/TASK-2026-09-08-validator.md && git commit -q -m "docs(tasks): note valid record" && git rev-parse HEAD)
out2=$(run_classifier "$R2" pull_request "$b2" "$h2"); rc2=$?
assert_exit "2. Valid Task Record classifier exit 0" 0 "$rc2" "$out2"
assert_eq "2. Valid Task Record stays lane=docs" "docs" "$(get_kv "$out2" lane)"
assert_eq "2. Valid Task Record triggers gov_exec_control=true" "true" "$(get_kv "$out2" gov_exec_control)"
auth2=$(get_kv "$out2" auth_baseline)
vout2=$(bash "$EXEC_VALIDATOR" --root "$R2" --strict --authorization-baseline "$auth2" 2>&1); vrc2=$?
assert_exit "2. Valid Task Record targeted validator passes" 0 "$vrc2" "$vout2"

# 3. Invalid Task Record -> gov_exec_control=true, targeted validator FAILS
R3="$WORK/invalid-task"
b3=$(init_seeded_repo "$R3")
cat > "$R3/docs/tasks/TASK-2026-12-19-bad.md" <<'EOF'
# Task Record: Missing Fields
<a id="TASK-2026-12-19-bad"></a>
## Identity
- **Record Type**: `Task Record`
- **Task ID**: `TASK-2026-12-19-bad`
- **Execution State**: `completed`
EOF
h3=$(cd "$R3" && git add docs/tasks/TASK-2026-12-19-bad.md && git commit -q -m "docs(tasks): broken record" && git rev-parse HEAD)
out3=$(run_classifier "$R3" pull_request "$b3" "$h3"); rc3=$?
assert_exit "3. Invalid Task Record classifier exit 0" 0 "$rc3" "$out3"
assert_eq "3. Invalid Task Record triggers gov_exec_control=true" "true" "$(get_kv "$out3" gov_exec_control)"
vout3=$(bash "$EXEC_VALIDATOR" --root "$R3" --strict --authorization-baseline "$(get_kv "$out3" auth_baseline)" 2>&1); vrc3=$?
assert_exit "3. Invalid Task Record rejected by targeted validator (exit 1)" 1 "$vrc3" "$vout3"

# 4. Missing authorization evidence -> gov_exec_control=true, targeted validator FAILS
R4="$WORK/missing-authz"
b4=$(init_seeded_repo "$R4")
printf '%s\n' '- Commit Evidence Entry: `abcdef1` | Verification Evidence: `ok` | Authorization Source: `PR review`' >> "$R4/docs/tasks/TASK-2026-09-08-validator.md"
h4=$(cd "$R4" && git add docs/tasks/TASK-2026-09-08-validator.md && git commit -q -m "docs(tasks): missing authz id" && git rev-parse HEAD)
out4=$(run_classifier "$R4" pull_request "$b4" "$h4"); rc4=$?
assert_exit "4. Missing authz classifier exit 0" 0 "$rc4" "$out4"
assert_eq "4. Missing authz triggers gov_exec_control=true" "true" "$(get_kv "$out4" gov_exec_control)"
vout4=$(bash "$EXEC_VALIDATOR" --root "$R4" --strict --authorization-baseline "$(get_kv "$out4" auth_baseline)" 2>&1); vrc4=$?
assert_exit "4. Missing authorization evidence rejected (exit 1)" 1 "$vrc4" "$vout4"

# 5. Invalid release manifest JSON -> gov_release_manifest=true, validator FAILS
R5="$WORK/invalid-manifest"
b5=$(init_seeded_repo "$R5")
printf '{"schema_version": "2", "version": "not-semver"}\n' > "$R5/docs/releases/v9.9.9.json"
h5=$(cd "$R5" && git add docs/releases/v9.9.9.json && git commit -q -m "docs(releases): bad json manifest" && git rev-parse HEAD)
out5=$(run_classifier "$R5" pull_request "$b5" "$h5"); rc5=$?
assert_exit "5. Invalid manifest classifier exit 0" 0 "$rc5" "$out5"
assert_eq "5. Invalid manifest stays lane=docs" "docs" "$(get_kv "$out5" lane)"
assert_eq "5. Invalid manifest sets gov_release_manifest=true" "true" "$(get_kv "$out5" gov_release_manifest)"
assert_eq "5. Invalid manifest sets release_manifest_present=true" "true" "$(get_kv "$out5" release_manifest_present)"
if bash "$MANIFEST_VALIDATOR" --root "$R5" >/dev/null 2>&1; then
  fail_case "5. Invalid release manifest rejected" "validator unexpectedly exited 0"
else
  pass_case "5. Invalid release manifest rejected by validator"
fi

# 6. Historical/markdown release doc edit preserves compatibility (gov_release_manifest=false)
R6="$WORK/release-md"
b6=$(init_seeded_repo "$R6")
printf '\nNote.\n' >> "$R6/docs/releases/2026-09-10-v1.1.0-evaluation.md"
h6=$(cd "$R6" && git add docs/releases/2026-09-10-v1.1.0-evaluation.md && git commit -q -m "docs(releases): md edit" && git rev-parse HEAD)
out6=$(run_classifier "$R6" pull_request "$b6" "$h6"); rc6=$?
assert_exit "6. Release md classifier exit 0" 0 "$rc6" "$out6"
assert_eq "6. Release md keeps gov_release_manifest=false" "false" "$(get_kv "$out6" gov_release_manifest)"

# 7. Invalid STATE projection -> gov_exec_control=true, gov_state=true, validator FAILS
R7="$WORK/invalid-state"
b7=$(init_seeded_repo "$R7")
sed 's/- \*\*Execution State\*\*: `completed`/- **Execution State**: `in_progress`/' "$R7/docs/STATE.md" > "$R7/docs/STATE.md.tmp"
mv "$R7/docs/STATE.md.tmp" "$R7/docs/STATE.md"
h7=$(cd "$R7" && git add docs/STATE.md && git commit -q -m "docs(state): corrupt pointer" && git rev-parse HEAD)
out7=$(run_classifier "$R7" pull_request "$b7" "$h7"); rc7=$?
assert_exit "7. Invalid STATE classifier exit 0" 0 "$rc7" "$out7"
assert_eq "7. Invalid STATE sets gov_exec_control=true" "true" "$(get_kv "$out7" gov_exec_control)"
assert_eq "7. Invalid STATE sets gov_state=true" "true" "$(get_kv "$out7" gov_state)"
vout7=$(bash "$EXEC_VALIDATOR" --root "$R7" --strict 2>&1); vrc7=$?
assert_exit "7. Invalid STATE rejected by targeted validator (exit 1)" 1 "$vrc7" "$vout7"

# 8. Task Record + README together -> lane=docs + gov_exec_control=true
R8="$WORK/task-plus-readme"
b8=$(init_seeded_repo "$R8")
printf '\nNote.\n' >> "$R8/README.md"
printf '\n<!-- edit -->\n' >> "$R8/docs/tasks/TASK-2026-09-08-validator.md"
h8=$(cd "$R8" && git add -A && git commit -q -m "docs: task + readme" && git rev-parse HEAD)
out8=$(run_classifier "$R8" pull_request "$b8" "$h8")
assert_eq "8. Task + README keeps lane=docs" "docs" "$(get_kv "$out8" lane)"
assert_eq "8. Task + README sets gov_exec_control=true" "true" "$(get_kv "$out8" gov_exec_control)"

# 9. Task Record + runtime script together -> lane=full + gov_exec_control=true
R9="$WORK/task-plus-code"
b9=$(init_seeded_repo "$R9")
printf '\n<!-- edit -->\n' >> "$R9/docs/tasks/TASK-2026-09-08-validator.md"
printf '# runtime\n' > "$R9/scripts/placeholder.txt"
h9=$(cd "$R9" && git add -A && git commit -q -m "feat: task + code" && git rev-parse HEAD)
out9=$(run_classifier "$R9" pull_request "$b9" "$h9")
assert_eq "9. Task + code triggers lane=full" "full" "$(get_kv "$out9" lane)"
assert_eq "9. Task + code retains gov_exec_control=true" "true" "$(get_kv "$out9" gov_exec_control)"

# 10. Renamed or deleted governance files trigger their gates cleanly
R10="$WORK/rename-delete"
b10=$(init_seeded_repo "$R10")
(cd "$R10" && git mv docs/tasks/TASK-2026-09-08-validator.md docs/tasks/TASK-2026-09-08-renamed.md && git commit -q -m "docs(tasks): rename")
h10=$(cd "$R10" && git rev-parse HEAD)
out10=$(run_classifier "$R10" pull_request "$b10" "$h10")
assert_eq "10. Renamed Task Record triggers gov_exec_control=true" "true" "$(get_kv "$out10" gov_exec_control)"
assert_eq "10. Renamed Task Record keeps lane=docs" "docs" "$(get_kv "$out10" lane)"

R10d="$WORK/delete-manifest"
b10d=$(init_seeded_repo "$R10d")
printf '{"schema_version": "2"}\n' > "$R10d/docs/releases/old.json"
b10d2=$(cd "$R10d" && git add docs/releases/old.json && git commit -q -m "add json" && git rev-parse HEAD)
h10d=$(cd "$R10d" && git rm -q docs/releases/old.json && git commit -q -m "remove json" && git rev-parse HEAD)
out10d=$(run_classifier "$R10d" pull_request "$b10d2" "$h10d")
assert_eq "10b. Deleted release json sets gov_release_manifest=true" "true" "$(get_kv "$out10d" gov_release_manifest)"
assert_eq "10b. Deleted release json reports release_manifest_present=false" "false" "$(get_kv "$out10d" release_manifest_present)"

# 11. scripts/tests/fixtures/*.md, eval-scenarios/*.md, and PROMPTKIT.md trigger lane=full
R11="$WORK/fixture-md"
b11=$(init_seeded_repo "$R11")
mkdir -p "$R11/scripts/tests/eval-scenarios"
printf '# Eval\n' > "$R11/scripts/tests/eval-scenarios/sample.md"
h11=$(cd "$R11" && git add -A && git commit -q -m "test: eval scenario md" && git rev-parse HEAD)
out11=$(run_classifier "$R11" pull_request "$b11" "$h11")
assert_eq "11. eval-scenarios md triggers lane=full" "full" "$(get_kv "$out11" lane)"

R11p="$WORK/promptkit-md"
b11p=$(init_seeded_repo "$R11p")
printf 'profile: lite\n' > "$R11p/PROMPTKIT.md"
h11p=$(cd "$R11p" && git add PROMPTKIT.md && git commit -q -m "docs: promptkit md" && git rev-parse HEAD)
out11p=$(run_classifier "$R11p" pull_request "$b11p" "$h11p")
assert_eq "11b. PROMPTKIT.md triggers lane=full" "full" "$(get_kv "$out11p" lane)"

# 12. Events & unavailable baselines: push, zero-before push, schedule, workflow_dispatch, missing base
out_push=$(run_classifier "$R2" push "$b2" "$h2"); rc_push=$?
assert_exit "12a. push with valid before SHA exits 0" 0 "$rc_push" "$out_push"
assert_eq "12a. push uses before SHA as auth_baseline (never empty)" "$b2" "$(get_kv "$out_push" auth_baseline)"
assert_eq "12a. push preserves gov_exec_control=true" "true" "$(get_kv "$out_push" gov_exec_control)"

zero="0000000000000000000000000000000000000000"
out_zpush=$(run_classifier "$R2" push "$zero" "$h2"); rc_zpush=$?
assert_exit "12b. push with zero before SHA conservatively succeeds" 0 "$rc_zpush" "$out_zpush"
assert_eq "12b. zero push defaults to lane=full" "full" "$(get_kv "$out_zpush" lane)"
assert_eq "12b. zero push uses parent HEAD~1 baseline" "$b2" "$(get_kv "$out_zpush" auth_baseline)"

out_sched=$(run_classifier "$R2" schedule "" "$h2"); rc_sched=$?
assert_exit "12c. schedule exits 0" 0 "$rc_sched" "$out_sched"
assert_eq "12c. schedule sets lane=full + all gov=true" "full/true/true/true" "$(get_kv "$out_sched" lane)/$(get_kv "$out_sched" gov_exec_control)/$(get_kv "$out_sched" gov_state)/$(get_kv "$out_sched" gov_release_manifest)"

out_disp=$(run_classifier "$R1" workflow_dispatch "" "$b1"); rc_disp=$?
assert_exit "12d. workflow_dispatch on single-commit repo exits 0" 0 "$rc_disp" "$out_disp"
assert_eq "12d. workflow_dispatch single-commit auth_baseline is empty fallback" "" "$(get_kv "$out_disp" auth_baseline)"
assert_eq "12d. workflow_dispatch baseline_mode=fallback" "fallback" "$(get_kv "$out_disp" baseline_mode)"

out_badbase=$(run_classifier "$R2" pull_request "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef" "$h2"); rc_badbase=$?
assert_exit "12e. unresolvable non-zero pull_request base fails closed (exit 2)" 2 "$rc_badbase" "$out_badbase"

out_emptypr=$(run_classifier "$R2" pull_request "" "$h2"); rc_emptypr=$?
assert_exit "12f. missing pull_request base fails closed (exit 2)" 2 "$rc_emptypr" "$out_emptypr"

# 13. Structural CI workflow wiring + behavioral execution of fail-closed gate assertions
CI_YML="$REPO_ROOT/.github/workflows/ci.yml"
extract_job_step() {
  local job="$1" step_id="$2" mode="$3"
  awk -v target_job="$job" -v target_id="$step_id" -v mode="$mode" '
    BEGIN { in_job=0; in_step=0; found=0; in_run=0; run_indent=-1 }
    { sub(/\r$/, "") }
    /^  [a-zA-Z0-9_-]+:/ {
      if (in_job && $1 != target_job ":") { in_job=0; in_step=0; in_run=0 }
      if ($1 == target_job ":") { in_job=1 }
      next
    }
    !in_job { next }
    /^      - / {
      if (found) exit 0
      in_step=1; cur_if=""; in_run=0
    }
    in_step && /^        id:/ {
      val=$0; sub(/^        id:[[:space:]]*/, "", val); gsub(/[[:space:]]+$/, "", val)
      if (val == target_id) found=1
    }
    in_step && /^        if:/ {
      val=$0; sub(/^        if:[[:space:]]*/, "", val)
      cur_if=val
    }
    found && mode == "if" && cur_if != "" { print cur_if; exit 0 }
    in_step && /^        run:[[:space:]]*\|/ {
      if (found && mode == "run") { in_run=1; run_indent=-1 }
      next
    }
    in_step && /^        run:[[:space:]]*[^|]/ {
      if (found && mode == "run") {
        val=$0; sub(/^        run:[[:space:]]*/, "", val)
        print val; exit 0
      }
      next
    }
    found && in_run && mode == "run" {
      if ($0 ~ /^[[:space:]]*$/) { print ""; next }
      match($0, /^[ ]*/)
      ind = RLENGTH
      if (ind < 10) exit 0
      if (run_indent < 0) run_indent = ind
      print substr($0, run_indent + 1)
    }
  ' "$CI_YML"
}

extract_named_step_run() {
  local job="$1" step_name="$2"
  awk -v target_job="$job" -v target_name="$step_name" '
    BEGIN { in_job=0; in_step=0; found=0; in_run=0; run_indent=-1 }
    { sub(/\r$/, "") }
    /^  [a-zA-Z0-9_-]+:/ {
      if (in_job && $1 != target_job ":") { in_job=0; in_step=0; in_run=0 }
      if ($1 == target_job ":") { in_job=1 }
      next
    }
    !in_job { next }
    /^      - / {
      if (found) exit 0
      in_step=1; in_run=0
      line=$0; sub(/^      - name:[[:space:]]*/, "", line)
      if (line == target_name) found=1
      next
    }
    found && /^        name:/ {
      line=$0; sub(/^        name:[[:space:]]*/, "", line)
      if (line != target_name) found=0
      next
    }
    found && /^        run:[[:space:]]*\|/ { in_run=1; run_indent=-1; next }
    found && in_run {
      if ($0 ~ /^[[:space:]]*$/) { print ""; next }
      match($0, /^[ ]*/)
      ind = RLENGTH
      if (ind < 10) exit 0
      if (run_indent < 0) run_indent = ind
      print substr($0, run_indent + 1)
    }
  ' "$CI_YML"
}

linux_live_if="$(extract_job_step linux-docs live_manifest if)"
linux_live_run="$(extract_job_step linux-docs live_manifest run)"
win_live_if="$(extract_job_step windows-docs live_manifest if)"
win_live_run="$(extract_job_step windows-docs live_manifest run)"
linux_gov_if="$(extract_job_step linux-docs gov_manifest if)"
linux_gov_run="$(extract_job_step linux-docs gov_manifest run)"
win_gov_if="$(extract_job_step windows-docs gov_manifest if)"
win_gov_run="$(extract_job_step windows-docs gov_manifest run)"

assert_eq "13a. linux-docs live_manifest runs unconditionally when release_manifest_present=true" "needs.changes.outputs.release_manifest_present == 'true'" "$linux_live_if"
assert_eq "13a. windows-docs live_manifest runs unconditionally when release_manifest_present=true" "needs.changes.outputs.release_manifest_present == 'true'" "$win_live_if"
if printf '%s' "$linux_live_run" | grep -q 'validate-release-manifest\.sh' && printf '%s' "$win_live_run" | grep -q 'validate-release-manifest\.ps1'; then
  pass_case "13a. both live_manifest steps invoke production validate-release-manifest"
else
  fail_case "13a. live_manifest command" "missing validate-release-manifest invocation"
fi
assert_eq "13a. linux-docs gov_manifest keeps docs/push fixture condition" "(needs.changes.outputs.lane == 'docs' || github.event_name == 'push') && needs.changes.outputs.gov_release_manifest == 'true'" "$linux_gov_if"
assert_eq "13a. windows-docs gov_manifest keeps docs/push fixture condition" "(needs.changes.outputs.lane == 'docs' || github.event_name == 'push') && needs.changes.outputs.gov_release_manifest == 'true'" "$win_gov_if"
if printf '%s' "$linux_gov_run" | grep -q 'run-release-manifest-tests\.sh' && ! printf '%s' "$linux_gov_run" | grep -q 'validate-release-manifest' \
   && printf '%s' "$win_gov_run" | grep -q 'run-release-manifest-tests\.ps1' && ! printf '%s' "$win_gov_run" | grep -q 'validate-release-manifest'; then
  pass_case "13a. both gov_manifest steps run fixtures cleanly without duplicating live validation"
else
  fail_case "13a. gov_manifest separation" "fixture step missing run-release-manifest-tests or still runs live validator"
fi
if grep -q 'Authorization fallback mode active' "$CI_YML" && grep -q 'Execution-control check running with parent fallback' "$CI_YML"; then
  pass_case "13a. ci.yml emits explicit fallback CI notices"
else
  fail_case "13a. ci.yml fallback notices" "missing expected ::notice:: log lines"
fi

bash_assert_script="$WORK/ci-bash-assert.sh"
extract_named_step_run linux-docs "Assert Required Targeted Governance Gates Executed (Bash)" > "$bash_assert_script"
run_ci_assert_script() {
  env -i PATH="$PATH" \
    LANE="$1" EVENT_NAME="$2" GOV_EXEC="$3" GOV_STATE="$4" GOV_MANIFEST="$5" MANIFEST_PRESENT="$6" \
    BASELINE_MODE="$7" AUTH_BASELINE="$8" OUT_EXEC="$9" OUT_STATE="${10}" OUT_MANIFEST="${11}" OUT_LIVE_MANIFEST="${12}" \
    bash "$bash_assert_script" >/dev/null 2>&1
}
run_ci_assert_script full pull_request false false true "" exact abc123 skipped skipped skipped skipped
assert_exit "13b. ci.yml assert fails closed when MANIFEST_PRESENT is empty" 1 "$?"
run_ci_assert_script full pull_request false false true true exact abc123 skipped skipped skipped skipped
assert_exit "13c. ci.yml assert fails closed when MANIFEST_PRESENT=true and live_manifest skipped on lane=full" 1 "$?"
run_ci_assert_script docs pull_request true false false false exact "" success skipped skipped skipped
assert_exit "13d. ci.yml assert fails closed when BASELINE_MODE=exact with empty AUTH_BASELINE" 1 "$?"
run_ci_assert_script "" pull_request false false false false fallback "" skipped skipped skipped skipped
assert_exit "13e. ci.yml assert fails closed when LANE is missing" 1 "$?"
run_ci_assert_script full schedule true true true false fallback "" skipped skipped skipped skipped
assert_exit "13f. ci.yml assert allows legitimate structural-only fallback when manifest absent" 0 "$?"
run_ci_assert_script full pull_request false false true true exact abc123 skipped skipped skipped success
assert_exit "13g. ci.yml assert passes when lane=full live_manifest succeeded" 0 "$?"

init_manifest_fixture_repo() {
  local dir="$1"
  mkdir -p "$dir"
  cp -R "$MANIFEST_VALID_FIXTURE"/. "$dir/"
  (
    cd "$dir" &&
    git init -q . &&
    git config user.email test@example.com &&
    git config user.name TestUser &&
    git add -A &&
    git commit -q -m "chore: seed valid manifest fixture" &&
    git rev-parse HEAD
  )
}

# 14. Mixed runtime code + invalid release manifest (lane=full) + schedule/workflow_dispatch
R14="$WORK/mixed-code-invalid-manifest"
b14=$(init_seeded_repo "$R14")
printf '#!/usr/bin/env bash\necho ok\n' > "$R14/scripts/example.sh"
printf '{"schema_version": "2", "version": "not-semver"}\n' > "$R14/docs/releases/9.9.9.json"
h14=$(cd "$R14" && git add -A && git commit -q -m "feat: code + invalid manifest" && git rev-parse HEAD)
out14=$(run_classifier "$R14" pull_request "$b14" "$h14"); rc14=$?
assert_exit "14a. Mixed PR classifier exit 0" 0 "$rc14" "$out14"
assert_eq "14a. Mixed PR routes to lane=full" "full" "$(get_kv "$out14" lane)"
assert_eq "14a. Mixed PR sets gov_release_manifest=true" "true" "$(get_kv "$out14" gov_release_manifest)"
assert_eq "14a. Mixed PR sets release_manifest_present=true" "true" "$(get_kv "$out14" release_manifest_present)"
if bash "$MANIFEST_VALIDATOR" --root "$R14" >/dev/null 2>&1; then
  fail_case "14a. Mixed PR invalid manifest rejected" "validator unexpectedly exited 0"
else
  pass_case "14a. Mixed PR invalid manifest rejected by live validator"
fi

out14s=$(run_classifier "$R14" schedule "" "$h14"); rc14s=$?
assert_exit "14b. schedule with manifest classifier exit 0" 0 "$rc14s" "$out14s"
assert_eq "14b. schedule with manifest sets release_manifest_present=true" "true" "$(get_kv "$out14s" release_manifest_present)"
assert_eq "14b. schedule sets baseline_mode=fallback" "fallback" "$(get_kv "$out14s" baseline_mode)"

out14d=$(run_classifier "$R14" workflow_dispatch "" "$h14"); rc14d=$?
assert_exit "14c. workflow_dispatch with manifest classifier exit 0" 0 "$rc14d" "$out14d"
assert_eq "14c. workflow_dispatch with manifest sets release_manifest_present=true" "true" "$(get_kv "$out14d" release_manifest_present)"
assert_eq "14c. workflow_dispatch sets baseline_mode=fallback" "fallback" "$(get_kv "$out14d" baseline_mode)"

# 15. README.md-only status-owner drift with existing valid manifest triggers live_manifest and fails
R15="$WORK/readme-owner-drift"
b15=$(init_manifest_fixture_repo "$R15")
assert_exit "15. Baseline manifest fixture valid (exit 0)" 0 "$(bash "$MANIFEST_VALIDATOR" --root "$R15" >/dev/null 2>&1; echo $?)"
sed 's/^status: published/status: candidate/' "$R15/README.md" > "$R15/README.md.tmp"
mv "$R15/README.md.tmp" "$R15/README.md"
h15=$(cd "$R15" && git add README.md && git commit -q -m "docs: drift readme release status" && git rev-parse HEAD)
out15=$(run_classifier "$R15" pull_request "$b15" "$h15"); rc15=$?
assert_exit "15. README status-owner drift classifier exit 0" 0 "$rc15" "$out15"
assert_eq "15. README status-owner drift stays on lane=docs" "docs" "$(get_kv "$out15" lane)"
assert_eq "15. README status-owner drift sets gov_release_manifest=false" "false" "$(get_kv "$out15" gov_release_manifest)"
assert_eq "15. README status-owner drift sets release_manifest_present=true" "true" "$(get_kv "$out15" release_manifest_present)"
vout15=$(bash "$MANIFEST_VALIDATOR" --root "$R15" 2>&1); vrc15=$?
assert_exit "15. README status-owner drift caught by live validator (exit 1)" 1 "$vrc15" "$vout15"

# 16. Multiple manifests -> release_manifest_present=true and live validator fails closed (exit 2)
R16="$WORK/multi-manifest"
b16=$(init_manifest_fixture_repo "$R16")
cp "$R16/docs/releases/1.2.3.json" "$R16/docs/releases/9.9.9.json"
h16=$(cd "$R16" && git add docs/releases/9.9.9.json && git commit -q -m "docs(releases): second manifest" && git rev-parse HEAD)
out16=$(run_classifier "$R16" pull_request "$b16" "$h16")
assert_eq "16. Multiple manifests set release_manifest_present=true" "true" "$(get_kv "$out16" release_manifest_present)"
vout16=$(bash "$MANIFEST_VALIDATOR" --root "$R16" 2>&1); vrc16=$?
assert_exit "16. Multiple manifests fail closed (exit 2)" 2 "$vrc16" "$vout16"

# 17. Deleted final manifest sets gov_release_manifest=true, release_manifest_present=false; historical Markdown intact
R17="$WORK/deleted-final-manifest"
b17=$(init_manifest_fixture_repo "$R17")
h17=$(cd "$R17" && git rm -q docs/releases/1.2.3.json && git commit -q -m "docs(releases): remove optional json manifest" && git rev-parse HEAD)
out17=$(run_classifier "$R17" pull_request "$b17" "$h17")
assert_eq "17. Deleted final manifest sets gov_release_manifest=true" "true" "$(get_kv "$out17" gov_release_manifest)"
assert_eq "17. Deleted final manifest sets release_manifest_present=false" "false" "$(get_kv "$out17" release_manifest_present)"
vout17=$(bash "$MANIFEST_VALIDATOR" --root "$R17" 2>&1); vrc17=$?
assert_exit "17. Direct manifest validator on 0 manifests fails closed (exit 2)" 2 "$vrc17" "$vout17"
mdout17=$(bash "$RELEASE_RECORDS_VALIDATOR" --root "$REPO_ROOT/scripts/tests/fixtures/release-records/valid" --strict 2>&1); mdrc17=$?
assert_exit "17. Historical Markdown release records remain valid (exit 0)" 0 "$mdrc17" "$mdout17"

# 18. Renamed manifest filename mismatch caught by live validator (exit 1)
R18="$WORK/renamed-manifest"
b18=$(init_manifest_fixture_repo "$R18")
h18=$(cd "$R18" && git mv docs/releases/1.2.3.json docs/releases/2.0.0.json && git commit -q -m "docs(releases): rename without version bump" && git rev-parse HEAD)
out18=$(run_classifier "$R18" pull_request "$b18" "$h18")
assert_eq "18. Renamed manifest sets gov_release_manifest=true" "true" "$(get_kv "$out18" gov_release_manifest)"
assert_eq "18. Renamed manifest sets release_manifest_present=true" "true" "$(get_kv "$out18" release_manifest_present)"
vout18=$(bash "$MANIFEST_VALIDATOR" --root "$R18" 2>&1); vrc18=$?
assert_exit "18. Renamed manifest filename mismatch caught (exit 1)" 1 "$vrc18" "$vout18"

# 19. Malformed existing manifest cannot be mistaken for an absent manifest
R19="$WORK/malformed-not-absent"
b19=$(init_manifest_fixture_repo "$R19")
printf '{"bad":\n' > "$R19/docs/releases/1.2.3.json"
h19=$(cd "$R19" && git add docs/releases/1.2.3.json && git commit -q -m "docs(releases): truncate json" && git rev-parse HEAD)
out19=$(run_classifier "$R19" pull_request "$b19" "$h19")
assert_eq "19. Malformed manifest still reports release_manifest_present=true" "true" "$(get_kv "$out19" release_manifest_present)"
vout19=$(bash "$MANIFEST_VALIDATOR" --root "$R19" 2>&1); vrc19=$?
assert_exit "19. Malformed manifest rejected by validator (exit 2)" 2 "$vrc19" "$vout19"

# 20. Git-quoted Unicode, spaces, single-quote, and renamed paths across pull_request and push
R20="$WORK/unicode-quoted-paths"
b20=$(init_seeded_repo "$R20")
git -C "$R20" config core.quotePath true
printf '# broken unicode task\n' > "$R20/docs/tasks/TASK-2026-12-19-café.md"
h20a=$(cd "$R20" && git add "docs/tasks/TASK-2026-12-19-café.md" && git commit -q -m "docs(tasks): unicode pr" && git rev-parse HEAD)
out20a=$(run_classifier "$R20" pull_request "$b20" "$h20a"); rc20a=$?
assert_exit "20a. Unicode Task Record pull_request exits 0" 0 "$rc20a" "$out20a"
assert_eq "20a. Unicode Task Record pull_request lane=docs" "docs" "$(get_kv "$out20a" lane)"
assert_eq "20a. Unicode Task Record pull_request gov_exec_control=true" "true" "$(get_kv "$out20a" gov_exec_control)"
vout20a=$(bash "$EXEC_VALIDATOR" --root "$R20" --strict --authorization-baseline "$(get_kv "$out20a" auth_baseline)" 2>&1); vrc20a=$?
assert_exit "20a. Unicode malformed Task Record rejected by validator (exit 1)" 1 "$vrc20a" "$vout20a"

printf '# broken unicode spaces task\n' > "$R20/docs/tasks/TASK-2026-12-19-café with spaces.md"
h20b=$(cd "$R20" && git add "docs/tasks/TASK-2026-12-19-café with spaces.md" && git commit -q -m "docs(tasks): unicode spaces push" && git rev-parse HEAD)
out20b=$(run_classifier "$R20" push "$h20a" "$h20b"); rc20b=$?
assert_exit "20b. Unicode+spaces Task Record push exits 0" 0 "$rc20b" "$out20b"
assert_eq "20b. Unicode+spaces Task Record push lane=docs" "docs" "$(get_kv "$out20b" lane)"
assert_eq "20b. Unicode+spaces Task Record push gov_exec_control=true" "true" "$(get_kv "$out20b" gov_exec_control)"
assert_eq "20b. Unicode+spaces Task Record push baseline_mode=exact" "exact" "$(get_kv "$out20b" baseline_mode)"

printf '# mixed quoted unicode\n' > "$R20/docs/tasks/TASK-2026-12-19-'quoted' café.md"
printf 'echo hi\n' > "$R20/scripts/helper.sh"
h20c=$(cd "$R20" && git add -A && git commit -q -m "feat: mixed unicode+code push" && git rev-parse HEAD)
out20c=$(run_classifier "$R20" push "$h20b" "$h20c"); rc20c=$?
assert_exit "20c. Mixed quoted+Unicode+code push exits 0" 0 "$rc20c" "$out20c"
assert_eq "20c. Mixed quoted+Unicode+code push lane=full" "full" "$(get_kv "$out20c" lane)"
assert_eq "20c. Mixed quoted+Unicode+code push gov_exec_control=true" "true" "$(get_kv "$out20c" gov_exec_control)"

h20d=$(cd "$R20" && git mv "docs/tasks/TASK-2026-12-19-café.md" "docs/tasks/TASK-2026-12-19-café-v2.md" && git commit -q -m "docs(tasks): rename unicode push" && git rev-parse HEAD)
out20d=$(run_classifier "$R20" push "$h20c" "$h20d"); rc20d=$?
assert_exit "20d. Renamed Unicode Task Record push exits 0" 0 "$rc20d" "$out20d"
assert_eq "20d. Renamed Unicode Task Record push lane=docs" "docs" "$(get_kv "$out20d" lane)"
assert_eq "20d. Renamed Unicode Task Record push gov_exec_control=true" "true" "$(get_kv "$out20d" gov_exec_control)"

# 21. P3 parity: nested benchmark JSON, top-level benchmark JSON, benchmarks/runs, uppercase extension
R21="$WORK/parity-paths"
b21=$(init_seeded_repo "$R21")
mkdir -p "$R21/benchmarks/nest" "$R21/benchmarks/runs/run1"
printf '{"x": 1}\n' > "$R21/benchmarks/nest/x.json"
h21a=$(cd "$R21" && git add -A && git commit -q -m "bench: nested json" && git rev-parse HEAD)
out21a=$(run_classifier "$R21" pull_request "$b21" "$h21a")
assert_eq "21a. Nested benchmarks/nest/x.json routes to lane=full" "full" "$(get_kv "$out21a" lane)"

printf '{"m": 1}\n' > "$R21/benchmarks/metrics.json"
h21b=$(cd "$R21" && git add -A && git commit -q -m "bench: top-level json" && git rev-parse HEAD)
out21b=$(run_classifier "$R21" pull_request "$h21a" "$h21b")
assert_eq "21b. Top-level benchmarks/metrics.json stays lane=docs" "docs" "$(get_kv "$out21b" lane)"

printf '{"r": 1}\n' > "$R21/benchmarks/runs/run1/data.json"
h21c=$(cd "$R21" && git add -A && git commit -q -m "bench: runs subdir json" && git rev-parse HEAD)
out21c=$(run_classifier "$R21" pull_request "$h21b" "$h21c")
assert_eq "21c. benchmarks/runs/run1/data.json stays lane=docs" "docs" "$(get_kv "$out21c" lane)"

printf '# Case test\n' > "$R21/NOTES.MD"
h21d=$(cd "$R21" && git add -A && git commit -q -m "docs: uppercase extension" && git rev-parse HEAD)
out21d=$(run_classifier "$R21" pull_request "$h21c" "$h21d")
assert_eq "21d. Uppercase NOTES.MD routes to lane=full (case-sensitive)" "full" "$(get_kv "$out21d" lane)"

echo ""
echo "CI_CLASSIFICATION_TESTS|$PASS passed|$FAIL failed"
[ "$FAIL" -eq 0 ]
