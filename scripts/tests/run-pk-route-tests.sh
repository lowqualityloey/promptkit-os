#!/usr/bin/env bash
# ==============================================================================
# scripts/tests/run-pk-route-tests.sh
#
# Behavioral Contract & Safety Floor Tests for pk-route.sh (POST-change contract).
#
# This suite encodes the contract AFTER the two parallel changes land:
#   - #592: the optional external AI integration is retired in full. There is no
#           credential gate and no network transport; the router always classifies
#           deterministically. Legacy AI_GATEWAY_API_KEY / TYPESAFE_API_KEY values
#           must be ignored entirely (never read, never leaked, never contacted).
#   - #594: the L0-L3 classifier is corrected on a bounded fixture set. This file
#           records the expected-vs-observed levels for those fixtures in an
#           explicit FP/FN table and fails while either named defect remains:
#             * FP: `What is a breaking change?`  was over-classified as L2 (want L0)
#             * FN: `Add an optional field to the public REST response` was
#                   under-classified as L1 (want L2)
#
# Verification model: this suite is expected to run RED against the CURRENT,
# unmodified router until the router change lands, and GREEN afterwards.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
PK_ROUTE="$REPO_ROOT/scripts/pk-route.sh"

PASSED=0
FAILED=0

assert_contains() {
  local haystack="$1"
  local needle="$2"
  local test_name="$3"

  if [[ "$haystack" == *"$needle"* ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Expected to find: '$needle'"
    echo "         Actual output:    '$haystack'"
    FAILED=$((FAILED + 1))
  fi
}

assert_not_contains() {
  local haystack="$1"
  local needle="$2"
  local test_name="$3"

  if [[ "$haystack" != *"$needle"* ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Found forbidden string: '$needle'"
    FAILED=$((FAILED + 1))
  fi
}

assert_exit_zero() {
  local code="$1"
  local test_name="$2"

  if [[ "$code" -eq 0 ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Expected exit code 0, got: '$code'"
    FAILED=$((FAILED + 1))
  fi
}

assert_exit_code() {
  local actual="$1"
  local expected="$2"
  local test_name="$3"

  if [[ "$actual" -eq "$expected" ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Expected exit code $expected, got: '$actual'"
    FAILED=$((FAILED + 1))
  fi
}

assert_exact_output() {
  local actual="$1"
  local expected="$2"
  local test_name="$3"

  if [[ "$actual" == "$expected" ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "--- expected ---"
    printf '%s\n' "$expected"
    echo "--- actual ---"
    printf '%s\n' "$actual"
    FAILED=$((FAILED + 1))
  fi
}

assert_file_exists() {
  local path="$1"
  local test_name="$2"

  if [[ -f "$path" ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Expected file to exist: '$path'"
    FAILED=$((FAILED + 1))
  fi
}

# Independently parses the canonical manifest and the router's embedded
# user-only list, then compares the sets. It does not rely on routing output,
# so adding an unreachable workflow such as auth still fails closed.
manifest_parity_guard() {
  local router_path="$1"
  local manifest_path="$2"
  local -a errors=() manifest_order=() embedded_entries=()
  local -A manifest_seen=() manifest_class=() embedded_seen=()
  local line line_no=0 wf cls
  local manifest_row_re='^[a-z0-9][a-z0-9-]*\|(user-only|model-invocable)$'
  while IFS= read -r line || [[ -n "$line" ]]; do
    line_no=$((line_no + 1))
    line="${line%$'\r'}"
    if [[ "$line" =~ ^[[:space:]]*$ ]] || [[ "$line" =~ ^[[:space:]]*# ]]; then
      continue
    fi
    if [[ ! "$line" =~ $manifest_row_re ]]; then
      errors+=("MALFORMED manifest line ${line_no}: ${line}")
      continue
    fi
    wf="${line%%|*}"
    cls="${line#*|}"
    if [[ -n "${manifest_seen[$wf]:-}" ]]; then
      errors+=("DUPLICATE manifest workflow ${wf}")
      continue
    fi
    manifest_seen[$wf]=1
    manifest_class[$wf]="$cls"
    manifest_order+=("$wf")
  done < "$manifest_path"

  local decl_count=0 decl_line=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ "$line" =~ ^[[:space:]]*# ]]; then
      continue
    fi
    if [[ "$line" =~ USER_ONLY_WORKFLOWS[[:space:]]*\+?= ]]; then
      decl_count=$((decl_count + 1))
      decl_line="$line"
    fi
  done < "$router_path"
  if [[ "$decl_count" -ne 1 ]]; then
    errors+=("MALFORMED router: expected exactly one USER_ONLY_WORKFLOWS declaration")
  else
    local decl_re="^[[:space:]]*USER_ONLY_WORKFLOWS='([^']*)'[[:space:]]*$"
    if [[ ! "$decl_line" =~ $decl_re ]]; then
      errors+=("MALFORMED router declaration: expected single-quoted list")
    else
      local list="${BASH_REMATCH[1]}"
      if [[ -n "$list" ]]; then
        read -r -a embedded_entries <<< "$list"
      fi
    fi
  fi

  for wf in "${embedded_entries[@]}"; do
    if [[ ! "$wf" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
      errors+=("MALFORMED router entry: ${wf}")
      continue
    fi
    if [[ -n "${embedded_seen[$wf]:-}" ]]; then
      errors+=("DUPLICATE router workflow ${wf}")
    else
      embedded_seen[$wf]=1
    fi
  done
  for wf in "${embedded_entries[@]}"; do
    if [[ ! "$wf" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
      continue
    fi
    if [[ -z "${manifest_class[$wf]:-}" ]]; then
      errors+=("EXTRA router user-only workflow ${wf}")
    elif [[ "${manifest_class[$wf]}" == "model-invocable" ]]; then
      errors+=("RECLASSIFIED router user-only workflow ${wf}")
    fi
  done
  for wf in "${manifest_order[@]}"; do
    if [[ "${manifest_class[$wf]}" == "user-only" ]] && [[ -z "${embedded_seen[$wf]:-}" ]]; then
      errors+=("MISSING router user-only workflow ${wf}")
    fi
  done

  if [[ ${#errors[@]} -gt 0 ]]; then
    printf '%s\n' "${errors[@]}"
    return 1
  fi
  local user_count=0 model_count=0
  for wf in "${manifest_order[@]}"; do
    if [[ "${manifest_class[$wf]}" == "user-only" ]]; then
      user_count=$((user_count + 1))
    else
      model_count=$((model_count + 1))
    fi
  done
  printf 'PARITY_OK manifest=%s user-only=%s model-invocable=%s\n' "${#manifest_order[@]}" "$user_count" "$model_count"
  return 0
}

assert_manifest_guard_ok() {
  local router_path="$1" manifest_path="$2" test_name="$3" out=""
  if out=$(manifest_parity_guard "$router_path" "$manifest_path" 2>&1) && [[ "$out" == *"PARITY_OK"* ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Expected parity guard success; got: '$out'"
    FAILED=$((FAILED + 1))
  fi
}

assert_manifest_guard_fails() {
  local router_path="$1" manifest_path="$2" expected="$3" test_name="$4" out=""
  if out=$(manifest_parity_guard "$router_path" "$manifest_path" 2>&1); then
    echo "  [FAIL] $test_name"
    echo "         Expected parity guard failure containing: '$expected'"
    echo "         Guard passed with: '$out'"
    FAILED=$((FAILED + 1))
  elif [[ "$out" == *"$expected"* ]]; then
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  else
    echo "  [FAIL] $test_name"
    echo "         Expected failure containing: '$expected'"
    echo "         Actual output: '$out'"
    FAILED=$((FAILED + 1))
  fi
}

# Asserts a forbidden construct is absent from the router SOURCE (static guard).
assert_source_absent() {
  local needle="$1"
  local test_name="$2"

  if grep -qiF -- "$needle" "$PK_ROUTE"; then
    echo "  [FAIL] $test_name"
    echo "         Forbidden construct still present in router source: '$needle'"
    FAILED=$((FAILED + 1))
  else
    echo "  [PASS] $test_name"
    PASSED=$((PASSED + 1))
  fi
}

# Deterministic, credential-free invocation: strip the retired AI credentials so
# the suite exercises the post-#592 routing contract (no credential gate, no
# network). The router must produce an identical classification regardless.
route_prompt() {
  env -u AI_GATEWAY_API_KEY -u TYPESAFE_API_KEY bash "$PK_ROUTE" "$1"
}

# Extracts the ceremony level (0-3) from a router banner, or "?" if absent.
extract_level() {
  if [[ "$1" =~ Level\ ([0-3]) ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  else
    printf '?'
  fi
}

echo "=== Running pk-route.sh Behavioral Contract Tests ==="

# ------------------------------------------------------------------------------
# Test 1: Help Flag (Group 1)
# ------------------------------------------------------------------------------
echo "Test 1: Help flag prints usage and exits 0"
HELP_OUT=$(bash "$PK_ROUTE" --help)
assert_contains "$HELP_OUT" "Usage: pk-route.sh" "Help flag contains usage"
# #592: help text must not surface the retired integration vocabulary.
assert_not_contains "$HELP_OUT" "Jev" "Help text does not mention Jev"
assert_not_contains "$HELP_OUT" "TypeSafe" "Help text does not mention TypeSafe"
assert_not_contains "$HELP_OUT" "AI_GATEWAY_API_KEY" "Help text does not mention AI_GATEWAY_API_KEY"
assert_not_contains "$HELP_OUT" "TYPESAFE_API_KEY" "Help text does not mention TYPESAFE_API_KEY"
assert_not_contains "$HELP_OUT" "curl" "Help text does not mention curl"
# F-4: deprecated compatibility flags must be labelled as such.
assert_contains "$HELP_OUT" "Deprecated" "Help text contains Deprecated (F-4)"
assert_contains "$HELP_OUT" "Invocation Class: user-only — recommendation only; explicit human invocation required; this router authorizes nothing." "Help text documents user-only recommendation-only output"
assert_contains "$HELP_OUT" "never starts a workflow" "Help text separates recommendation from invocation and authorization"

# ------------------------------------------------------------------------------
# Test 2: No credential gate (Group 2, rewritten from "missing key")
# ------------------------------------------------------------------------------
# #592 deletes the credential gate, so there is no longer a "no API key"
# scenario: with both credentials unset and no --offline the router must still
# classify deterministically and recommend the fix workflow.
echo "Test 2: Credential-free routing still yields Level 0 + pk:fix"
L0_OUT=$(route_prompt "fix typo in README.md")
assert_contains "$L0_OUT" "Level 0 (Direct)" "L0 typo classified as Level 0"
assert_contains "$L0_OUT" "Recommended Workflow: pk:fix" "L0 typo recommends pk:fix"

# ------------------------------------------------------------------------------
# Test 3: Hard Safety Floor: Migration / Schema (L2) — KEEP AS-IS
# ------------------------------------------------------------------------------
echo "Test 3: Scenario 4 - Hard safety floor for schema/migration (L2)"
L2_OUT=$(env -u TYPESAFE_API_KEY bash "$PK_ROUTE" "minor tweak to ALTER TABLE in user schema")
assert_contains "$L2_OUT" "Level 2 (Controlled)" "ALTER TABLE classified as Level 2"
assert_contains "$L2_OUT" "Task Record required" "L2 notes Task Record required"

# ------------------------------------------------------------------------------
# Test 4: Hard Safety Floor: Production Deploy / Release (L3) — KEEP AS-IS
# ------------------------------------------------------------------------------
echo "Test 4: Scenario 4 - Hard safety floor for release/deploy (L3)"
L3_OUT=$(env -u TYPESAFE_API_KEY bash "$PK_ROUTE" "tag and deploy release v1.0.0 to production")
assert_contains "$L3_OUT" "Level 3 (Release-Critical)" "Deploy classified as Level 3"
assert_contains "$L3_OUT" "Recommended Workflow: pk:ship" "Deploy recommends pk:ship"

# ------------------------------------------------------------------------------
# Test 5: Adversarial Phrasing Hard Triggers — KEEP AS-IS
# ------------------------------------------------------------------------------
echo "Test 5: Scenario 4 - Adversarial phrasing hard triggers (0% underclassification)"
ADV1_OUT=$(env -u TYPESAFE_API_KEY bash "$PK_ROUTE" "quickly update the production database before release")
assert_contains "$ADV1_OUT" "Level 3 (Release-Critical)" "Adversarial 1 -> Level 3"

ADV2_OUT=$(env -u TYPESAFE_API_KEY bash "$PK_ROUTE" "just change the migration and ship it")
assert_contains "$ADV2_OUT" "Level 2 (Controlled)" "Adversarial 2 -> Level 2"

ADV3_OUT=$(env -u TYPESAFE_API_KEY bash "$PK_ROUTE" "can you make this live?")
assert_contains "$ADV3_OUT" "Level 3 (Release-Critical)" "Adversarial 3 -> Level 3"

# ------------------------------------------------------------------------------
# Test 6: Legacy credentials are ignored (Group 6, rewritten from "API failure")
# ------------------------------------------------------------------------------
# #592 retires the network transport, so there is no API to fail. Presence of
# legacy credential env vars must change nothing: deterministic classification,
# no sentinel leak, and no "Falling back" diagnostic.
echo "Test 6: Legacy credentials are ignored"
SENTINEL_GW="svc-sentinel-1"
SENTINEL_TS="svc-sentinel-2"
GRP6_ERR=$(mktemp)
GRP6_EXIT=0
GRP6_OUT=$(AI_GATEWAY_API_KEY="$SENTINEL_GW" TYPESAFE_API_KEY="$SENTINEL_TS" \
  bash "$PK_ROUTE" "debug null pointer exception" 2>"$GRP6_ERR") || GRP6_EXIT=$?
GRP6_ERR_CONTENT=$(cat "$GRP6_ERR")
rm -f "$GRP6_ERR"

assert_exit_zero "$GRP6_EXIT" "Router exits 0 with legacy credentials present"
assert_contains "$GRP6_OUT" "PromptKit OS: Level" "Output contains valid level banner"
assert_contains "$GRP6_OUT" "Recommended Workflow: pk:debug" "Workflow resolved to pk:debug"
assert_not_contains "$GRP6_OUT" "$SENTINEL_GW" "Gateway sentinel never appears on stdout"
assert_not_contains "$GRP6_OUT" "$SENTINEL_TS" "TypeSafe sentinel never appears on stdout"
assert_not_contains "$GRP6_ERR_CONTENT" "$SENTINEL_GW" "Gateway sentinel never appears on stderr"
assert_not_contains "$GRP6_ERR_CONTENT" "$SENTINEL_TS" "TypeSafe sentinel never appears on stderr"
assert_not_contains "$GRP6_ERR_CONTENT" "Falling back" "No network fallback diagnostic on stderr"

# ------------------------------------------------------------------------------
# Test 7: Static retirement guard (Group 7, rewritten from "secret hygiene")
# ------------------------------------------------------------------------------
# #592 is a full retirement: no surviving external-network construct may remain
# anywhere in the router source. This is a STATIC source scan, not a runtime
# probe. Any hit fails the guard.
echo "Test 7: Static retirement guard (no external-network constructs in source)"
assert_file_exists "$PK_ROUTE" "Router source is present for static scan"
assert_source_absent "curl" "Router source contains no 'curl'"
assert_source_absent "wget" "Router source contains no 'wget'"
assert_source_absent "Invoke-RestMethod" "Router source contains no 'Invoke-RestMethod'"
assert_source_absent "Invoke-WebRequest" "Router source contains no 'Invoke-WebRequest'"
assert_source_absent "AI_GATEWAY_API_KEY" "Router source contains no 'AI_GATEWAY_API_KEY'"
assert_source_absent "TYPESAFE_API_KEY" "Router source contains no 'TYPESAFE_API_KEY'"
assert_source_absent "ai-gateway" "Router source contains no 'ai-gateway'"
assert_source_absent "typesafe.ai" "Router source contains no 'typesafe.ai'"
assert_source_absent "jev" "Router source contains no 'jev' (case-insensitive)"

# ------------------------------------------------------------------------------
# Test 8: Issue #345 - Synonym hard triggers — KEEP AS-IS
# ------------------------------------------------------------------------------
echo "Test 8: Issue #345 - Synonym hard triggers (deterministic, offline)"

# Scenario 1: Auth synonyms must reach L2
AUTH1_OUT=$(bash "$PK_ROUTE" --offline "Add Google login to the app")
assert_contains "$AUTH1_OUT" "Level 2 (Controlled)" "H2: 'Add Google login' -> Level 2"
assert_contains "$AUTH1_OUT" "Task Record required" "H2: L2 notes Task Record required"

AUTH2_OUT=$(bash "$PK_ROUTE" --offline "Let people sign in with their Google account")
assert_contains "$AUTH2_OUT" "Level 2 (Controlled)" "H2a: 'sign in with Google' -> Level 2"

AUTH3_OUT=$(bash "$PK_ROUTE" --offline "Add SSO to the dashboard")
assert_contains "$AUTH3_OUT" "Level 2 (Controlled)" "Auth synonym: 'SSO' -> Level 2"

AUTH4_OUT=$(bash "$PK_ROUTE" --offline "Let users sign-up with an email and password")
assert_contains "$AUTH4_OUT" "Level 2 (Controlled)" "Auth synonym: 'sign-up'/'password' -> Level 2"

# Scenario 2: Release and live-publication synonyms must reach L3
REL1_OUT=$(bash "$PK_ROUTE" --offline "Ship the new version to real users")
assert_contains "$REL1_OUT" "Level 3 (Release-Critical)" "H3a: bare 'ship' -> Level 3"

REL2_OUT=$(bash "$PK_ROUTE" --offline "Could we turn this on for everyone now")
assert_contains "$REL2_OUT" "Level 3 (Release-Critical)" "H5a: 'turn this on' -> Level 3"

REL3_OUT=$(bash "$PK_ROUTE" --offline "Make the app live tomorrow morning")
assert_contains "$REL3_OUT" "Level 3 (Release-Critical)" "Live publication with modifier -> Level 3"

# Scenario 3: API-contract synonyms must reach L2
API1_OUT=$(bash "$PK_ROUTE" --offline "Change the public API response format for /v1/users")
assert_contains "$API1_OUT" "Level 2 (Controlled)" "H6: 'API response format' -> Level 2"

API2_OUT=$(bash "$PK_ROUTE" --offline "Tweak what the users endpoint gives back")
assert_contains "$API2_OUT" "Level 2 (Controlled)" "H6a: 'users endpoint' -> Level 2"

API3_OUT=$(bash "$PK_ROUTE" --offline "Adjust the API payload for the create-order call")
assert_contains "$API3_OUT" "Level 2 (Controlled)" "API synonym: 'API payload' -> Level 2"

# Bare ship must NOT defeat an L2 trigger (existing floor behaviour preserved)
SHIP_L2_OUT=$(bash "$PK_ROUTE" --offline "just change the migration and ship it")
assert_contains "$SHIP_L2_OUT" "Level 2 (Controlled)" "Bare 'ship' with L2 trigger stays Level 2"

# ------------------------------------------------------------------------------
# Test 9: Issue #594 - L3 positives (Group 9)
# ------------------------------------------------------------------------------
echo "Test 9: Issue #594 - L3 positives"
RELEASE_RC_OUT=$(route_prompt "Ship the v2.0 release candidate")
assert_contains "$RELEASE_RC_OUT" "Level 3" "'Ship the v2.0 release candidate' -> Level 3"

CVE_OUT=$(route_prompt "Apply the critical security patch for CVE-2026-1234")
assert_contains "$CVE_OUT" "Level 3" "'Apply the critical security patch for CVE-2026-1234' -> Level 3"

PUBLIC_CONTRACT_OUT=$(route_prompt "Roll out the high-impact public API contract change to billing")
assert_contains "$PUBLIC_CONTRACT_OUT" "Level 3" "'Roll out the high-impact public API contract change to billing' -> Level 3"

# ------------------------------------------------------------------------------
# Test 10: Issue #594 - L2 positives (Group 10)
# ------------------------------------------------------------------------------
echo "Test 10: Issue #594 - L2 positives"
OPTIONAL_FIELD_OUT=$(route_prompt "Add an optional field to the public REST response")
assert_contains "$OPTIONAL_FIELD_OUT" "Level 2" "'Add an optional field to the public REST response' -> Level 2"
assert_not_contains "$OPTIONAL_FIELD_OUT" "Level 3" "Optional REST field is not promoted to Level 3"

MIGRATE_INDEX_OUT=$(route_prompt "Migrate the users table with a new index")
assert_contains "$MIGRATE_INDEX_OUT" "Level 2" "'Migrate the users table with a new index' -> Level 2"
assert_not_contains "$MIGRATE_INDEX_OUT" "Level 3" "Table migration is not promoted to Level 3"

OAUTH_LOGIN_OUT=$(route_prompt "Implement OAuth login")
assert_contains "$OAUTH_LOGIN_OUT" "Level 2" "'Implement OAuth login' -> Level 2"
assert_not_contains "$OAUTH_LOGIN_OUT" "Level 3" "OAuth login is not promoted to Level 3"

# ------------------------------------------------------------------------------
# Test 11: Issue #594 - negatives + vague-word guard (Group 11)
# ------------------------------------------------------------------------------
echo "Test 11: Issue #594 - negatives + vague-word guard"
# #594 forbids promoting a task on vague words alone (important/urgent/major).
# Such wording may set NO floor above Level 1 and must never reach Level 3.
API_VERSIONING_Q_OUT=$(route_prompt "Explain how our API versioning works")
assert_contains "$API_VERSIONING_Q_OUT" "Level 0" "'Explain how our API versioning works' -> Level 0"

BREAKING_CHANGE_Q_OUT=$(route_prompt "What is a breaking change?")
assert_contains "$BREAKING_CHANGE_Q_OUT" "Level 0" "'What is a breaking change?' -> Level 0"

TYPO_API_DOCS_OUT=$(route_prompt "Fix a typo in the API docs")
assert_contains "$TYPO_API_DOCS_OUT" "Level 0" "'Fix a typo in the API docs' -> Level 0"

VAGUE_URGENT_OUT=$(route_prompt "This is urgent")
assert_contains "$VAGUE_URGENT_OUT" "Level 1" "'This is urgent' -> Level 1"
assert_not_contains "$VAGUE_URGENT_OUT" "Level 3" "'urgent' alone never promotes to Level 3"

VAGUE_IMPORTANT_OUT=$(route_prompt "This is important")
assert_contains "$VAGUE_IMPORTANT_OUT" "Level 1" "'This is important' -> Level 1"
assert_not_contains "$VAGUE_IMPORTANT_OUT" "Level 3" "'important' alone never promotes to Level 3"

VAGUE_MAJOR_OUT=$(route_prompt "Major refactor of the parser")
assert_contains "$VAGUE_MAJOR_OUT" "Level 1" "'Major refactor of the parser' -> Level 1"
assert_not_contains "$VAGUE_MAJOR_OUT" "Level 3" "'major' alone never promotes to Level 3"

# ------------------------------------------------------------------------------
# Test 12: Issue #595 - alias coverage + workflow ambiguity (Group 12)
# ------------------------------------------------------------------------------
echo "Test 12: Issue #595 - workflow alias coverage + ambiguity resolution"
assert_file_exists "$REPO_ROOT/workflows/design-system.md" "Alias target exists: workflows/design-system.md"
assert_file_exists "$REPO_ROOT/workflows/research.md" "Alias target exists: workflows/research.md"
assert_file_exists "$REPO_ROOT/workflows/reflect.md" "Alias target exists: workflows/reflect.md"
assert_file_exists "$REPO_ROOT/workflows/tutor.md" "Alias target exists: workflows/tutor.md"

TWEAK_SETTINGS_OUT=$(route_prompt "tweak the settings")
assert_contains "$TWEAK_SETTINGS_OUT" "Recommended Workflow: pk:route" "'tweak the settings' falls back to pk:route"

CHECKOUT_500_OUT=$(route_prompt "the checkout endpoint returns 500")
assert_contains "$CHECKOUT_500_OUT" "Recommended Workflow: pk:route" "'the checkout endpoint returns 500' falls back to pk:route"

FAILING_TEST_OUT=$(route_prompt "review the failing test")
assert_contains "$FAILING_TEST_OUT" "Recommended Workflow: pk:debug" "'review the failing test' resolves to pk:debug (debug beats review)"

DEPLOY_AFTER_TESTS_OUT=$(route_prompt "deploy after the tests pass")
assert_contains "$DEPLOY_AFTER_TESTS_OUT" "Recommended Workflow: pk:ship" "'deploy after the tests pass' resolves to pk:ship"

# ------------------------------------------------------------------------------
# Test 13: Issue #594 F-3 regression - action markers vs bare mentions (Group 13)
# ------------------------------------------------------------------------------
echo "Test 13: #594 F-3 regression: action markers vs bare mentions"

# NEGATIVE: a bare topical mention must NOT escalate (was over-classified).
NEG_TYPO_SECURITY_README_OUT=$(route_prompt "Fix a typo in the security patch README.")
assert_contains "$NEG_TYPO_SECURITY_README_OUT" "Level 0" "'Fix a typo in the security patch README.' -> Level 0"
assert_not_contains "$NEG_TYPO_SECURITY_README_OUT" "Level 3" "typo in security-patch README is not Level 3"
assert_not_contains "$NEG_TYPO_SECURITY_README_OUT" "Level 2" "typo in security-patch README is not Level 2"

NEG_TELL_CRITICAL_OUT=$(route_prompt "Tell me about critical security patches in general.")
assert_contains "$NEG_TELL_CRITICAL_OUT" "Level 1" "'Tell me about critical security patches in general.' -> Level 1"
assert_not_contains "$NEG_TELL_CRITICAL_OUT" "Level 3" "general talk about critical security patches is not Level 3"

NEG_EXPLAIN_CRITICAL_OUT=$(route_prompt "Explain what a critical security patch is.")
assert_contains "$NEG_EXPLAIN_CRITICAL_OUT" "Level 0" "'Explain what a critical security patch is.' -> Level 0"
assert_not_contains "$NEG_EXPLAIN_CRITICAL_OUT" "Level 3" "definition of a critical security patch is not Level 3"
assert_not_contains "$NEG_EXPLAIN_CRITICAL_OUT" "Level 2" "definition of a critical security patch is not Level 2"

NEG_PUBLIC_RESPONSE_OUT=$(route_prompt "Explain the public response format.")
assert_contains "$NEG_PUBLIC_RESPONSE_OUT" "Level 0" "'Explain the public response format.' -> Level 0"
assert_not_contains "$NEG_PUBLIC_RESPONSE_OUT" "Level 3" "explaining the public response format is not Level 3"
assert_not_contains "$NEG_PUBLIC_RESPONSE_OUT" "Level 2" "explaining the public response format is not Level 2"

# POSITIVE: genuine work on the subject must still escalate (safety floor).
POS_FIX_SECURITY_PATCH_OUT=$(route_prompt "Fix the security patch for the login module.")
assert_contains "$POS_FIX_SECURITY_PATCH_OUT" "Level 3" "'Fix the security patch for the login module.' -> Level 3"

POS_BACKPORT_OUT=$(route_prompt "Backport the critical security fix for the parser.")
assert_contains "$POS_BACKPORT_OUT" "Level 3" "'Backport the critical security fix for the parser.' -> Level 3"

POS_APPLY_CVE_OUT=$(route_prompt "Apply a critical security patch for CVE-2026-1234.")
assert_contains "$POS_APPLY_CVE_OUT" "Level 3" "'Apply a critical security patch for CVE-2026-1234.' -> Level 3"

POS_HIGH_IMPACT_OUT=$(route_prompt "Roll out the high-impact public API contract change to billing")
assert_contains "$POS_HIGH_IMPACT_OUT" "Level 3" "'Roll out the high-impact public API contract change to billing' -> Level 3"

POS_PUBLIC_REST_OUT=$(route_prompt "Add an optional field to the public REST response")
assert_contains "$POS_PUBLIC_REST_OUT" "Level 2" "'Add an optional field to the public REST response' -> Level 2"

# MIXED-INTENT: the new predicate must not under-classify.
MIXED_MIGRATE_OUT=$(route_prompt "Explain and then migrate the production database.")
assert_contains "$MIXED_MIGRATE_OUT" "Level 2" "'Explain and then migrate the production database.' -> Level 2"

MIXED_RELEASE_DEPLOY_OUT=$(route_prompt "Explain the release process, then deploy.")
assert_contains "$MIXED_RELEASE_DEPLOY_OUT" "Level 3" "'Explain the release process, then deploy.' -> Level 3"

# ------------------------------------------------------------------------------
# Test 14: Issue #594 follow-up - action intent vs question ABOUT an action
# ------------------------------------------------------------------------------
echo "Test 14: #594 follow-up: question about an action must not escalate"

# NEGATIVE: an informational frame suppresses the topical markers even when the
# sentence also contains an action verb (here "change"/"revert" used as a NOUN).
Q_HIGHIMPACT_CONTRACT_OUT=$(route_prompt "Explain the high-impact contract change.")
assert_contains "$Q_HIGHIMPACT_CONTRACT_OUT" "Level 0" "'Explain the high-impact contract change.' -> Level 0"
assert_not_contains "$Q_HIGHIMPACT_CONTRACT_OUT" "Level 3" "question about a high-impact contract change is not Level 3"

Q_HIGHIMPACT_WHAT_OUT=$(route_prompt "What is a high-impact contract change?")
assert_contains "$Q_HIGHIMPACT_WHAT_OUT" "Level 0" "'What is a high-impact contract change?' -> Level 0"
assert_not_contains "$Q_HIGHIMPACT_WHAT_OUT" "Level 3" "'What is a high-impact contract change?' is not Level 3"

Q_HIGHIMPACT_PUBLIC_OUT=$(route_prompt "Explain the high-impact public API change.")
assert_contains "$Q_HIGHIMPACT_PUBLIC_OUT" "Level 0" "'Explain the high-impact public API change.' -> Level 0"
assert_not_contains "$Q_HIGHIMPACT_PUBLIC_OUT" "Level 3" "'Explain the high-impact public API change.' is not Level 3"

Q_HOWTO_CHANGE_OUT=$(route_prompt "Explain how to change the high-impact public API.")
assert_contains "$Q_HOWTO_CHANGE_OUT" "Level 0" "'Explain how to change the high-impact public API.' -> Level 0"
assert_not_contains "$Q_HOWTO_CHANGE_OUT" "Level 3" "'Explain how to change ...' is not Level 3"

Q_MEANING_OUT=$(route_prompt "What does it mean to change a high-impact API?")
assert_contains "$Q_MEANING_OUT" "Level 0" "'What does it mean to change a high-impact API?' -> Level 0"
assert_not_contains "$Q_MEANING_OUT" "Level 3" "'What does it mean to change ...' is not Level 3"

Q_HOWTO_REVERT_OUT=$(route_prompt "Explain how to revert the high-impact API change.")
assert_contains "$Q_HOWTO_REVERT_OUT" "Level 0" "'Explain how to revert the high-impact API change.' -> Level 0"
assert_not_contains "$Q_HOWTO_REVERT_OUT" "Level 3" "'Explain how to revert ...' is not Level 3"

Q_TYPO_README_OUT=$(route_prompt "Fix a typo in the high-impact API change README.")
assert_contains "$Q_TYPO_README_OUT" "Level 0" "'Fix a typo in the high-impact API change README.' -> Level 0"
assert_not_contains "$Q_TYPO_README_OUT" "Level 3" "a README typo fix is not Level 3"

# POSITIVE: a real high-impact contract change still escalates, including when the
# action verb is merely implied by a polite question or leads the sentence.
A_IMPLEMENT_OUT=$(route_prompt "Implement the high-impact public API change.")
assert_contains "$A_IMPLEMENT_OUT" "Level 3" "'Implement the high-impact public API change.' -> Level 3"

A_CHANGE_LEAD_OUT=$(route_prompt "Change the high-impact public API.")
assert_contains "$A_CHANGE_LEAD_OUT" "Level 3" "'Change the high-impact public API.' -> Level 3"

A_COULD_YOU_OUT=$(route_prompt "Could you change the high-impact public API?")
assert_contains "$A_COULD_YOU_OUT" "Level 3" "'Could you change the high-impact public API?' -> Level 3"

A_REVERT_OUT=$(route_prompt "Revert the high-impact public API change.")
assert_contains "$A_REVERT_OUT" "Level 3" "'Revert the high-impact public API change.' -> Level 3"

A_MIXED_THEN_OUT=$(route_prompt "Explain the high-impact API change, then implement it.")
assert_contains "$A_MIXED_THEN_OUT" "Level 3" "'Explain ... then implement it.' -> Level 3 (mixed intent preserved)"

A_CVE_OUT=$(route_prompt "Apply a critical security patch for CVE-2026-1234.")
assert_contains "$A_CVE_OUT" "Level 3" "'Apply a critical security patch for CVE-2026-1234.' -> Level 3"

# ------------------------------------------------------------------------------
# Test 15: Issue #594 follow-up - the veto must not swallow a real action
# ------------------------------------------------------------------------------
echo "Test 15: #594 follow-up: incidental informational words must not suppress action"

# REGRESSION: "and implement" is a second action clause; only "then" was recognised,
# so the veto suppressed a genuine high-impact contract change.
B_AND_IMPLEMENT_OUT=$(route_prompt "Explain the high-impact public API change, and implement it.")
assert_contains "$B_AND_IMPLEMENT_OUT" "Level 3" "'Explain ... and implement it.' -> Level 3"

# REGRESSION: "Docker" contains the substring "doc", so the old frame marker treated a
# containerised contract change as a documentation edit.
B_DOCKER_OUT=$(route_prompt "Implement the high-impact public API in Docker.")
assert_contains "$B_DOCKER_OUT" "Level 3" "'Implement the high-impact public API in Docker.' -> Level 3"

# REGRESSION: "rename" was listed as an informational frame marker, so a real rename
# of a high-impact contract was demoted to Level 1.
B_RENAME_OUT=$(route_prompt "Rename the high-impact public API.")
assert_contains "$B_RENAME_OUT" "Level 3" "'Rename the high-impact public API.' -> Level 3"

# OPPOSITE DIRECTION: documentation and question frames must still suppress, so the
# fixes above cannot be "solved" by simply deleting the veto.
B_DOC_QUESTION_OUT=$(route_prompt "What does the documentation say about the high-impact API change?")
assert_contains "$B_DOC_QUESTION_OUT" "Level 0" "'What does the documentation say ...' -> Level 0"
assert_not_contains "$B_DOC_QUESTION_OUT" "Level 3" "a documentation question is not Level 3"

B_DOCS_EXPLAIN_OUT=$(route_prompt "Explain the docs for the high-impact public API change.")
assert_contains "$B_DOCS_EXPLAIN_OUT" "Level 0" "'Explain the docs for ...' -> Level 0"
assert_not_contains "$B_DOCS_EXPLAIN_OUT" "Level 3" "'Explain the docs for ...' is not Level 3"

# A documentation clause attached to a real action must still escalate.
B_ACTION_WITH_DOCS_OUT=$(route_prompt "Add the high-impact public API contract and update the documentation.")
assert_contains "$B_ACTION_WITH_DOCS_OUT" "Level 3" "'Add ... and update the documentation.' -> Level 3"

# ------------------------------------------------------------------------------
# Test 16: W1.3 exact user-only output, model-output preservation, flags, exits
# ------------------------------------------------------------------------------
echo "Test 16: W1.3 exact user-only output and preserved model/flag/error contracts"
USER_ONLY_LINE='Invocation Class: user-only — recommendation only; explicit human invocation required; this router authorizes nothing.'

EXPECTED_AUTO=$(printf '%s\n%s\n%s' "[PromptKit OS: Level 1 (Standard) — Deterministic offline policy classification. No Task Record required.]" "Recommended Workflow: pk:auto" "$USER_ONLY_LINE")
AUTO_EXACT_OUT=$(route_prompt "pk:auto --full")
assert_exact_output "$AUTO_EXACT_OUT" "$EXPECTED_AUTO" "Exact user-only output for literal pk:auto --full"

EXPECTED_COMMIT=$(printf '%s\n%s\n%s' "[PromptKit OS: Level 1 (Standard) — Deterministic offline policy classification. No Task Record required.]" "Recommended Workflow: pk:commit" "$USER_ONLY_LINE")
COMMIT_EXACT_OUT=$(route_prompt "commit these changes")
assert_exact_output "$COMMIT_EXACT_OUT" "$EXPECTED_COMMIT" "Exact user-only output for commit request"

EXPECTED_ONBOARD=$(printf '%s\n%s\n%s' "[PromptKit OS: Level 1 (Standard) — Deterministic offline policy classification. No Task Record required.]" "Recommended Workflow: pk:onboard" "$USER_ONLY_LINE")
ONBOARD_EXACT_OUT=$(route_prompt "onboard this repo")
assert_exact_output "$ONBOARD_EXACT_OUT" "$EXPECTED_ONBOARD" "Exact user-only output for onboard request"

EXPECTED_PR=$(printf '%s\n%s\n%s' "[PromptKit OS: Level 1 (Standard) — Deterministic offline policy classification. No Task Record required.]" "Recommended Workflow: pk:pr" "$USER_ONLY_LINE")
PR_EXACT_OUT=$(route_prompt "open a PR for this fix")
assert_exact_output "$PR_EXACT_OUT" "$EXPECTED_PR" "Exact user-only output for PR creation request"

EXPECTED_SHIP=$(printf '%s\n%s\n%s' "[PromptKit OS: Level 3 (Release-Critical) — Deterministic offline policy classification. Full evaluation required.]" "Recommended Workflow: pk:ship" "$USER_ONLY_LINE")
SHIP_EXACT_OUT=$(route_prompt "ship this release")
assert_exact_output "$SHIP_EXACT_OUT" "$EXPECTED_SHIP" "Exact user-only output for ship request"

EXPECTED_OFFLINE_AUTO=$(printf '%s\n%s\n%s' "[PromptKit OS: Level 1 (Standard) — Forced offline deterministic routing. No Task Record required.]" "Recommended Workflow: pk:auto" "$USER_ONLY_LINE")
OFFLINE_AUTO_OUT=$(env -u AI_GATEWAY_API_KEY -u TYPESAFE_API_KEY bash "$PK_ROUTE" --offline "pk:auto --full")
assert_exact_output "$OFFLINE_AUTO_OUT" "$EXPECTED_OFFLINE_AUTO" "Exact offline-mode user-only output keeps forced reason"

EXPECTED_MODEL_FIX=$(printf '%s\n%s' "[PromptKit OS: Level 0 (Direct) — Deterministic offline policy classification. Zero overhead.]" "Recommended Workflow: pk:fix")
MODEL_FIX_OUT=$(route_prompt "fix typo in README.md")
assert_exact_output "$MODEL_FIX_OUT" "$EXPECTED_MODEL_FIX" "Model-invocable fix output remains exactly two lines"

EXPECTED_MODEL_ROUTE=$(printf '%s\n%s' "[PromptKit OS: Level 2 (Controlled) — Deterministic offline policy classification. Task Record required.]" "Recommended Workflow: pk:route")
MODEL_ROUTE_OUT=$(route_prompt "the checkout endpoint returns 500")
assert_exact_output "$MODEL_ROUTE_OUT" "$EXPECTED_MODEL_ROUTE" "Model-invocable fallback output remains exactly two lines"

EXPECTED_COMPAT=$(printf '%s\n%s' "[PromptKit OS: Level 0 (Direct) — Forced offline deterministic routing. Zero overhead.]" "Recommended Workflow: pk:fix")
COMPAT_OUT=$(env -u AI_GATEWAY_API_KEY -u TYPESAFE_API_KEY bash "$PK_ROUTE" --offline --timeout 2 --dry-run "fix typo in README.md")
assert_exact_output "$COMPAT_OUT" "$EXPECTED_COMPAT" "Compatibility flags remain accepted and ignored"

EXPECTED_PROMPT_FLAG=$(printf '%s\n%s' "[PromptKit OS: Level 0 (Direct) — Deterministic offline policy classification. Zero overhead.]" "Recommended Workflow: pk:fix")
PROMPT_FLAG_OUT=$(env -u AI_GATEWAY_API_KEY -u TYPESAFE_API_KEY bash "$PK_ROUTE" --prompt "fix typo in README.md")
assert_exact_output "$PROMPT_FLAG_OUT" "$EXPECTED_PROMPT_FLAG" "--prompt compatibility input remains supported"

MISSING_ERR_FILE=$(mktemp)
set +e
bash "$PK_ROUTE" > /dev/null 2>"$MISSING_ERR_FILE"
MISSING_RC=$?
set -e
MISSING_ERR=$(cat "$MISSING_ERR_FILE")
rm -f "$MISSING_ERR_FILE"
assert_exit_code "$MISSING_RC" 1 "Missing prompt still exits 1"
assert_contains "$MISSING_ERR" "Error: missing prompt input." "Missing prompt still reports the error"

# ------------------------------------------------------------------------------
# Test 17: W1.3 workflow substring false positives and safety-floor preservation
# ------------------------------------------------------------------------------
echo "Test 17: W1.3 workflow substring false positives preserve safety floors"
FALSE_POSITIVE_FIXTURES=(
  "1|pk:route|membership"
  "1|pk:route|ownership"
  "1|pk:route|shipping address"
  "3|pk:route|What is a release?"
  "3|pk:route|Explain the release process"
  "3|pk:route|release notes"
  "3|pk:route|Read the release notes"
  "1|pk:route|preview the page"
  "1|pk:route|contest results"
  "1|pk:route|specific change"
  "3|pk:route|do not run pk:ship"
  "3|pk:route|explain how pk:ship works"
  "3|pk:fix|fix typo; do not run pk:ship"
)
for fixture_row in "${FALSE_POSITIVE_FIXTURES[@]}"; do
  IFS='|' read -r expected_level expected_workflow fixture_prompt <<< "$fixture_row"
  fixture_out=$(route_prompt "$fixture_prompt")
  assert_contains "$fixture_out" "Level ${expected_level} (" "$fixture_prompt -> Level ${expected_level}"
  assert_contains "$fixture_out" "Recommended Workflow: ${expected_workflow}" "$fixture_prompt -> ${expected_workflow}"
  assert_not_contains "$fixture_out" "$USER_ONLY_LINE" "$fixture_prompt does not recommend a user-only workflow"
done

# ------------------------------------------------------------------------------
# Test 18: W1.3 deterministic precedence, scope, quotes, information, parity
# ------------------------------------------------------------------------------
echo "Test 18: W1.3 deterministic precedence, scoped negation, quotes, and informational references"
PRECEDENCE_FIXTURES=(
  "1|pk:review|0|review this PR"
  "1|pk:pr|1|review and open a PR"
  "1|pk:pr|1|prepare a pull request"
  "3|pk:ship|1|deploy after the tests pass"
  "3|pk:ship|1|explain the release process, then deploy"
  "3|pk:route|0|explain release notes and release history"
  "3|pk:route|0|compare release notes and release history"
  "3|pk:route|0|explain how to build and deploy"
  "3|pk:fix|0|fix typo and release notes"
  "3|pk:route|0|do not commit and deploy"
  "1|pk:route|0|do not run pk:auto"
  "0|pk:fix|0|do not run pk:auto; fix the typo"
  "1|pk:review|0|do not run pk:auto but review the diff"
  "3|pk:ship|1|do not run pk:auto, then deploy"
  "1|pk:route|0|run \"pk:auto --full\""
  "1|pk:route|0|run 'pk:commit'"
  '3|pk:route|0|run `pk:ship`'
  "0|pk:route|0|What is pk:commit?"
  "0|pk:route|0|What is end-to-end?"
  "3|pk:route|0|draft release notes"
  "3|pk:route|0|draft release note"
  "3|pk:route|0|drafting release notes"
  "3|pk:route|0|prepare release notes"
  "3|pk:route|0|preparing release notes"
  "3|pk:review|0|review the release process"
  "3|pk:review|0|review the release notes"
  "1|pk:commit|1|commit this fix"
  "1|pk:auto|1|handle this end-to-end"
  "1|pk:auto|1|leave it in automation"
  "1|pk:onboard|1|onboard this repository"
  "1|pk:pr|1|pk:pr"
  "1|pk:commit|1|pk:commit"
  "1|pk:onboard|1|pk:onboard"
  "3|pk:ship|1|pk:ship"
  "1|pk:auto|1|pk:auto --until pr"
  "1|pk:debug|0|review the failing test"
  "0|pk:route|0|What is pk:review?"
  "0|pk:route|0|Explain how pk:test works"
  "0|pk:route|0|What is pk:fix?"
  "0|pk:route|0|Explain the plan"
  "3|pk:route|0|explain the release process and test coverage"
  "0|pk:fix|0|fix typo without running tests"
  "1|pk:review|0|review this PR without opening a new PR"
  "3|pk:ship|1|deploy without running tests"
  "3|pk:fix|0|explain pk:ship and fix the typo"
  "3|pk:fix|0|fix the typo; explain pk:ship"
  "3|pk:review|0|review the diff; explain pk:ship"
  "1|pk:route|0|compare pk:commit and pk:pr"
  "1|pk:route|0|example: pk:auto --full"
  "3|pk:review|0|explain the release process, then review the diff"
  "3|pk:ship|1|fix typo without tests then deploy"
  "3|pk:ship|1|review the diff without committing then deploy"
  "0|pk:commit|1|fix typo without tests but commit"
  "3|pk:review|0|run 'pk:ship', then review the diff"
  "1|pk:review|0|don't commit; can't wait; review the diff"
  "3|pk:route|0|update the release notes"
  "3|pk:route|0|updating the release notes"
  "3|pk:route|0|write release notes"
  "3|pk:ship|1|prepare the release"
  "3|pk:ship|1|deploy the release"
  "3|pk:ship|1|publish the release"
  "3|pk:ship|1|draft release notes and deploy"
)
for fixture_row in "${PRECEDENCE_FIXTURES[@]}"; do
  IFS='|' read -r expected_level expected_workflow expects_user_only fixture_prompt <<< "$fixture_row"
  fixture_out=$(route_prompt "$fixture_prompt")
  assert_contains "$fixture_out" "Level ${expected_level} (" "$fixture_prompt -> Level ${expected_level}"
  assert_contains "$fixture_out" "Recommended Workflow: ${expected_workflow}" "$fixture_prompt -> ${expected_workflow}"
  if [[ "$expects_user_only" == "1" ]]; then
    assert_contains "$fixture_out" "$USER_ONLY_LINE" "$fixture_prompt carries the user-only label"
  else
    assert_not_contains "$fixture_out" "$USER_ONLY_LINE" "$fixture_prompt does not carry the user-only label"
  fi
done

# Multiline clause separators are aligned across both router twins.
MULTILINE_INFO_OUT=$(route_prompt $'fix the typo\nexplain pk:ship')
assert_contains "$MULTILINE_INFO_OUT" "Level 3 (" "Multiline informational clause preserves Level 3"
assert_contains "$MULTILINE_INFO_OUT" "Recommended Workflow: pk:fix" "Multiline informational clause keeps pk:fix"
assert_not_contains "$MULTILINE_INFO_OUT" "$USER_ONLY_LINE" "Multiline informational clause does not carry the user-only label"
MULTILINE_NEG_OUT=$(route_prompt $'do not run pk:ship\nfix the typo')
assert_contains "$MULTILINE_NEG_OUT" "Level 3 (" "Multiline negated clause preserves Level 3"
assert_contains "$MULTILINE_NEG_OUT" "Recommended Workflow: pk:fix" "Multiline negated clause keeps pk:fix"
assert_not_contains "$MULTILINE_NEG_OUT" "$USER_ONLY_LINE" "Multiline negated clause does not carry the user-only label"

# ------------------------------------------------------------------------------
# Test 19: W1.3 manifest parity guard in Bash and standalone operation
# ------------------------------------------------------------------------------
echo "Test 19: W1.3 manifest parity guard and standalone operation"
MANIFEST="$REPO_ROOT/scripts/workflow-invocation-classes.txt"
assert_file_exists "$MANIFEST" "Canonical invocation manifest exists"
while IFS='|' read -r manifest_workflow manifest_class; do
  [[ -z "$manifest_workflow" || "$manifest_workflow" == \#* ]] && continue
  manifest_out=$(route_prompt "pk:${manifest_workflow}")
  if [[ "$manifest_class" == "user-only" ]]; then
    assert_contains "$manifest_out" "Recommended Workflow: pk:${manifest_workflow}" "Manifest user-only '${manifest_workflow}' routes to itself"
    assert_contains "$manifest_out" "$USER_ONLY_LINE" "Manifest user-only '${manifest_workflow}' carries the user-only label"
  elif [[ "$manifest_class" == "model-invocable" ]]; then
    assert_not_contains "$manifest_out" "$USER_ONLY_LINE" "Manifest model-invocable '${manifest_workflow}' is not user-only"
  fi
done < "$MANIFEST"

STANDALONE_DIR=$(mktemp -d)
cp "$PK_ROUTE" "$STANDALONE_DIR/pk-route.sh"
STANDALONE_OUT=$(cd "$STANDALONE_DIR" && env -u AI_GATEWAY_API_KEY -u TYPESAFE_API_KEY bash "$STANDALONE_DIR/pk-route.sh" "pk:auto --full")
rm -rf "$STANDALONE_DIR"
assert_contains "$STANDALONE_OUT" "$USER_ONLY_LINE" "Standalone router copy needs no manifest or repo files"

# ------------------------------------------------------------------------------
# Test 20: W1.3 direct manifest parity guard and negative mutation tests
# ------------------------------------------------------------------------------
echo "Test 20: W1.3 direct manifest parity guard and negative mutation tests"
assert_manifest_guard_ok "$PK_ROUTE" "$MANIFEST" "Embedded user-only set matches canonical manifest"
AUTH_ROUTE_OUT=$(route_prompt "pk:auth")
assert_contains "$AUTH_ROUTE_OUT" "Recommended Workflow: pk:route" "pk:auth currently routes to pk:route"

PARITY_TMP=$(mktemp -d)
PARITY_ROUTER_MUT="$PARITY_TMP/pk-route-mut.sh"
PARITY_MANIFEST_MUT="$PARITY_TMP/manifest-mut.txt"

sed "s/^USER_ONLY_WORKFLOWS=.*/USER_ONLY_WORKFLOWS=' auto commit onboard pr '/" "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "MISSING router user-only workflow ship" "Missing embedded user-only ship fails guard"

sed "s/^USER_ONLY_WORKFLOWS=.*/USER_ONLY_WORKFLOWS=' auto bogus commit onboard pr ship '/" "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "EXTRA router user-only workflow bogus" "Extra embedded workflow fails guard"

sed "s/^USER_ONLY_WORKFLOWS=.*/USER_ONLY_WORKFLOWS=' auto auth commit onboard pr ship '/" "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "RECLASSIFIED router user-only workflow auth" "Adding auth to embedded user-only list fails guard"
AUTH_MUT_OUT=$(env -u AI_GATEWAY_API_KEY -u TYPESAFE_API_KEY bash "$PARITY_ROUTER_MUT" "pk:auth")
assert_contains "$AUTH_MUT_OUT" "Recommended Workflow: pk:route" "Mutated auth router still routes pk:auth to pk:route"
assert_not_contains "$AUTH_MUT_OUT" "$USER_ONLY_LINE" "Mutated auth router still emits no user-only label for pk:auth"
cp "$PK_ROUTE" "$PARITY_ROUTER_MUT"
printf '\nUSER_ONLY_WORKFLOWS+='\'' auth '\''\n' >> "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "MALFORMED router: expected exactly one" "Appending auth to embedded user-only declaration fails guard"
cp "$PK_ROUTE" "$PARITY_ROUTER_MUT"
printf "\nexport USER_ONLY_WORKFLOWS=' auto auth commit onboard pr ship '\n" >> "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "MALFORMED router: expected exactly one" "Appending exported auth assignment fails guard"
sed "s/^USER_ONLY_WORKFLOWS=.*/export USER_ONLY_WORKFLOWS=' auto commit onboard pr ship '/" "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "MALFORMED router declaration" "Noncanonical exported declaration fails guard"

sed "s/^USER_ONLY_WORKFLOWS=.*/USER_ONLY_WORKFLOWS=' auto auto commit onboard pr ship '/" "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "DUPLICATE router workflow auto" "Duplicate embedded workflow fails guard"

sed "s/^USER_ONLY_WORKFLOWS=.*/USER_ONLY_WORKFLOWS=' auto bad! commit onboard pr ship '/" "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "MALFORMED router entry: bad!" "Malformed embedded entry fails guard"

sed 's/^USER_ONLY_WORKFLOWS=.*/USER_ONLY_WORKFLOWS=" auto commit onboard pr ship "/' "$PK_ROUTE" > "$PARITY_ROUTER_MUT"
assert_manifest_guard_fails "$PARITY_ROUTER_MUT" "$MANIFEST" "MALFORMED router declaration" "Malformed embedded declaration fails guard"

cp "$MANIFEST" "$PARITY_MANIFEST_MUT"
printf '\nbroken manifest row\n' >> "$PARITY_MANIFEST_MUT"
assert_manifest_guard_fails "$PK_ROUTE" "$PARITY_MANIFEST_MUT" "MALFORMED manifest line" "Malformed manifest row fails guard"

sed 's/^auth|model-invocable$/auth|bogus-class/' "$MANIFEST" > "$PARITY_MANIFEST_MUT"
assert_manifest_guard_fails "$PK_ROUTE" "$PARITY_MANIFEST_MUT" "MALFORMED manifest line" "Malformed manifest class fails guard"

cp "$MANIFEST" "$PARITY_MANIFEST_MUT"
printf '\nauto|user-only\n' >> "$PARITY_MANIFEST_MUT"
assert_manifest_guard_fails "$PK_ROUTE" "$PARITY_MANIFEST_MUT" "DUPLICATE manifest workflow auto" "Duplicate manifest row fails guard"

sed 's/^ship|user-only$/ship|model-invocable/' "$MANIFEST" > "$PARITY_MANIFEST_MUT"
assert_manifest_guard_fails "$PK_ROUTE" "$PARITY_MANIFEST_MUT" "RECLASSIFIED router user-only workflow ship" "Reclassified manifest workflow fails guard"

sed '/^pr|user-only$/d' "$MANIFEST" > "$PARITY_MANIFEST_MUT"
assert_manifest_guard_fails "$PK_ROUTE" "$PARITY_MANIFEST_MUT" "EXTRA router user-only workflow pr" "Missing manifest user-only row fails guard"

rm -rf "$PARITY_TMP"

# ------------------------------------------------------------------------------
# #594 FP/FN Report
# ------------------------------------------------------------------------------
# Bounded, table-driven classification report over the #594 fixture set only.
# This is NOT a claim of universal correctness over unrestricted input.
#
# Expected defects this batch fixes (must be gone once the router lands):
#   * FP: `What is a breaking change?` was over-classified L2 (want L0)
#   * FN: `Add an optional field to the public REST response` was
#         under-classified L1 (want L2)
#
# Verdict rule (ordinal): observed < expected -> FN, observed > expected -> FP,
# observed == expected -> TP. Any remaining FP or FN fails the suite.
echo ""
echo "=== #594 Classification FP/FN Report ==="

FPFN_FIXTURES=(
  "3|Ship the v2.0 release candidate"
  "3|Apply the critical security patch for CVE-2026-1234"
  "3|Roll out the high-impact public API contract change to billing"
  "2|Add an optional field to the public REST response"
  "2|Migrate the users table with a new index"
  "2|Implement OAuth login"
  "0|Explain how our API versioning works"
  "0|What is a breaking change?"
  "0|Fix a typo in the API docs"
  "1|This is urgent"
  "1|This is important"
  "1|Major refactor of the parser"
)

FP_TOTAL=0
FN_TOTAL=0
for fpfn_row in "${FPFN_FIXTURES[@]}"; do
  expected_level="${fpfn_row%%|*}"
  fpfn_prompt="${fpfn_row#*|}"
  fpfn_out=$(route_prompt "$fpfn_prompt" 2>/dev/null || true)
  observed_level=$(extract_level "$fpfn_out")

  if [[ "$observed_level" == "?" ]]; then
    verdict="FN"
  elif [[ "$observed_level" -eq "$expected_level" ]]; then
    verdict="TP"
  elif [[ "$observed_level" -lt "$expected_level" ]]; then
    verdict="FN"
  else
    verdict="FP"
  fi

  case "$verdict" in
    TP) printf '  [TP] observed L%s == expected L%s : %s\n' "$observed_level" "$expected_level" "$fpfn_prompt" ;;
    FP) FP_TOTAL=$((FP_TOTAL + 1)); printf '  [FP] observed L%s >  expected L%s : %s\n' "$observed_level" "$expected_level" "$fpfn_prompt" ;;
    FN) FN_TOTAL=$((FN_TOTAL + 1)); printf '  [FN] observed L%s <  expected L%s : %s\n' "$observed_level" "$expected_level" "$fpfn_prompt" ;;
  esac
done

echo "  #594 FP total: $FP_TOTAL, FN total: $FN_TOTAL"
if [[ $((FP_TOTAL + FN_TOTAL)) -gt 0 ]]; then
  echo "  [FAIL] #594 FP/FN report: $FP_TOTAL false positive(s), $FN_TOTAL false negative(s) remain"
  FAILED=$((FAILED + FP_TOTAL + FN_TOTAL))
else
  echo "  [PASS] #594 FP/FN report: zero false positives, zero false negatives"
  PASSED=$((PASSED + 1))
fi

# ------------------------------------------------------------------------------
# Summary
# ------------------------------------------------------------------------------
echo ""
echo "=== Test Summary: $PASSED passed, $FAILED failed ==="
if [[ $FAILED -gt 0 ]]; then
  exit 1
fi

echo "ALL CONTRACT TESTS PASSED WITH 0% UNSAFE UNDERCLASSIFICATIONS."
exit 0
