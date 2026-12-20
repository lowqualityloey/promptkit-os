# Reference-link regression harness (PowerShell): mirrors
# run-reference-link-tests.sh, proving validate-references.ps1 resolves
# reader-facing markdown links, anchors, HTML anchors, Unicode and
# percent-encoded fragments, script targets, and markdown structure (inline
# code, backtick/tilde fences, comments), honors historical source exemptions
# without exempting active sources or historical targets, skips placeholders
# and absolute/external targets, and fails closed on broken links/anchors,
# including explicit mutation checks for anchor and script-link failures.
# Run from repository root: pwsh -NoProfile -File scripts/tests/run-reference-link-tests.ps1

$ErrorActionPreference = "Continue"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent (Split-Path -Parent $ScriptDir)
$Validator = Join-Path $RepoRoot "scripts/validate-references.ps1"

$script:PassCount = 0
$script:FailCount = 0
$FixtureBase = Join-Path ([System.IO.Path]::GetTempPath()) ("pk-ref-links-" + [System.Guid]::NewGuid().ToString("N"))
# Put the fixture root under a .worktrees ancestor so a full-path typo filter
# would skip scanning it while a correct root-relative component filter still scans it.
$FixtureRoot = Join-Path (Join-Path $FixtureBase ".worktrees") "fixture"

Write-Host "`n🔗 Running validate-references Link-Resolution Tests (PowerShell)" -ForegroundColor Cyan
Write-Host "==========================================================="

try {
    New-Item -ItemType Directory -Path $FixtureRoot -Force | Out-Null

    # Seed the fixture root with the real content directories so the validator's
    # completeness checks pass and only link/anchor resolution is under test.
    foreach ($dir in @("workflows", "protocols", "templates", "activities")) {
        Copy-Item -Path (Join-Path $RepoRoot $dir) -Destination (Join-Path $FixtureRoot $dir) -Recurse -Force
    }

    # Minimal stubs for the cross-tree targets the copied workflow files link to.
    foreach ($sub in @("docs/adrs", "docs/internal", "docs/recipes", "docs/stacks", "docs/specs", "docs/archive", "docs/references", "notes", "scripts")) {
        New-Item -ItemType Directory -Path (Join-Path $FixtureRoot $sub) -Force | Out-Null
    }
    $stubs = @(
        "docs/BENCHMARKS.md", "docs/TURBO-WAVES-GUIDE.md", "docs/WORKFLOW-MAP.md", "docs/MAXIMS.md", "docs/ENFORCEMENT.md",
        "docs/HOST-CONFORMANCE.md", "docs/specs/issue-884-release-status-manifest.md",
        "docs/adrs/0002-workflow-lifecycle-policy.md", "docs/internal/release-evaluation.md",
        "docs/recipes/auto-phrase-boundary-sheet.md", "docs/recipes/auto-wave-pause-resume.md",
        "docs/recipes/auto-waves-preflight-checklist.md", "docs/recipes/websocket-realtime.md", "docs/recipes/state-management.md",
        "docs/stacks/mobile-kmp.md", "docs/stacks/systems-java-spring.md", "docs/stacks/systems-csharp-dotnet.md",
        "docs/stacks/database-postgres.md", "docs/stacks/database-mysql.md", "docs/stacks/deploy-aws.md", "docs/stacks/deploy-gcp.md",
        "notes/learning-plan.md", "notes/progress-journal.md", "notes/skill-matrix.md", "docs/references/checkpoint-examples.md", "docs/references/route-matrix-reference.md", "docs/references/design-system-reference.md"
    )
    foreach ($stub in $stubs) {
        Set-Content -Path (Join-Path $FixtureRoot $stub) -Value "# Fixture stub" -NoNewline
    }
    Set-Content -Path (Join-Path $FixtureRoot "docs/references/design-system-reference.md") -Value "# Fixture stub`n`n## Section Rhythm Patterns" -NoNewline
    Set-Content -Path (Join-Path $FixtureRoot "docs/WORKFLOW-MAP.md") -Value "# Fixture stub`n`n## Canonical Artifact Contract" -NoNewline
    Set-Content -Path (Join-Path $FixtureRoot "docs/ENFORCEMENT.md") -Value "# Fixture stub`n`n## 5e. The Human-Only Shell Guard (Claude Code pilot)" -NoNewline

    # Permanent fixture targets used by the positive/negative cases.
    $anchorTarget = Join-Path $FixtureRoot "docs/anchor-target.md"
    $anchorTargetText = @'
# Anchor Target

## Duplicate Heading
## Duplicate Heading
<a id="Explicit-ID"></a>
<a name="legacy-name"></a>
## Café — Unicode
## 日本語
## Host Compatibility — Live Conformance
## Uppercase Slug
'@
    Set-Content -Path $anchorTarget -Value $anchorTargetText -Encoding utf8

    Set-Content -Path (Join-Path $FixtureRoot "docs/archive/historical-target.md") -Value "# Historical Target`n`n## Archived Section`n<a id=`"Archive-ID`"></a>" -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "scripts/fixture-target.sh") -Value "#!/usr/bin/env bash`necho fixture" -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "scripts/fixture-target.ps1") -Value "Write-Output `"fixture`"" -Encoding utf8
    $mjsTarget = Join-Path $FixtureRoot "scripts/fixture-target.mjs"
    Set-Content -Path $mjsTarget -Value "console.log(`"fixture`");" -Encoding utf8

    # Targets used to prove lazy anchor indexing (one outside the source scan set).
    $lazyTarget = Join-Path $FixtureRoot "benchmarks/lazy-target.md"
    New-Item -ItemType Directory -Path (Split-Path -Parent $lazyTarget) -Force | Out-Null
    Set-Content -Path $lazyTarget -Value @'
# Lazy Target

## Fresh Section
## Repeated Lazy Heading
## Repeated Lazy Heading
<a id="Lazy-Explicit-ID"></a>
<a name="lazy-explicit-name"></a>
'@ -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "docs/unreferenced-target.md") -Value "# Unreferenced Target`n`n## Existing Heading" -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "docs/archive/lazy-historical-target.md") -Value "# Lazy Historical Target`n`n## Archived Lazy Section`n<a id=`"Lazy-Archive-ID`"></a>" -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "docs/unicode-slug-target.md") -Value "# Unicode Slug Target`n`n## Café`n## κόσμος" -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "docs/code-slug-target.md") -Value @'
# Code Slug Target

## `__bold__`
## `A &amp; B`
'@ -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "docs/unsupported-unicode-target.md") -Value "# Unsupported Unicode Target`n`n## ԱԲ" -Encoding utf8
    Set-Content -Path (Join-Path $FixtureRoot "docs/slug-target.md") -Value @'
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
'@ -Encoding utf8

    function Invoke-Case {
        param(
            [string]$Description,
            [string]$Expectation,
            [string]$Token,
            [string]$Locale = ""
        )
        $oldLocale = $env:LC_ALL
        if ($Locale) { $env:LC_ALL = $Locale }
        try {
            $output = & pwsh -NoProfile -File $Validator -PromptKitDir $FixtureRoot 2>&1 | Out-String
            $status = $LASTEXITCODE
        } finally {
            if ($null -eq $oldLocale) {
                Remove-Item Env:LC_ALL -ErrorAction SilentlyContinue
            } else {
                $env:LC_ALL = $oldLocale
            }
        }

        if ($Expectation -eq "fail") {
            if (($status -ne 0) -and ($output -match [regex]::Escape($Token))) {
                Write-Host "  ✅ PASS: $Description" -ForegroundColor Green
                $script:PassCount++
            } else {
                Write-Host "  ❌ FAIL: $Description (exit=$status, token '$Token' not reported)" -ForegroundColor Red
                $script:FailCount++
                ($output -split "`n" | Where-Object { $_ -match "BROKEN|MISSING" } | Select-Object -First 5) | ForEach-Object { Write-Host "    $_" }
            }
        } else {
            if ($status -eq 0) {
                Write-Host "  ✅ PASS: $Description" -ForegroundColor Green
                $script:PassCount++
            } else {
                Write-Host "  ❌ FAIL: $Description (exit=$status)" -ForegroundColor Red
                $script:FailCount++
                ($output -split "`n" | Where-Object { $_ -match "BROKEN|MISSING" } | Select-Object -First 5) | ForEach-Object { Write-Host "    $_" }
            }
        }
    }

    $fixtureFile = Join-Path $FixtureRoot "docs/link-fixture.md"
    $historicFile = Join-Path $FixtureRoot "docs/archive/historic-fixture.md"
    function Write-Fixture {
        param([string]$Text)
        Set-Content -Path $fixtureFile -Value $Text -Encoding utf8
    }

    # Case 1: root-relative link in docs/ (the pre-fix MAXIMS class) must fail.
    Write-Fixture @'
# Link Fixture

- Root-relative link: [route](workflows/route.md)
'@
    Invoke-Case "Root-relative docs link fails closed" "fail" "BROKEN LINK"

    # Case 2: same link written relative to the source file must pass.
    Write-Fixture @'
# Link Fixture

- Resolved link: [route](../workflows/route.md)
'@
    Invoke-Case "Relative ../ link resolves" "pass" ""

    # Case 3: broken links inside inline code spans (single and double backticks) are ignored.
    Write-Fixture @'
# Link Fixture

For example, `[CHECK-123](../tests/checks.md#CHECK-123)` and ``[bad](missing-inline.md#nope)`` are illustrative.
'@
    Invoke-Case "Inline code examples are ignored" "pass" ""

    # Case 4: placeholder target is skipped.
    Write-Fixture @'
# Link Fixture

- Report path: [review](../reviews/<review-slug>.md)
'@
    Invoke-Case "Placeholder link target is skipped" "pass" ""

    # Case 5: historical source records are exempt; active links into historical targets are not.
    Set-Content -Path $historicFile -Value "# Historic Fixture`n`n- Legacy link: [gone](../tasks/TASK-1999-01-01-removed.md)" -Encoding utf8
    Remove-Item -Path $fixtureFile -Force
    Invoke-Case "Historical source record exempt from link resolution" "pass" ""
    Remove-Item -Path $historicFile -Force

    # Case 6: removing the broken historic file restores a clean tree; external/anchor-only pass.
    Write-Fixture @'
# Link Fixture

- Absolute target: [site](https://example.com/docs/page.md)
- Anchor-only target: [top](#link-fixture)
'@
    Invoke-Case "External and anchor-only targets resolve" "pass" ""

    # Case 7: removing a newly required template from the completeness list must fail.
    Remove-Item -Path (Join-Path $FixtureRoot "templates/execution-scope-change-template.md") -Force
    Invoke-Case "Missing execution-scope-change template fails closed" "fail" "MISSING"

    # Case 8: removing the other newly required template must fail.
    Copy-Item -Path (Join-Path $RepoRoot "templates/execution-scope-change-template.md") -Destination (Join-Path $FixtureRoot "templates/execution-scope-change-template.md") -Force
    Remove-Item -Path (Join-Path $FixtureRoot "templates/friction-evaluation-template.md") -Force
    Invoke-Case "Missing friction-evaluation template fails closed" "fail" "MISSING"

    # Case 9: a warning-only tree (orphaned pk: trigger) exits 0 by default and 1 under -Strict.
    Copy-Item -Path (Join-Path $RepoRoot "templates/friction-evaluation-template.md") -Destination (Join-Path $FixtureRoot "templates/friction-evaluation-template.md") -Force
    Write-Fixture @'
# Link Fixture

- Orphaned trigger: `pk:nonexistent-workflow`
'@
    $warnOutput = & pwsh -NoProfile -File $Validator -PromptKitDir $FixtureRoot 2>&1 | Out-String
    $warnStatus = $LASTEXITCODE
    $strictOutput = & pwsh -NoProfile -File $Validator -PromptKitDir $FixtureRoot -Strict 2>&1 | Out-String
    $strictStatus = $LASTEXITCODE
    if (($warnStatus -eq 0) -and ($warnOutput -match "WARNING")) {
        Write-Host "  ✅ PASS: Warning-only tree exits 0 without -Strict" -ForegroundColor Green
        $script:PassCount++
    } else {
        Write-Host "  ❌ FAIL: Warning-only tree should exit 0 with a WARNING without -Strict (exit=$warnStatus)" -ForegroundColor Red
        $script:FailCount++
    }
    if (($strictStatus -eq 1) -and ($strictOutput -match "WARNING")) {
        Write-Host "  ✅ PASS: Warning-only tree exits 1 with -Strict" -ForegroundColor Green
        $script:PassCount++
    } else {
        Write-Host "  ❌ FAIL: Warning-only tree should exit 1 with a WARNING under -Strict (exit=$strictStatus)" -ForegroundColor Red
        $script:FailCount++
    }
    Remove-Item -Path $fixtureFile -Force

    # Case 10: multiple links on one line, including duplicate-heading suffixes and same-file anchor.
    Write-Fixture @'
# Link Fixture

- Multiple: [one](anchor-target.md#duplicate-heading) and [two](anchor-target.md#duplicate-heading-1) and [three](anchor-target.md#Explicit-ID) and [same](#link-fixture)
'@
    Invoke-Case "Multiple links on one line resolve, including duplicate suffix and same-file anchor" "pass" ""

    # Case 11: a duplicate-heading suffix beyond the actual duplicate count fails.
    Write-Fixture @'
# Link Fixture

- Missing duplicate suffix: [dup](anchor-target.md#duplicate-heading-2)
'@
    Invoke-Case "Missing duplicate-heading suffix fails" "fail" "BROKEN ANCHOR"

    # Case 12: same-file missing anchor fails.
    Write-Fixture @'
# Link Fixture

- Missing same-file anchor: [missing](#missing-heading)
'@
    Invoke-Case "Missing same-file anchor fails" "fail" "BROKEN ANCHOR"

    # Case 13: explicit HTML id and name anchors resolve.
    Write-Fixture @'
# Link Fixture

- [id](anchor-target.md#Explicit-ID) and [name](anchor-target.md#legacy-name)
'@
    Invoke-Case "Explicit HTML id and name anchors resolve" "pass" ""

    # Case 14: anchor matching is case-sensitive and consistent across shells.
    Write-Fixture @'
# Link Fixture

- Wrong-case explicit id: [id](anchor-target.md#explicit-id)
'@
    Invoke-Case "Explicit HTML anchor wrong case fails" "fail" "BROKEN ANCHOR"

    Write-Fixture @'
# Link Fixture

- Wrong-case heading slug: [slug](anchor-target.md#Uppercase-Slug)
'@
    Invoke-Case "Heading slug wrong case fails" "fail" "BROKEN ANCHOR"

    Write-Fixture @'
# Link Fixture

- Lowercase heading slug: [slug](anchor-target.md#uppercase-slug)
'@
    Invoke-Case "Heading slug lowercase fragment resolves" "pass" ""

    # Case 15: Unicode and percent-encoded fragments resolve after decoding.
    Write-Fixture @'
# Link Fixture

- [unicode](anchor-target.md#caf%C3%A9--unicode) and [direct](anchor-target.md#café--unicode) and [jp](anchor-target.md#%E6%97%A5%E6%9C%AC%E8%AA%9E) and [jp-direct](anchor-target.md#日本語)
'@
    Invoke-Case "Unicode and percent-encoded fragments resolve" "pass" ""

    Write-Fixture @'
# Link Fixture

- Missing unicode anchor: [bad](anchor-target.md#caf%C3%A9--missing)
'@
    Invoke-Case "Missing percent-encoded anchor fails" "fail" "BROKEN ANCHOR"

    # Case 16: backtick and tilde fences hide links, anchors and references.
    Write-Fixture @'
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
'@
    Invoke-Case "Backtick and tilde fences hide links, headings and references" "pass" ""

    # Case 17: HTML comments hide links and headings; a commented heading is not an anchor.
    Write-Fixture @'
# Link Fixture

<!-- [bad](missing-comment.md#nope)
## Hidden Heading
-->

[top](#link-fixture)
'@
    Invoke-Case "HTML comments hide links and headings" "pass" ""

    Write-Fixture @'
# Link Fixture

<!--
## Hidden Heading
-->
[hidden](#hidden-heading)
'@
    Invoke-Case "Heading inside HTML comment is not indexed" "fail" "BROKEN ANCHOR"

    # Case 18: valid .md/.sh/.ps1/.mjs file targets resolve (with and without script fragments).
    Write-Fixture @'
# Link Fixture

- [md](anchor-target.md)
- [sh](../scripts/fixture-target.sh)
- [shline](../scripts/fixture-target.sh#L1)
- [ps1](../scripts/fixture-target.ps1)
- [mjs](../scripts/fixture-target.mjs)
'@
    Invoke-Case "Valid .md/.sh/.ps1/.mjs targets resolve" "pass" ""

    # Cases 19-22: missing file targets fail for each supported extension.
    Write-Fixture @'
# Link Fixture

- [md](missing-target.md)
'@
    Invoke-Case "Missing .md target fails" "fail" "BROKEN LINK"

    Write-Fixture @'
# Link Fixture

- [sh](../scripts/missing-target.sh)
'@
    Invoke-Case "Missing .sh target fails" "fail" "BROKEN LINK"

    Write-Fixture @'
# Link Fixture

- [ps1](../scripts/missing-target.ps1)
'@
    Invoke-Case "Missing .ps1 target fails" "fail" "BROKEN LINK"

    Write-Fixture @'
# Link Fixture

- [mjs](../scripts/missing-target.mjs)
'@
    Invoke-Case "Missing .mjs target fails" "fail" "BROKEN LINK"

    # Case 23: active documentation links into historical targets validate the file and anchor.
    Write-Fixture @'
# Link Fixture

- [archive](archive/historical-target.md#archived-section) and [archive-id](archive/historical-target.md#Archive-ID)
'@
    Invoke-Case "Active link into historical target validates anchor" "pass" ""

    # Case 24: active documentation link into a historical target with a missing anchor fails.
    Write-Fixture @'
# Link Fixture

- [archive](archive/historical-target.md#missing-archive-anchor)
'@
    Invoke-Case "Active link to missing historical-target anchor fails" "fail" "BROKEN ANCHOR"

    # Case 25: active documentation link to a missing historical file fails (no blanket exemption).
    Write-Fixture @'
# Link Fixture

- [archive](archive/missing-historical-target.md)
'@
    Invoke-Case "Active link to missing historical target fails" "fail" "BROKEN LINK"

    # Case 26: plain missing .promptkit/templates reference still fails.
    Write-Fixture @'
# Link Fixture

- Missing template reference: .promptkit/templates/missing-template.md
'@
    Invoke-Case "Missing .promptkit/templates reference fails" "fail" "BROKEN"

    # Case 27: mutation check - break a heading anchor and prove validation fails.
    Write-Fixture @'
# Link Fixture

- Anchor mutation target: [dup](anchor-target.md#duplicate-heading)
'@
    $anchorBackup = "$anchorTarget.bak"
    Copy-Item -Path $anchorTarget -Destination $anchorBackup -Force
    Invoke-Case "Anchor mutation pre-state passes" "pass" ""
    $anchorOriginal = Get-Content -Path $anchorBackup -Raw
    $anchorMutated = $anchorOriginal -replace '(?m)^## Duplicate Heading\r?$', '## Duplicate Renamed'
    Set-Content -Path $anchorTarget -Value $anchorMutated -Encoding utf8 -NoNewline
    Invoke-Case "Anchor mutation (renamed heading) fails" "fail" "BROKEN ANCHOR"
    Move-Item -Path $anchorBackup -Destination $anchorTarget -Force

    # Case 28: mutation check - remove a linked script and prove validation fails.
    Write-Fixture @'
# Link Fixture

- Script mutation target: [mjs](../scripts/fixture-target.mjs)
'@
    Invoke-Case "Script link mutation pre-state passes" "pass" ""
    $mjsBackup = "$mjsTarget.bak"
    Move-Item -Path $mjsTarget -Destination $mjsBackup -Force
    Invoke-Case "Script link mutation (missing .mjs target) fails" "fail" "BROKEN LINK"
    Move-Item -Path $mjsBackup -Destination $mjsTarget -Force

    # Case 29: newly introduced fragment target outside the source scan set resolves on first lookup.
    Write-Fixture @'
# Link Fixture

- [new target](../benchmarks/lazy-target.md#fresh-section)
'@
    Invoke-Case "Newly introduced fragment target resolves on first lazy lookup" "pass" ""

    # Case 30: missing anchor in a previously unreferenced target fails on first lookup.
    Write-Fixture @'
# Link Fixture

- [missing](unreferenced-target.md#missing-unreferenced-anchor)
'@
    Invoke-Case "Missing anchor in previously unreferenced file fails" "fail" "BROKEN ANCHOR"

    # Case 31: multiple fragments sharing one cached target resolve.
    Write-Fixture @'
# Link Fixture

- [one](../benchmarks/lazy-target.md#fresh-section) and [two](../benchmarks/lazy-target.md#repeated-lazy-heading) and [three](../benchmarks/lazy-target.md#repeated-lazy-heading-1)
'@
    Invoke-Case "Multiple fragments sharing one cached target resolve" "pass" ""

    # Case 32: duplicate headings and explicit HTML id/name anchors resolve on lazy lookup.
    Write-Fixture @'
# Link Fixture

- [dup](../benchmarks/lazy-target.md#repeated-lazy-heading) and [dup1](../benchmarks/lazy-target.md#repeated-lazy-heading-1) and [id](../benchmarks/lazy-target.md#Lazy-Explicit-ID) and [name](../benchmarks/lazy-target.md#lazy-explicit-name)
'@
    Invoke-Case "Duplicate headings and explicit HTML anchors resolve on lazy lookup" "pass" ""

    # Case 33: active documentation linking to a historical target is validated on first lazy lookup.
    Write-Fixture @'
# Link Fixture

- [archive](archive/lazy-historical-target.md#archived-lazy-section) and [archive-id](archive/lazy-historical-target.md#Lazy-Archive-ID)
'@
    Invoke-Case "Active link into historical target resolves via lazy index" "pass" ""

    # Case 34: missing anchor in historical target fails via lazy lookup.
    Write-Fixture @'
# Link Fixture

- [archive](archive/lazy-historical-target.md#missing-lazy-archive-anchor)
'@
    Invoke-Case "Missing anchor in historical target fails via lazy lookup" "fail" "BROKEN ANCHOR"

    # Case 35: invalid anchor on first lookup of a target fails.
    Write-Fixture @'
# Link Fixture

- [first-miss](../benchmarks/lazy-target.md#missing-first-anchor)
'@
    Invoke-Case "Invalid anchor on first lookup fails" "fail" "BROKEN ANCHOR"

    # Case 36: valid first lookup caches target; invalid anchor on subsequent lookup still fails.
    Write-Fixture @'
# Link Fixture

- [valid-first](../benchmarks/lazy-target.md#fresh-section)
'@
    Invoke-Case "Cached target pre-state passes" "pass" ""
    Write-Fixture @'
# Link Fixture

- [valid-first](../benchmarks/lazy-target.md#fresh-section)
- [invalid-second](../benchmarks/lazy-target.md#missing-second-anchor)
'@
    Invoke-Case "Invalid anchor on subsequent lookup of cached target fails" "fail" "BROKEN ANCHOR"

    # Case 37: typo scan is root-relative; a repository-root typo is detected even
    # though the fixture root sits under a .worktrees ancestor.
    Write-Fixture "# Link Fixture"
    $typoProbeText = "i" + " nit.ps1"
    $typoProbe = Join-Path $FixtureRoot "setup-typo-probe.txt"
    Set-Content -Path $typoProbe -Value $typoProbeText -Encoding utf8
    Invoke-Case "Setup typo at repository root is detected despite .worktrees ancestor" "fail" "Setup typo found"
    Remove-Item -Path $typoProbe -Force

    # Case 38: concrete workflow reference inside inline code still fails.
    Write-Fixture @'
# Link Fixture

- Inline workflow reference: `.promptkit/workflows/missing-inline-workflow.md`
'@
    Invoke-Case "Concrete workflow reference inside inline code fails" "fail" "Missing: workflows/missing-inline-workflow.md"

    # Case 39: concrete template reference inside inline code still fails.
    Write-Fixture @'
# Link Fixture

- Inline template reference: `.promptkit/templates/missing-inline-template.md`
'@
    Invoke-Case "Concrete template reference inside inline code fails" "fail" "Missing: templates/missing-inline-template.md"

    # Case 40: concrete protocol reference inside inline code still fails.
    Write-Fixture @'
# Link Fixture

- Inline protocol reference: `.promptkit/protocols/missing-inline-protocol.md`
'@
    Invoke-Case "Concrete protocol reference inside inline code fails" "fail" "Missing: protocols/missing-inline-protocol.md"

    # Case 41: relative template reference inside inline code still fails.
    Write-Fixture @'
# Link Fixture

- Inline relative template reference: `templates/missing-inline-relative.md`
'@
    Invoke-Case "Relative template reference inside inline code fails" "fail" "Missing: templates/missing-inline-relative.md"

    # Case 42: existing concrete references inside inline code still resolve.
    Write-Fixture @'
# Link Fixture

- Existing concrete: `.promptkit/workflows/route.md` and `.promptkit/templates/agent-directive-template.md` and `.promptkit/protocols/setup.md`
- Existing relative: `templates/agent-directive-template.md`
'@
    Invoke-Case "Existing concrete references inside inline code resolve" "pass" ""

    # Case 43: a single-backtick inline code span containing <!-- does not open a comment.
    Write-Fixture @'
# Link Fixture

Write `<!--` to start.

[Missing document](absent.md)
'@
    Invoke-Case "Single-backtick <!-- inside inline code does not hide later link" "fail" "BROKEN LINK"

    # Case 44: a multiple-backtick inline code span containing <!-- does not open a comment.
    Write-Fixture @'
# Link Fixture

Write ``<!--`` to start.

[Missing document](absent-two.md)
'@
    Invoke-Case "Multiple-backtick <!-- inside inline code does not hide later link" "fail" "BROKEN LINK"

    # Case 45: legitimate comments, inline code delimiters and fenced content compose correctly.
    Write-Fixture @'
# Link Fixture

Single `<!--` and double ``<!--`` and inline `-->` stay literal.
Legitimate comment: <!-- [bad](missing-in-comment.md) -->

```markdown
`<!--`
[bad](missing-in-fence.md)
```

[top](#link-fixture)
'@
    Invoke-Case "Inline comment literals, legitimate comments and fences compose" "pass" ""

    # Case 46: percent-encoded Café anchor resolves under both C and UTF-8 locales.
    Write-Fixture @'
# Link Fixture

- [unicode percent](unicode-slug-target.md#caf%C3%A9) and [unicode direct](unicode-slug-target.md#café)
'@
    Invoke-Case "Percent-encoded Café anchor resolves under LC_ALL=C" "pass" "" "C"
    Invoke-Case "Percent-encoded Café anchor resolves under LC_ALL=C.UTF-8" "pass" "" "C.UTF-8"

    # Case 47: truncated #caf fails under both C and UTF-8 locales.
    Write-Fixture @'
# Link Fixture

- [truncated unicode](unicode-slug-target.md#caf)
'@
    Invoke-Case "Truncated Café slug fails under LC_ALL=C" "fail" "BROKEN ANCHOR" "C"
    Invoke-Case "Truncated Café slug fails under LC_ALL=C.UTF-8" "fail" "BROKEN ANCHOR" "C.UTF-8"

    # Case 48: heading collisions allocate unique suffixes against all emitted slugs.
    Write-Fixture @'
# Link Fixture

- [a](slug-target.md#alpha) and [a1](slug-target.md#alpha-1) and [a2](slug-target.md#alpha-2)
'@
    Invoke-Case "Heading collisions allocate alpha, alpha-1 and alpha-2" "pass" ""

    Write-Fixture @'
# Link Fixture

- [a3](slug-target.md#alpha-3)
'@
    Invoke-Case "Heading collision suffix beyond last duplicate fails" "fail" "BROKEN ANCHOR"

    # Case 49: underscore emphasis is stripped while literal identifier underscores remain.
    Write-Fixture @'
# Link Fixture

- [emphasis](slug-target.md#hello-world) and [identifier](slug-target.md#foo_bar)
'@
    Invoke-Case "Underscore emphasis slug and literal identifier underscore resolve" "pass" ""

    Write-Fixture @'
# Link Fixture

- [raw emphasis](slug-target.md#_hello_-world)
'@
    Invoke-Case "Raw underscore emphasis slug fails" "fail" "BROKEN ANCHOR"

    # Case 50: HTML entities decode before slugging, keeping literal ampersand handling.
    Write-Fixture @'
# Link Fixture

- [amp](slug-target.md#a--b)
'@
    Invoke-Case "HTML entity heading slug resolves as a--b" "pass" ""

    Write-Fixture @'
# Link Fixture

- [bad amp](slug-target.md#a-amp-b)
'@
    Invoke-Case "Unreplaced HTML entity slug fails" "fail" "BROKEN ANCHOR"

    # Case 51: unmatched leading underscores stay literal; paired emphasis is stripped.
    Write-Fixture @'
# Link Fixture

- [private](slug-target.md#_private) and [foo](slug-target.md#_foo_bar) and [bold](slug-target.md#bold)
'@
    Invoke-Case "Unmatched leading underscores stay literal and paired emphasis is stripped" "pass" ""

    Write-Fixture @'
# Link Fixture

- [stripped private](slug-target.md#private)
'@
    Invoke-Case "Stripped unmatched leading underscore slug fails" "fail" "BROKEN ANCHOR"

    # Case 52: unreferenced unsupported Unicode heading does not abort validation.
    Write-Fixture @'
# Link Fixture

- [target](unreferenced-target.md#existing-heading)
'@
    Invoke-Case "Unreferenced unsupported Unicode heading does not abort validation" "pass" ""

    # Case 53: literal inline-code heading preserves paired underscores.
    Write-Fixture @'
# Link Fixture

- [code bold](code-slug-target.md#__bold__) and [code amp](code-slug-target.md#a-amp-b)
'@
    Invoke-Case "Inline-code heading preserves underscores and entity text" "pass" ""

    # Case 54: inline-code heading rejects emphasis-stripped slug.
    Write-Fixture @'
# Link Fixture

- [stripped code bold](code-slug-target.md#bold)
'@
    Invoke-Case "Inline-code heading rejects emphasis-stripped slug" "fail" "BROKEN ANCHOR"

    # Case 55: inline-code heading rejects HTML-decoded entity slug.
    Write-Fixture @'
# Link Fixture

- [decoded code amp](code-slug-target.md#a--b)
'@
    Invoke-Case "Inline-code heading rejects HTML-decoded entity slug" "fail" "BROKEN ANCHOR"

    # Case 56: Greek final sigma is preserved and does not normalize to non-final sigma.
    Write-Fixture @'
# Link Fixture

- [greek direct](unicode-slug-target.md#κόσμος)
'@
    Invoke-Case "Greek final sigma anchor resolves under LC_ALL=C" "pass" "" "C"
    Invoke-Case "Greek final sigma anchor resolves under LC_ALL=C.UTF-8" "pass" "" "C.UTF-8"

    Write-Fixture @'
# Link Fixture

- [greek mismatch](unicode-slug-target.md#κόσμοσ)
'@
    Invoke-Case "Greek non-final sigma slug fails under LC_ALL=C" "fail" "BROKEN ANCHOR" "C"
    Invoke-Case "Greek non-final sigma slug fails under LC_ALL=C.UTF-8" "fail" "BROKEN ANCHOR" "C.UTF-8"

    # PowerShell-specific: typo files under excluded path components
    # are ignored, including a case-variant component name.
    Write-Fixture "# Link Fixture"
    $excludedProbes = @(
        ".git/typo-probe.txt",
        ".worktrees/typo-probe.txt",
        "node_modules/typo-probe.txt",
        "Node_Modules/typo-probe.txt",
        "docs/node_modules/typo-probe.txt"
    )
    foreach ($probeRel in $excludedProbes) {
        $probePath = Join-Path $FixtureRoot $probeRel
        New-Item -ItemType Directory -Path (Split-Path -Parent $probePath) -Force | Out-Null
        Set-Content -Path $probePath -Value $typoProbeText -Encoding utf8
    }
    Invoke-Case "Typo files under excluded path components are ignored" "pass" ""
    foreach ($excludedDir in @(".git", ".worktrees", "node_modules", "Node_Modules", "docs/node_modules")) {
        $excludedPath = Join-Path $FixtureRoot $excludedDir
        if (Test-Path -LiteralPath $excludedPath) {
            Remove-Item -LiteralPath $excludedPath -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # Final cleanup of per-case fixture source.
    if (Test-Path $fixtureFile) { Remove-Item -Path $fixtureFile -Force }
    if (Test-Path $historicFile) { Remove-Item -Path $historicFile -Force }
    if (Test-Path "$anchorTarget.bak") { Remove-Item -Path "$anchorTarget.bak" -Force }

    Write-Host "`n==========================================================="
    Write-Host "Reference-Link Harness Summary"
    Write-Host "Passed: $script:PassCount | Failed: $script:FailCount"
    Write-Host "==========================================================="

    if ($script:FailCount -gt 0) {
        Write-Host "❌ Reference-link harness failed.`n" -ForegroundColor Red
        exit 1
    }

    Write-Host "✅ All reference-link tests passed successfully!`n" -ForegroundColor Green
    exit 0
} finally {
    if (Test-Path $FixtureBase) {
        Remove-Item -Path $FixtureBase -Recurse -Force -ErrorAction SilentlyContinue
    }
}
