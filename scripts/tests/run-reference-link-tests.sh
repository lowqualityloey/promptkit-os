#!/usr/bin/env bash
# Reference-link regression harness (Bash): proves validate-references.sh
# resolves reader-facing markdown links, anchors, HTML anchors, Unicode and
# percent-encoded fragments, script targets, and markdown structure (inline
# code, backtick/tilde fences, comments), honors historical source exemptions
# without exempting active sources or historical targets, skips placeholders
# and absolute/external targets, and fails closed on broken links/anchors,
# including explicit mutation checks for anchor and script-link failures.
# Run from repository root: bash scripts/tests/run-reference-link-tests.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VALIDATOR="$REPO_ROOT/scripts/validate-references.sh"

PASS_COUNT=0
FAIL_COUNT=0
FIXTURE_BASE="$(mktemp -d)"
# Put the fixture root under a .worktrees ancestor so a full-path typo filter
# would skip scanning it while a correct root-relative component filter still scans it.
FIXTURE_ROOT="$FIXTURE_BASE/.worktrees/fixture"
trap 'rm -rf "$FIXTURE_BASE"' EXIT
mkdir -p "$FIXTURE_ROOT"

echo ""
echo "🔗 Running validate-references Link-Resolution Tests (Bash)"
echo "==========================================================="

# Seed the fixture root with the real content directories so the validator's
# completeness checks pass and only link/anchor resolution is under test.
for dir in workflows protocols templates activities; do
    cp -R "$REPO_ROOT/$dir" "$FIXTURE_ROOT/$dir"
done
# Minimal stubs for the cross-tree targets the copied workflow files link to, so
# the fixture stays small (fast) and only reference resolution is under test.
mkdir -p "$FIXTURE_ROOT/docs/adrs" "$FIXTURE_ROOT/docs/internal" "$FIXTURE_ROOT/docs/recipes" "$FIXTURE_ROOT/docs/stacks" \
         "$FIXTURE_ROOT/docs/specs" "$FIXTURE_ROOT/docs/archive" "$FIXTURE_ROOT/docs/references" \
         "$FIXTURE_ROOT/notes" "$FIXTURE_ROOT/scripts"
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
printf '# Fixture stub\n\n## Section Rhythm Patterns\n' > "$FIXTURE_ROOT/docs/references/design-system-reference.md"
printf '# Fixture stub\n\n## Canonical Artifact Contract\n' > "$FIXTURE_ROOT/docs/WORKFLOW-MAP.md"
printf '# Fixture stub\n\n## 5e. The Human-Only Shell Guard (Claude Code pilot)\n' > "$FIXTURE_ROOT/docs/ENFORCEMENT.md"

# Permanent fixture targets used by the positive/negative cases.
cat > "$FIXTURE_ROOT/docs/anchor-target.md" <<'MD'
# Anchor Target

## Duplicate Heading
## Duplicate Heading
<a id="Explicit-ID"></a>
<a name="legacy-name"></a>
## Café — Unicode
## 日本語
## Host Compatibility — Live Conformance
## Uppercase Slug
MD
cat > "$FIXTURE_ROOT/docs/archive/historical-target.md" <<'MD'
# Historical Target

## Archived Section
<a id="Archive-ID"></a>
MD
printf '#!/usr/bin/env bash\necho fixture\n' > "$FIXTURE_ROOT/scripts/fixture-target.sh"
printf 'Write-Output "fixture"\n' > "$FIXTURE_ROOT/scripts/fixture-target.ps1"
printf 'console.log("fixture");\n' > "$FIXTURE_ROOT/scripts/fixture-target.mjs"

# Targets used to prove lazy anchor indexing (one outside the source scan set).
mkdir -p "$FIXTURE_ROOT/benchmarks"
cat > "$FIXTURE_ROOT/benchmarks/lazy-target.md" <<'MD'
# Lazy Target

## Fresh Section
## Repeated Lazy Heading
## Repeated Lazy Heading
<a id="Lazy-Explicit-ID"></a>
<a name="lazy-explicit-name"></a>
MD
cat > "$FIXTURE_ROOT/docs/unreferenced-target.md" <<'MD'
# Unreferenced Target

## Existing Heading
MD
cat > "$FIXTURE_ROOT/docs/archive/lazy-historical-target.md" <<'MD'
# Lazy Historical Target

## Archived Lazy Section
<a id="Lazy-Archive-ID"></a>
MD
cat > "$FIXTURE_ROOT/docs/unicode-slug-target.md" <<'MD'
# Unicode Slug Target

## Café
## κόσμος
MD
cat > "$FIXTURE_ROOT/docs/code-slug-target.md" <<'MD'
# Code Slug Target

## `__bold__`
## `A &amp; B`
MD
cat > "$FIXTURE_ROOT/docs/unsupported-unicode-target.md" <<'MD'
# Unsupported Unicode Target

## ԱԲ
MD
printf '# Invalid UTF8 Target\n\n## Bad \xff Heading\n' > "$FIXTURE_ROOT/docs/invalid-utf8-target.md"
cat > "$FIXTURE_ROOT/docs/slug-target.md" <<'MD'
# Slug Target

## Alpha
## Alpha-1
## Alpha
## _Hello_ world
## foo_bar
## _private
## _foo_bar
## __bold__
## A &amp; B
MD

pass() {
    echo "  ✅ PASS: $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    echo "  ❌ FAIL: $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

# run_case <description> <expectation: fail|pass> <search-token> [locale]
run_case() {
    local description="$1"
    local expectation="$2"
    local token="$3"
    local locale="${4:-}"
    local output status

    if [ -n "$locale" ]; then
        output="$(LC_ALL="$locale" bash "$VALIDATOR" "$FIXTURE_ROOT" 2>&1)"
    else
        output="$(bash "$VALIDATOR" "$FIXTURE_ROOT" 2>&1)"
    fi
    status=$?

    if [ "$expectation" = "fail" ]; then
        if [ "$status" -ne 0 ] && printf '%s' "$output" | grep -q "$token"; then
            pass "$description"
        else
            fail "$description (exit=$status, token '$token' not reported)"
            printf '%s\n' "$output" | grep -E "BROKEN|MISSING" | head -n 5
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

fixture_file="$FIXTURE_ROOT/docs/link-fixture.md"
anchor_target="$FIXTURE_ROOT/docs/anchor-target.md"
historic_file="$FIXTURE_ROOT/docs/archive/historic-fixture.md"

# Case 1: root-relative link in docs/ (the pre-fix MAXIMS class) must fail.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Root-relative link: [route](workflows/route.md)
MD
run_case "Root-relative docs link fails closed" "fail" "BROKEN LINK"

# Case 2: same link written relative to the source file must pass.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Resolved link: [route](../workflows/route.md)
MD
run_case "Relative ../ link resolves" "pass" ""

# Case 3: broken links inside inline code spans (single and double backticks) are ignored.
cat > "$fixture_file" <<'MD'
# Link Fixture

For example, `[CHECK-123](../tests/checks.md#CHECK-123)` and ``[bad](missing-inline.md#nope)`` are illustrative.
MD
run_case "Inline code examples are ignored" "pass" ""

# Case 4: placeholder target is skipped.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Report path: [review](../reviews/<review-slug>.md)
MD
run_case "Placeholder link target is skipped" "pass" ""

# Case 5: historical source records are exempt; active links into historical targets are not.
cat > "$historic_file" <<'MD'
# Historic Fixture

- Legacy link: [gone](../tasks/TASK-1999-01-01-removed.md)
MD
rm -f "$fixture_file"
run_case "Historical source record exempt from link resolution" "pass" ""
rm -f "$historic_file"

# Case 6: removing the broken historic file restores a clean tree; external/anchor-only pass.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Absolute target: [site](https://example.com/docs/page.md)
- Anchor-only target: [top](#link-fixture)
MD
run_case "External and anchor-only targets resolve" "pass" ""

# Case 7: removing a newly required template from the completeness list must fail.
rm -f "$FIXTURE_ROOT/templates/execution-scope-change-template.md"
run_case "Missing execution-scope-change template fails closed" "fail" "MISSING"

# Case 8: removing the other newly required template must fail.
cp "$REPO_ROOT/templates/execution-scope-change-template.md" "$FIXTURE_ROOT/templates/execution-scope-change-template.md"
rm -f "$FIXTURE_ROOT/templates/friction-evaluation-template.md"
run_case "Missing friction-evaluation template fails closed" "fail" "MISSING"

# Case 9: a warning-only tree (orphaned pk: trigger) exits 0 by default and 1 under --strict.
cp "$REPO_ROOT/templates/friction-evaluation-template.md" "$FIXTURE_ROOT/templates/friction-evaluation-template.md"
cat > "$fixture_file" <<'MD'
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
rm -f "$fixture_file"

# Case 10: multiple links on one line, including duplicate-heading suffixes and same-file anchor.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Multiple: [one](anchor-target.md#duplicate-heading) and [two](anchor-target.md#duplicate-heading-1) and [three](anchor-target.md#Explicit-ID) and [same](#link-fixture)
MD
run_case "Multiple links on one line resolve, including duplicate suffix and same-file anchor" "pass" ""

# Case 11: a duplicate-heading suffix beyond the actual duplicate count fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Missing duplicate suffix: [dup](anchor-target.md#duplicate-heading-2)
MD
run_case "Missing duplicate-heading suffix fails" "fail" "BROKEN ANCHOR"

# Case 12: same-file missing anchor fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Missing same-file anchor: [missing](#missing-heading)
MD
run_case "Missing same-file anchor fails" "fail" "BROKEN ANCHOR"

# Case 13: explicit HTML id and name anchors resolve.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [id](anchor-target.md#Explicit-ID) and [name](anchor-target.md#legacy-name)
MD
run_case "Explicit HTML id and name anchors resolve" "pass" ""

# Case 14: anchor matching is case-sensitive and consistent across shells.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Wrong-case explicit id: [id](anchor-target.md#explicit-id)
MD
run_case "Explicit HTML anchor wrong case fails" "fail" "BROKEN ANCHOR"

cat > "$fixture_file" <<'MD'
# Link Fixture

- Wrong-case heading slug: [slug](anchor-target.md#Uppercase-Slug)
MD
run_case "Heading slug wrong case fails" "fail" "BROKEN ANCHOR"

cat > "$fixture_file" <<'MD'
# Link Fixture

- Lowercase heading slug: [slug](anchor-target.md#uppercase-slug)
MD
run_case "Heading slug lowercase fragment resolves" "pass" ""

# Case 15: Unicode and percent-encoded fragments resolve after decoding.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [unicode](anchor-target.md#caf%C3%A9--unicode) and [direct](anchor-target.md#café--unicode) and [jp](anchor-target.md#%E6%97%A5%E6%9C%AC%E8%AA%9E) and [jp-direct](anchor-target.md#日本語)
MD
run_case "Unicode and percent-encoded fragments resolve" "pass" ""

cat > "$fixture_file" <<'MD'
# Link Fixture

- Missing unicode anchor: [bad](anchor-target.md#caf%C3%A9--missing)
MD
run_case "Missing percent-encoded anchor fails" "fail" "BROKEN ANCHOR"

# Case 16: backtick and tilde fences hide links, anchors and references.
cat > "$fixture_file" <<'MD'
# Link Fixture

```markdown
[bad](missing-fenced.md#nope)
## Fake Heading
.promptkit/templates/missing-fenced.md
```

~~~
[bad](../scripts/missing-tilde.mjs)
~~~

[top](#link-fixture)
MD
run_case "Backtick and tilde fences hide links, headings and references" "pass" ""

# Case 17: HTML comments hide links and headings; a commented heading is not an anchor.
cat > "$fixture_file" <<'MD'
# Link Fixture

<!-- [bad](missing-comment.md#nope)
## Hidden Heading
-->

[top](#link-fixture)
MD
run_case "HTML comments hide links and headings" "pass" ""

cat > "$fixture_file" <<'MD'
# Link Fixture

<!--
## Hidden Heading
-->
[hidden](#hidden-heading)
MD
run_case "Heading inside HTML comment is not indexed" "fail" "BROKEN ANCHOR"

# Case 18: valid .md/.sh/.ps1/.mjs file targets resolve (with and without script fragments).
cat > "$fixture_file" <<'MD'
# Link Fixture

- [md](anchor-target.md)
- [sh](../scripts/fixture-target.sh)
- [shline](../scripts/fixture-target.sh#L1)
- [ps1](../scripts/fixture-target.ps1)
- [mjs](../scripts/fixture-target.mjs)
MD
run_case "Valid .md/.sh/.ps1/.mjs targets resolve" "pass" ""

# Cases 19-22: missing file targets fail for each supported extension.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [md](missing-target.md)
MD
run_case "Missing .md target fails" "fail" "BROKEN LINK"

cat > "$fixture_file" <<'MD'
# Link Fixture

- [sh](../scripts/missing-target.sh)
MD
run_case "Missing .sh target fails" "fail" "BROKEN LINK"

cat > "$fixture_file" <<'MD'
# Link Fixture

- [ps1](../scripts/missing-target.ps1)
MD
run_case "Missing .ps1 target fails" "fail" "BROKEN LINK"

cat > "$fixture_file" <<'MD'
# Link Fixture

- [mjs](../scripts/missing-target.mjs)
MD
run_case "Missing .mjs target fails" "fail" "BROKEN LINK"

# Case 23: active documentation links into historical targets validate the file and anchor.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [archive](archive/historical-target.md#archived-section) and [archive-id](archive/historical-target.md#Archive-ID)
MD
run_case "Active link into historical target validates anchor" "pass" ""

# Case 24: active documentation link into a historical target with a missing anchor fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [archive](archive/historical-target.md#missing-archive-anchor)
MD
run_case "Active link to missing historical-target anchor fails" "fail" "BROKEN ANCHOR"

# Case 25: active documentation link to a missing historical file fails (no blanket exemption).
cat > "$fixture_file" <<'MD'
# Link Fixture

- [archive](archive/missing-historical-target.md)
MD
run_case "Active link to missing historical target fails" "fail" "BROKEN LINK"

# Case 26: plain missing .promptkit/templates reference still fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Missing template reference: .promptkit/templates/missing-template.md
MD
run_case "Missing .promptkit/templates reference fails" "fail" "BROKEN"

# Case 27: mutation check - break a heading anchor and prove validation fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Anchor mutation target: [dup](anchor-target.md#duplicate-heading)
MD
cp "$anchor_target" "$anchor_target.bak"
run_case "Anchor mutation pre-state passes" "pass" ""
sed 's/^## Duplicate Heading$/## Duplicate Renamed/' "$anchor_target.bak" > "$anchor_target"
run_case "Anchor mutation (renamed heading) fails" "fail" "BROKEN ANCHOR"
mv "$anchor_target.bak" "$anchor_target"

# Case 28: mutation check - remove a linked script and prove validation fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Script mutation target: [mjs](../scripts/fixture-target.mjs)
MD
run_case "Script link mutation pre-state passes" "pass" ""
mv "$FIXTURE_ROOT/scripts/fixture-target.mjs" "$FIXTURE_ROOT/scripts/fixture-target.mjs.bak"
run_case "Script link mutation (missing .mjs target) fails" "fail" "BROKEN LINK"
mv "$FIXTURE_ROOT/scripts/fixture-target.mjs.bak" "$FIXTURE_ROOT/scripts/fixture-target.mjs"

# Case 29: newly introduced fragment target outside the source scan set resolves on first lookup.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [new target](../benchmarks/lazy-target.md#fresh-section)
MD
run_case "Newly introduced fragment target resolves on first lazy lookup" "pass" ""

# Case 30: missing anchor in a previously unreferenced target fails on first lookup.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [missing](unreferenced-target.md#missing-unreferenced-anchor)
MD
run_case "Missing anchor in previously unreferenced file fails" "fail" "BROKEN ANCHOR"

# Case 31: multiple fragments sharing one cached target resolve.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [one](../benchmarks/lazy-target.md#fresh-section) and [two](../benchmarks/lazy-target.md#repeated-lazy-heading) and [three](../benchmarks/lazy-target.md#repeated-lazy-heading-1)
MD
run_case "Multiple fragments sharing one cached target resolve" "pass" ""

# Case 32: duplicate headings and explicit HTML id/name anchors resolve on lazy lookup.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [dup](../benchmarks/lazy-target.md#repeated-lazy-heading) and [dup1](../benchmarks/lazy-target.md#repeated-lazy-heading-1) and [id](../benchmarks/lazy-target.md#Lazy-Explicit-ID) and [name](../benchmarks/lazy-target.md#lazy-explicit-name)
MD
run_case "Duplicate headings and explicit HTML anchors resolve on lazy lookup" "pass" ""

# Case 33: active documentation linking to a historical target is validated on first lazy lookup.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [archive](archive/lazy-historical-target.md#archived-lazy-section) and [archive-id](archive/lazy-historical-target.md#Lazy-Archive-ID)
MD
run_case "Active link into historical target resolves via lazy index" "pass" ""

# Case 34: missing anchor in historical target fails via lazy lookup.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [archive](archive/lazy-historical-target.md#missing-lazy-archive-anchor)
MD
run_case "Missing anchor in historical target fails via lazy lookup" "fail" "BROKEN ANCHOR"

# Case 35: invalid anchor on first lookup of a target fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [first-miss](../benchmarks/lazy-target.md#missing-first-anchor)
MD
run_case "Invalid anchor on first lookup fails" "fail" "BROKEN ANCHOR"

# Case 36: valid first lookup caches target; invalid anchor on subsequent lookup still fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [valid-first](../benchmarks/lazy-target.md#fresh-section)
MD
run_case "Cached target pre-state passes" "pass" ""
cat > "$fixture_file" <<'MD'
# Link Fixture

- [valid-first](../benchmarks/lazy-target.md#fresh-section)
- [invalid-second](../benchmarks/lazy-target.md#missing-second-anchor)
MD
run_case "Invalid anchor on subsequent lookup of cached target fails" "fail" "BROKEN ANCHOR"

# Case 37: typo scan is root-relative; a repository-root typo is detected even
# though the fixture root sits under a .worktrees ancestor.
printf '# Link Fixture\n' > "$fixture_file"
TYPO_PROBE_TEXT="i"
TYPO_PROBE_TEXT+=" nit.ps1"
printf '%s\n' "$TYPO_PROBE_TEXT" > "$FIXTURE_ROOT/setup-typo-probe.txt"
run_case "Setup typo at repository root is detected despite .worktrees ancestor" "fail" "Setup typo found"
rm -f "$FIXTURE_ROOT/setup-typo-probe.txt"

# Case 38: concrete workflow reference inside inline code still fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Inline workflow reference: `.promptkit/workflows/missing-inline-workflow.md`
MD
run_case "Concrete workflow reference inside inline code fails" "fail" "Missing: workflows/missing-inline-workflow.md"

# Case 39: concrete template reference inside inline code still fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Inline template reference: `.promptkit/templates/missing-inline-template.md`
MD
run_case "Concrete template reference inside inline code fails" "fail" "Missing: templates/missing-inline-template.md"

# Case 40: concrete protocol reference inside inline code still fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Inline protocol reference: `.promptkit/protocols/missing-inline-protocol.md`
MD
run_case "Concrete protocol reference inside inline code fails" "fail" "Missing: protocols/missing-inline-protocol.md"

# Case 41: relative template reference inside inline code still fails.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Inline relative template reference: `templates/missing-inline-relative.md`
MD
run_case "Relative template reference inside inline code fails" "fail" "Missing: templates/missing-inline-relative.md"

# Case 42: existing concrete references inside inline code still resolve.
cat > "$fixture_file" <<'MD'
# Link Fixture

- Existing concrete: `.promptkit/workflows/route.md` and `.promptkit/templates/agent-directive-template.md` and `.promptkit/protocols/setup.md`
- Existing relative: `templates/agent-directive-template.md`
MD
run_case "Existing concrete references inside inline code resolve" "pass" ""

# Case 43: a single-backtick inline code span containing <!-- does not open a comment.
cat > "$fixture_file" <<'MD'
# Link Fixture

Write `<!--` to start.

[Missing document](absent.md)
MD
run_case "Single-backtick <!-- inside inline code does not hide later link" "fail" "BROKEN LINK"

# Case 44: a multiple-backtick inline code span containing <!-- does not open a comment.
cat > "$fixture_file" <<'MD'
# Link Fixture

Write ``<!--`` to start.

[Missing document](absent-two.md)
MD
run_case "Multiple-backtick <!-- inside inline code does not hide later link" "fail" "BROKEN LINK"

# Case 45: legitimate comments, inline code delimiters and fenced content compose correctly.
cat > "$fixture_file" <<'MD'
# Link Fixture

Single `<!--` and double ``<!--`` and inline `-->` stay literal.
Legitimate comment: <!-- [bad](missing-in-comment.md) -->

```markdown
`<!--`
[bad](missing-in-fence.md)
```

[top](#link-fixture)
MD
run_case "Inline comment literals, legitimate comments and fences compose" "pass" ""

# Case 46: percent-encoded Café anchor resolves under both C and UTF-8 locales.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [unicode percent](unicode-slug-target.md#caf%C3%A9) and [unicode direct](unicode-slug-target.md#café)
MD
run_case "Percent-encoded Café anchor resolves under LC_ALL=C" "pass" "" "C"
run_case "Percent-encoded Café anchor resolves under LC_ALL=C.UTF-8" "pass" "" "C.UTF-8"

# Case 47: truncated #caf fails under both C and UTF-8 locales.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [truncated unicode](unicode-slug-target.md#caf)
MD
run_case "Truncated Café slug fails under LC_ALL=C" "fail" "BROKEN ANCHOR" "C"
run_case "Truncated Café slug fails under LC_ALL=C.UTF-8" "fail" "BROKEN ANCHOR" "C.UTF-8"

# Case 48: heading collisions allocate unique suffixes against all emitted slugs.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [a](slug-target.md#alpha) and [a1](slug-target.md#alpha-1) and [a2](slug-target.md#alpha-2)
MD
run_case "Heading collisions allocate alpha, alpha-1 and alpha-2" "pass" ""

cat > "$fixture_file" <<'MD'
# Link Fixture

- [a3](slug-target.md#alpha-3)
MD
run_case "Heading collision suffix beyond last duplicate fails" "fail" "BROKEN ANCHOR"

# Case 49: underscore emphasis is stripped while literal identifier underscores remain.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [emphasis](slug-target.md#hello-world) and [identifier](slug-target.md#foo_bar)
MD
run_case "Underscore emphasis slug and literal identifier underscore resolve" "pass" ""

cat > "$fixture_file" <<'MD'
# Link Fixture

- [raw emphasis](slug-target.md#_hello_-world)
MD
run_case "Raw underscore emphasis slug fails" "fail" "BROKEN ANCHOR"

# Case 50: HTML entities decode before slugging, keeping literal ampersand handling.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [amp](slug-target.md#a--b)
MD
run_case "HTML entity heading slug resolves as a--b" "pass" ""

cat > "$fixture_file" <<'MD'
# Link Fixture

- [bad amp](slug-target.md#a-amp-b)
MD
run_case "Unreplaced HTML entity slug fails" "fail" "BROKEN ANCHOR"

# Case 51: unmatched leading underscores stay literal; paired emphasis is stripped.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [private](slug-target.md#_private) and [foo](slug-target.md#_foo_bar) and [bold](slug-target.md#bold)
MD
run_case "Unmatched leading underscores stay literal and paired emphasis is stripped" "pass" ""

cat > "$fixture_file" <<'MD'
# Link Fixture

- [stripped private](slug-target.md#private)
MD
run_case "Stripped unmatched leading underscore slug fails" "fail" "BROKEN ANCHOR"

# Case 52 (Bash-specific): unreferenced unsupported Unicode heading does not abort validation.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [target](unreferenced-target.md#existing-heading)
MD
run_case "Unreferenced unsupported Unicode heading does not abort validation" "pass" ""

# Case 53 (Bash-specific): referenced unsupported heading fails explicitly with file and line.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [unsupported](unsupported-unicode-target.md#ԱԲ)
MD
run_case "Referenced unsupported Unicode heading fails explicitly with file and line" "fail" "unsupported-unicode-target.md:3: unsupported Unicode codepoint"

# Case 54 (Bash-specific): unreferenced invalid UTF-8 heading does not abort validation.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [target](unreferenced-target.md#existing-heading)
MD
run_case "Unreferenced invalid UTF-8 heading does not abort validation" "pass" ""

# Case 55 (Bash-specific): referenced invalid UTF-8 heading fails with file and line.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [invalid utf8](invalid-utf8-target.md#bad)
MD
run_case "Referenced invalid UTF-8 heading fails explicitly with file and line" "fail" "invalid-utf8-target.md:3: invalid UTF-8 in heading"

# Case 56: literal inline-code heading preserves paired underscores.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [code bold](code-slug-target.md#__bold__) and [code amp](code-slug-target.md#a-amp-b)
MD
run_case "Inline-code heading preserves underscores and entity text" "pass" ""

# Case 55: inline-code heading rejects emphasis-stripped slug.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [stripped code bold](code-slug-target.md#bold)
MD
run_case "Inline-code heading rejects emphasis-stripped slug" "fail" "BROKEN ANCHOR"

# Case 56: inline-code heading keeps entity text undecoded.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [decoded code amp](code-slug-target.md#a--b)
MD
run_case "Inline-code heading rejects HTML-decoded entity slug" "fail" "BROKEN ANCHOR"

# Case 57: Greek final sigma is preserved and does not normalize to non-final sigma.
cat > "$fixture_file" <<'MD'
# Link Fixture

- [greek direct](unicode-slug-target.md#κόσμος)
MD
run_case "Greek final sigma anchor resolves under LC_ALL=C" "pass" "" "C"
run_case "Greek final sigma anchor resolves under LC_ALL=C.UTF-8" "pass" "" "C.UTF-8"

cat > "$fixture_file" <<'MD'
# Link Fixture

- [greek mismatch](unicode-slug-target.md#κόσμοσ)
MD
run_case "Greek non-final sigma slug fails under LC_ALL=C" "fail" "BROKEN ANCHOR" "C"
run_case "Greek non-final sigma slug fails under LC_ALL=C.UTF-8" "fail" "BROKEN ANCHOR" "C.UTF-8"

# Final cleanup of per-case fixture source.
rm -f "$fixture_file" "$historic_file" "$anchor_target.bak"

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
