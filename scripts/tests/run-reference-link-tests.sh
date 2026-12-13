#!/usr/bin/env bash
# Reference-link regression harness (Bash): proves validate-references.sh
# resolves reader-facing markdown links, honors historical exemptions, skips
# placeholders and inline code examples, and fails closed on a broken link.
# Run from repository root: bash scripts/tests/run-reference-link-tests.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VALIDATOR="$REPO_ROOT/scripts/validate-references.sh"

PASS_COUNT=0
FAIL_COUNT=0
FIXTURE_ROOT="$(mktemp -d)"
trap 'rm -rf "$FIXTURE_ROOT"' EXIT

echo ""
echo "🔗 Running validate-references Link-Resolution Tests (Bash)"
echo "==========================================================="

# Seed the fixture root with the real content directories so the validator's
# completeness checks pass and only link resolution is under test.
for dir in workflows protocols templates activities; do
    cp -R "$REPO_ROOT/$dir" "$FIXTURE_ROOT/$dir"
done
# Minimal stubs for the cross-tree targets the copied workflow files link to, so
# the fixture stays small (fast) and only link resolution is under test.
mkdir -p "$FIXTURE_ROOT/docs/adrs" "$FIXTURE_ROOT/docs/internal" "$FIXTURE_ROOT/docs/recipes" "$FIXTURE_ROOT/docs/stacks" \
         "$FIXTURE_ROOT/docs/specs" "$FIXTURE_ROOT/docs/archive" "$FIXTURE_ROOT/docs/references" "$FIXTURE_ROOT/notes"
for stub in \
    docs/BENCHMARKS.md docs/TURBO-WAVES-GUIDE.md docs/WORKFLOW-MAP.md docs/MAXIMS.md docs/ENFORCEMENT.md \
    docs/HOST-CONFORMANCE.md docs/specs/issue-884-release-status-manifest.md \
    docs/adrs/0002-workflow-lifecycle-policy.md docs/internal/release-evaluation.md \
    docs/recipes/auto-phrase-boundary-sheet.md docs/recipes/auto-wave-pause-resume.md \
    docs/recipes/auto-waves-preflight-checklist.md docs/recipes/websocket-realtime.md docs/recipes/state-management.md \
    docs/stacks/mobile-kmp.md docs/stacks/systems-java-spring.md docs/stacks/systems-csharp-dotnet.md \
    docs/stacks/database-postgres.md docs/stacks/database-mysql.md docs/stacks/deploy-aws.md docs/stacks/deploy-gcp.md \
    notes/learning-plan.md notes/progress-journal.md notes/skill-matrix.md docs/references/checkpoint-examples.md docs/references/route-matrix-reference.md docs/references/design-system-reference.md; do
    printf '# Fixture stub\n' > "$FIXTURE_ROOT/$stub"
done

pass() {
    echo "  ✅ PASS: $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    echo "  ❌ FAIL: $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

# run_case <description> <expectation: fail|pass> <search-token>
run_case() {
    local description="$1"
    local expectation="$2"
    local token="$3"
    local output status

    output="$(bash "$VALIDATOR" "$FIXTURE_ROOT" 2>&1)"
    status=$?

    if [ "$expectation" = "fail" ]; then
        if [ "$status" -ne 0 ] && printf '%s' "$output" | grep -q "$token"; then
            pass "$description"
        else
            fail "$description (exit=$status, token '$token' not reported)"
        fi
    else
        if [ "$status" -eq 0 ]; then
            pass "$description"
        else
            fail "$description (exit=$status)"
            printf '%s\n' "$output" | grep -E "BROKEN|MISSING" | head -n 5
        fi
    fi
}

# Case 1: root-relative link in docs/ (the pre-fix MAXIMS class) must fail.
cat > "$FIXTURE_ROOT/docs/link-fixture.md" <<'MD'
# Link Fixture

- Root-relative link: [route](workflows/route.md)
MD
run_case "Root-relative docs link fails closed" "fail" "BROKEN LINK"

# Case 2: same link written relative to the source file must pass.
cat > "$FIXTURE_ROOT/docs/link-fixture.md" <<'MD'
# Link Fixture

- Resolved link: [route](../workflows/route.md)
MD
run_case "Relative ../ link resolves" "pass" ""

# Case 3: broken link inside an inline code span is illustrative, not a target.
cat > "$FIXTURE_ROOT/docs/link-fixture.md" <<'MD'
# Link Fixture

For example, `[CHECK-123](../tests/checks.md#CHECK-123)` is stronger than a bare claim.
MD
run_case "Inline code example is ignored" "pass" ""

# Case 4: placeholder target is skipped.
cat > "$FIXTURE_ROOT/docs/link-fixture.md" <<'MD'
# Link Fixture

- Report path: [review](../reviews/<review-slug>.md)
MD
run_case "Placeholder link target is skipped" "pass" ""

# Case 5: historical records are exempt (same policy as the count drift guard).
cat > "$FIXTURE_ROOT/docs/archive/historic-fixture.md" <<'MD'
# Historic Fixture

- Legacy link: [gone](../tasks/TASK-1999-01-01-removed.md)
MD
rm -f "$FIXTURE_ROOT/docs/link-fixture.md"
run_case "Historical record exempt from link resolution" "pass" ""

# Case 6: removing the broken historic file restores a clean tree.
rm -f "$FIXTURE_ROOT/docs/archive/historic-fixture.md"
cat > "$FIXTURE_ROOT/docs/link-fixture.md" <<'MD'
# Link Fixture

- Absolute target: [site](https://example.com/docs/page.md)
- Anchor-only target: [top](#link-fixture)
MD
run_case "External and anchor-only targets are skipped" "pass" ""

# Case 7: removing a newly required template from the completeness list must fail.
rm -f "$FIXTURE_ROOT/templates/execution-scope-change-template.md"
run_case "Missing execution-scope-change template fails closed" "fail" "MISSING"

# Case 8: removing the other newly required template must fail.
cp "$REPO_ROOT/templates/execution-scope-change-template.md" "$FIXTURE_ROOT/templates/execution-scope-change-template.md"
rm -f "$FIXTURE_ROOT/templates/friction-evaluation-template.md"
run_case "Missing friction-evaluation template fails closed" "fail" "MISSING"

# Case 9: a warning-only tree (orphaned pk: trigger) exits 0 by default and 1 under --strict.
cp "$REPO_ROOT/templates/friction-evaluation-template.md" "$FIXTURE_ROOT/templates/friction-evaluation-template.md"
cat > "$FIXTURE_ROOT/docs/link-fixture.md" <<'MD'
# Link Fixture

- Orphaned trigger: `pk:nonexistent-workflow`
MD
warn_output="$(bash "$VALIDATOR" "$FIXTURE_ROOT" 2>&1)"; warn_status=$?
strict_output="$(bash "$VALIDATOR" "$FIXTURE_ROOT" --strict 2>&1)"; strict_status=$?
if [ "$warn_status" -eq 0 ] && printf '%s' "$warn_output" | grep -q "WARNING"; then
    pass "Warning-only tree exits 0 without --strict"
else
    fail "Warning-only tree should exit 0 with a WARNING without --strict (exit=$warn_status)"
fi
if [ "$strict_status" -eq 1 ] && printf '%s' "$strict_output" | grep -q "WARNING"; then
    pass "Warning-only tree exits 1 with --strict"
else
    fail "Warning-only tree should exit 1 with a WARNING under --strict (exit=$strict_status)"
fi
rm -f "$FIXTURE_ROOT/docs/link-fixture.md"

echo ""
echo "==========================================================="
echo "Reference-Link Harness Summary"
echo "Passed: $PASS_COUNT | Failed: $FAIL_COUNT"
echo "==========================================================="

if [ "$FAIL_COUNT" -gt 0 ]; then
    echo "❌ Reference-link harness failed."
    exit 1
fi

echo "✅ All reference-link tests passed successfully!"
exit 0
