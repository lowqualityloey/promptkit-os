#!/usr/bin/env pwsh
# Fixture tests for the W2.1a offline baseline engine (PowerShell twin).
# Run from repository root: pwsh -NoProfile -File scripts/tests/run-w2-baseline-tests.ps1
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
if (Test-Path variable:PSNativeCommandUseErrorActionPreference) {
    $PSNativeCommandUseErrorActionPreference = $false
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Resolve-Path (Join-Path $ScriptDir "../..")
$Fixtures = Join-Path $RepoRoot "scripts/tests/fixtures/w2-baseline"
$PsWrapper = Join-Path $RepoRoot "scripts/measure-w2-baseline.ps1"
$Engine = Join-Path $RepoRoot "scripts/measure-w2-baseline.mjs"
$TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("w2-baseline-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $TmpDir -Force | Out-Null

function Cleanup {
    if (Test-Path $TmpDir) {
        Remove-Item -Path $TmpDir -Recurse -Force
    }
}
trap { Cleanup; throw }

$PASS = 0
$FAIL = 0
function Ok { param([string]$Msg) Write-Output "  PASS: $Msg"; $script:PASS += 1 }
function NotOk { param([string]$Msg) Write-Output "  FAIL: $Msg"; $script:FAIL += 1 }
function Check { param([bool]$Condition, [string]$Msg) if ($Condition) { Ok $Msg } else { NotOk $Msg } }
function Check-Contains {
    param([string]$Msg, [string]$Haystack, [string]$Needle)
    if ($Haystack.Contains($Needle)) { Ok $Msg } else {
        NotOk "$Msg (missing: $Needle)"
        Write-Output ($Haystack -split "`r?`n" | Select-Object -Last 6)
    }
}
function TextOf {
    param($Output)
    return ((@($Output) | ForEach-Object { $_.ToString() }) -join "`n")
}
function Get-Line {
    param([string]$Text, [string]$Prefix)
    $found = $Text -split "`r?`n" | Where-Object { $_.StartsWith($Prefix) } | Select-Object -First 1
    if ($null -eq $found) { return "" }
    return $found
}
function Get-Field {
    param([string]$Line, [string]$Name)
    if ($Line -match ("\|" + [regex]::Escape($Name) + "=([^|]+)")) { return $Matches[1] }
    return ""
}
function Write-Utf8 {
    param([string]$Path, [string]$Value)
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Value, [System.Text.UTF8Encoding]::new($false))
}
function Append-Utf8 {
    param([string]$Path, [string]$Value)
    [System.IO.File]::AppendAllText($Path, $Value, [System.Text.UTF8Encoding]::new($false))
}
function Invoke-Git {
    param([string]$Dir, [string[]]$GitArgs)
    $gout = & git -C $Dir @GitArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("git " + ($GitArgs -join " ") + " failed: " + (TextOf $gout))
    }
}
function GitFixture {
    param([string]$Dir)
    Invoke-Git $Dir @("init", "-q", "-b", "main")
    Invoke-Git $Dir @("config", "user.email", "fixture@example.test")
    Invoke-Git $Dir @("config", "user.name", "Fixture")
    Invoke-Git $Dir @("config", "commit.gpgsign", "false")
}
function CommitAll {
    param([string]$Dir, [string]$Message)
    Invoke-Git $Dir @("add", "-A")
    Invoke-Git $Dir @("commit", "-q", "-m", $Message)
}
function Copy-FixtureRepo {
    param([string]$Dest)
    New-Item -ItemType Directory -Path $Dest -Force | Out-Null
    Copy-Item -Path (Join-Path $Fixtures "mini-repo/*") -Destination $Dest -Recurse -Force
}
function Invoke-Wrapper {
    param([string[]]$WrapperArgs)
    $out = & pwsh -NoProfile -File $PsWrapper @WrapperArgs 2>&1
    $rc = $LASTEXITCODE
    return @{ Text = (TextOf $out); Rc = $rc }
}
function Invoke-Engine {
    param([string[]]$EngineArgs)
    $out = & node $Engine @EngineArgs 2>&1
    $rc = $LASTEXITCODE
    return @{ Text = (TextOf $out); Rc = $rc }
}

Write-Output "🧪 W2.1a Baseline Fixture Tests (PowerShell)"
Write-Output "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

$Mini = Join-Path $TmpDir "mini"
Copy-FixtureRepo $Mini
GitFixture $Mini
CommitAll $Mini "fixture: seed mini repo"

$engineCheck = Invoke-Engine @("corpus", "--repo", $Mini, "--rev", "HEAD")
$wrapperCheck = Invoke-Wrapper @("corpus", "--repo", $Mini, "--rev", "HEAD")
Check ($wrapperCheck.Rc -eq 0 -and $wrapperCheck.Text -eq $engineCheck.Text) "PowerShell wrapper matches engine output for corpus"
$wrapperFail = Invoke-Wrapper @("bogus-mode")
Check ($wrapperFail.Rc -eq 2 -and $wrapperFail.Text.Contains("W2_ERROR|BAD_MODE|")) "PowerShell wrapper forwards failure exit code and diagnostic"

$r = Invoke-Engine @("corpus", "--repo", $Mini, "--rev", "HEAD")
Check ($r.Rc -eq 0) "corpus mini repo exits 0"
Check-Contains "corpus separates task and scope records" $r.Text "CORPUS_TOTAL|task_records=3|scope_change_records=1|"
Check-Contains "corpus reports L2 stats" $r.Text "CORPUS_STAT|group=level=L2|metric=proxy_tokens|n=1|"
Check-Contains "corpus reports historical schema split" $r.Text "CORPUS_STAT|group=schema=historical|metric=proxy_tokens|n=1|"
Check-Contains "corpus reports current schema split" $r.Text "CORPUS_STAT|group=schema=current|metric=proxy_tokens|n=2|"
Check-Contains "corpus reports completion split" $r.Text "CORPUS_STAT|group=completion=completed|metric=proxy_tokens|n=2|"
Check-Contains "corpus reports L2 Lite cross-classification" $r.Text "CORPUS_STAT|group=level=L2|form=Lite|metric=proxy_tokens|n=1|"
Check-Contains "corpus reports scope change stats" $r.Text "CORPUS_STAT|group=scope_change|metric=proxy_tokens|n=1|"
Check-Contains "corpus crosstab includes categories" $r.Text "CORPUS_CROSSTAB|level=L2|form=Lite|schema=current|completion=completed|n=1|"
Check-Contains "corpus marks unavailable benefits UNMEASURED" $r.Text "ENGINEERING_UNMEASURED|metric=time_saved|status=not-measured|"
Check (-not $r.Text.Contains("NaN") -and -not $r.Text.Contains("undefined")) "corpus has no NaN or undefined stats"

$r = Invoke-Engine @("corpus", "--repo", $Mini, "--rev", "HEAD", "--strict")
Check ($r.Rc -eq 0) "corpus strict non-pinned exits 0"
Check-Contains "corpus strict non-pinned is structural" $r.Text "STRICT|scope=corpus|status=PASS|mode=structural|"

$Crlf = Join-Path $TmpDir "crlf"
New-Item -ItemType Directory -Path (Join-Path $Crlf "docs/tasks") -Force | Out-Null
GitFixture $Crlf
# Store the CRLF fixture without conversion: a Windows checkout with
# core.autocrlf would otherwise normalize the CR bytes away before the
# engine reads them.
Invoke-Git $Crlf @("config", "core.autocrlf", "false")
$crlfBytes = [System.Text.Encoding]::UTF8.GetBytes("# CRLF fixture`r`n`r`n- **Record Form**: Lite`r`n- **Completion State**: Completed`r`n")
[System.IO.File]::WriteAllBytes((Join-Path $Crlf "docs/tasks/TASK-2026-01-01-crlf.md"), $crlfBytes)
CommitAll $Crlf "fixture: crlf record"
$r = Invoke-Engine @("corpus", "--repo", $Crlf, "--rev", "HEAD")
Check ($r.Rc -eq 0) "CRLF corpus exits 0"
$totalLine = Get-Line $r.Text "CORPUS_TOTAL|"
$rawBytes = [int](Get-Field $totalLine "raw_bytes")
$normBytes = [int](Get-Field $totalLine "normalized_bytes")
$proxyTokens = [int](Get-Field $totalLine "proxy_tokens")
Check ($rawBytes -gt $normBytes -and $proxyTokens -eq [Math]::Floor(($normBytes + 2) / 4)) "raw bytes preserved separately and proxy uses normalized bytes"

# Lifecycle fixture.
$Life = Join-Path $TmpDir "life"
Copy-FixtureRepo $Life
GitFixture $Life
CommitAll $Life "fixture: seed lifecycle repo"

Invoke-Git $Life @("checkout", "-q", "-b", "pr-101")
Write-Utf8 (Join-Path $Life "docs/tasks/TASK-2026-01-10-delta.md") "# Delta`n`n- **Completion State**: Completed`n"
Write-Utf8 (Join-Path $Life "src-101.txt") "code 101`n"
CommitAll $Life "feat: add delta fixture (#101)"
Invoke-Git $Life @("checkout", "-q", "main")
Invoke-Git $Life @("merge", "--no-ff", "-q", "-m", "Merge pull request #101 from fixture/pr-101", "pr-101")

Invoke-Git $Life @("checkout", "-q", "-b", "pr-102")
Append-Utf8 (Join-Path $Life "docs/tasks/TASK-2026-01-10-delta.md") "`n- bundled line`n"
Write-Utf8 (Join-Path $Life "src-102.txt") "code 102`n"
CommitAll $Life "feat: bundled update (#102)"
Invoke-Git $Life @("checkout", "-q", "main")
Invoke-Git $Life @("merge", "--no-ff", "-q", "-m", "Merge pull request #102 from fixture/pr-102", "pr-102")

Invoke-Git $Life @("checkout", "-q", "-b", "pr-103")
Append-Utf8 (Join-Path $Life "docs/tasks/TASK-2026-01-10-delta.md") "`n- dedicated line`n"
CommitAll $Life "docs: dedicated reconciliation (#103)"
Invoke-Git $Life @("checkout", "-q", "main")
Invoke-Git $Life @("merge", "--no-ff", "-q", "-m", "Merge pull request #103 from fixture/pr-103", "pr-103")

Invoke-Git $Life @("checkout", "-q", "-b", "pr-104")
Write-Utf8 (Join-Path $Life "docs/tasks/TASK-2026-01-11-epsilon.md") "# Epsilon`n`n- **Completion State**: Completed`n"
Append-Utf8 (Join-Path $Life "docs/tasks/TASK-2026-01-01-alpha.md") "`n- unrelated edit in alpha`n"
CommitAll $Life "docs: create epsilon and edit alpha (#104)"
Invoke-Git $Life @("checkout", "-q", "main")
Invoke-Git $Life @("merge", "--no-ff", "-q", "-m", "Merge pull request #104 from fixture/pr-104", "pr-104")

Invoke-Git $Life @("checkout", "-q", "-b", "pr-105")
Invoke-Git $Life @("rm", "-q", "docs/tasks/TASK-2026-01-01-alpha.md")
CommitAll $Life "docs: remove alpha record (#105)"
Invoke-Git $Life @("checkout", "-q", "main")
Invoke-Git $Life @("merge", "--no-ff", "-q", "-m", "Merge pull request #105 from fixture/pr-105", "pr-105")

Append-Utf8 (Join-Path $Life "docs/tasks/TASK-2026-01-02-beta.md") "`n- direct edit in beta`n"
CommitAll $Life "direct: edit beta record"

Invoke-Git $Life @("checkout", "-q", "-b", "tmp-merge")
Write-Utf8 (Join-Path $Life "tmp-merge.txt") "tmp`n"
CommitAll $Life "chore: tmp merge content"
Invoke-Git $Life @("checkout", "-q", "main")
Invoke-Git $Life @("merge", "--no-ff", "-q", "-m", "Merge branch 'fixture/tmp-merge' into main", "tmp-merge")

$r = Invoke-Engine @("lifecycle", "--repo", $Life, "--rev", "HEAD")
Check ($r.Rc -eq 0) "lifecycle fixture exits 0"
Check-Contains "lifecycle reports full available history" $r.Text "HISTORY|shallow=false|first_parent_commits_available="
Check-Contains "PR101 is implementation with record creation" $r.Text "PR|number=101|"
Check-Contains "PR101 category fields" $r.Text "kind=implementation_with_record_creation|commits=1|files=2|non_record_files=1|record_files=1|record_additions=1|record_updates=0"
Check-Contains "PR102 has bundled record update" $r.Text "PR|number=102|"
Check-Contains "PR102 category fields" $r.Text "kind=mixed_with_record_update|commits=1|files=2|non_record_files=1|record_files=1|record_additions=0|record_updates=1"
Check-Contains "PR103 changes only primary record" $r.Text "PR|number=103|"
Check-Contains "PR103 category fields" $r.Text "kind=dedicated_reconciliation|commits=1|files=1|non_record_files=0|record_files=1|record_additions=0|record_updates=1"
Check-Contains "lifecycle totals separate all record categories" $r.Text "LIFECYCLE_TOTAL|history_scope=full-available-history|all_prs=5|all_branch_commits=5|prs_with_record_changes=5|record_change_events=6|initial_creation=2|bundled_updates=1|dedicated_reconciliation_events=1|unrelated_record_edits=1|ambiguous_associations=1|dedicated_reconciliation_prs=1|implementation_record_prs=2|record_events_unattributed_prs=0|unsupported_merge_no_pr_subject=1|unsupported_merge_octopus=0|unsupported_direct_commits_with_record_changes=1|unsupported_nested_branch_merges=0"
Check-Contains "lifecycle flags unsupported merge" $r.Text "TOPOLOGY|unsupported_merge|"
Check-Contains "lifecycle flags direct record commit" $r.Text "TOPOLOGY|direct_commit_record_change|"
Check-Contains "lifecycle marks interruptions UNMEASURED" $r.Text "INTERACTION_UNMEASURED|metric=approval_interruptions|status=not-measured|"
Check-Contains "lifecycle labels PR commit span as calendar time" $r.Text "first_commit_to_merge_label=calendar-span-not-active-labor"

$Shallow = Join-Path $TmpDir "shallow"
$lifeUrl = if ($Life -match '^[A-Za-z]:') { "file:///" + ($Life -replace '\\', '/') } else { "file://" + $Life }
Invoke-Git $TmpDir @("clone", "-q", "--depth", "1", $lifeUrl, $Shallow)
$r = Invoke-Engine @("lifecycle", "--repo", $Shallow, "--rev", "HEAD")
Check ($r.Rc -eq 0) "lifecycle shallow clone still exits 0"
Check-Contains "lifecycle explicitly reports shallow history" $r.Text "HISTORY|shallow=true|"
Check-Contains "lifecycle marks shallow aggregate scope" $r.Text "history_scope=available-shallow-history"
Check-Contains "lifecycle labels boundary roots as shallow cut points" $r.Text "boundary roots are shallow cut points, not genuine nested merges"

# Attribution regression: main independently adds an unrelated file after the
# PR branch was cut and before a Task-Record-only reconciliation PR merges.
# Landed PR file scope must be first-parent-to-merge, so the unrelated
# main-side file must not be attributed to the PR, and the PR must remain
# dedicated reconciliation.
$Attr = Join-Path $TmpDir "attr"
Copy-FixtureRepo $Attr
GitFixture $Attr
CommitAll $Attr "fixture: seed attribution repo"
Invoke-Git $Attr @("checkout", "-q", "-b", "pr-101")
Append-Utf8 (Join-Path $Attr "docs/tasks/TASK-2026-01-01-alpha.md") "`n- dedicated reconciliation line`n"
CommitAll $Attr "docs: dedicated reconciliation for alpha (#101)"
Invoke-Git $Attr @("checkout", "-q", "main")
Write-Utf8 (Join-Path $Attr "unrelated-main.txt") "unrelated main work`n"
CommitAll $Attr "chore: unrelated main-side file"
Invoke-Git $Attr @("merge", "--no-ff", "-q", "-m", "Merge pull request #101 from fixture/pr-101", "pr-101")
$r = Invoke-Engine @("lifecycle", "--repo", $Attr, "--rev", "HEAD")
Check ($r.Rc -eq 0) "attribution regression exits 0"
Check-Contains "attribution regression keeps record-only PR dedicated" $r.Text "PR|number=101|"
Check-Contains "attribution regression PR is dedicated reconciliation" $r.Text "kind=dedicated_reconciliation|commits=1|files=1|non_record_files=0|record_files=1|record_additions=0|record_updates=1"
Check (-not $r.Text.Contains("unrelated-main.txt")) "attribution regression does not misattribute main-side file"
Check-Contains "attribution regression totals stay record-only" $r.Text "LIFECYCLE_TOTAL|history_scope=full-available-history|all_prs=1|all_branch_commits=1|prs_with_record_changes=1|record_change_events=1|initial_creation=0|bundled_updates=0|dedicated_reconciliation_events=1|unrelated_record_edits=0|ambiguous_associations=0|dedicated_reconciliation_prs=1|implementation_record_prs=0"

# Canonical Task Record detection fixtures: a non-canonical basename under
# docs/tasks/ and a canonical-name file inside a nested example repository
# must both be excluded; the three canonical mini-repo records are the only
# positive matches.
$r = Invoke-Engine @("corpus", "--repo", $Mini, "--rev", "HEAD")
Check-Contains "corpus excludes non-canonical and nested fixtures" $r.Text "CORPUS_TOTAL|task_records=3|scope_change_records=1|"
Check (-not $r.Text.Contains("TASK-not-canonical-fixture-name")) "corpus never counts the non-canonical fixture name"
Check (-not $r.Text.Contains("TASK-2026-01-01-nested")) "corpus never counts the nested example record"
$r = Invoke-Engine @("lifecycle", "--repo", $Attr, "--rev", "HEAD")
Check (-not $r.Text.Contains("TASK-not-canonical-fixture-name")) "lifecycle never counts the non-canonical fixture name"
Check (-not $r.Text.Contains("TASK-2026-01-01-nested")) "lifecycle never counts the nested example record"

# Shallow-preservation regression: the SAME merge topology cloned three ways.
# Complete clone: complete, incomplete counter 0.
# Depth-five clone whose shallow boundary sits older than the PR branch
# commit (outside p1..p2): the relevant branch history is fully present, so
# the PR stays complete with incomplete counter 0 even though the repository
# is shallow.
# Depth-two clone with missing ancestry: unavailable, incomplete counter 1,
# visible PR and landed Task Record file retained.
# A genuine truncated boundary (boundary ancestor of the measured history)
# remains disclosed.
$DeepSrc = Join-Path $TmpDir "deep-src"
Copy-FixtureRepo $DeepSrc
GitFixture $DeepSrc
CommitAll $DeepSrc "fixture: seed deep repo"
foreach ($i in 1..3) {
    Write-Utf8 (Join-Path $DeepSrc "w$i.txt") "w$i`n"
    CommitAll $DeepSrc "chore: w$i"
}
Invoke-Git $DeepSrc @("checkout", "-q", "-b", "older-branch")
Write-Utf8 (Join-Path $DeepSrc "older.txt") "older work`n"
CommitAll $DeepSrc "chore: older branch work"
Invoke-Git $DeepSrc @("checkout", "-q", "main")
Invoke-Git $DeepSrc @("merge", "--no-ff", "-q", "-m", "Merge branch 'older-branch'", "older-branch")
Invoke-Git $DeepSrc @("checkout", "-q", "-b", "pr-101")
Append-Utf8 (Join-Path $DeepSrc "docs/tasks/TASK-2026-01-01-alpha.md") "`n- dedicated reconciliation line`n"
CommitAll $DeepSrc "docs: dedicated reconciliation for alpha (#101)"
Invoke-Git $DeepSrc @("checkout", "-q", "main")
Invoke-Git $DeepSrc @("merge", "--no-ff", "-q", "-m", "Merge pull request #101 from fixture/pr-101", "pr-101")
$deepUrl = if ($DeepSrc -match '^[A-Za-z]:') { "file:///" + ($DeepSrc -replace '\\', '/') } else { "file://" + $DeepSrc }
foreach ($spec in @(@("complete", "full"), @("depth5", "5"), @("depth2", "2"))) {
    $cloneName = $spec[0]
    $depth = $spec[1]
    $cloneDir = Join-Path $TmpDir ("three-clone-" + $cloneName)
    if ($depth -eq "full") {
        Invoke-Git $TmpDir @("clone", "-q", $deepUrl, $cloneDir)
    } else {
        Invoke-Git $TmpDir @("clone", "-q", "--depth", $depth, $deepUrl, $cloneDir)
    }
    $r = Invoke-Engine @("lifecycle", "--repo", $cloneDir, "--rev", "HEAD")
    Check ($r.Rc -eq 0) "three-clone $cloneName lifecycle exits 0"
    $total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
    $incomplete = Get-Field $total "branch_measurements_incomplete"
    if ($cloneName -eq "complete") {
        Check-Contains "three-clone complete reports full history" $r.Text "HISTORY|shallow=false|"
        Check-Contains "three-clone complete counts the PR" $r.Text "PR|number=101|"
        Check-Contains "three-clone complete branch history is complete" $r.Text "branch_history=complete|"
        Check ($incomplete -eq "0") "three-clone complete incomplete counter is 0"
    } elseif ($cloneName -eq "depth5") {
        Check-Contains "three-clone depth-five reports shallow repository" $r.Text "HISTORY|shallow=true|"
        Check-Contains "three-clone depth-five still counts the PR" $r.Text "PR|number=101|"
        Check-Contains "three-clone depth-five boundary below branch stays complete" $r.Text "branch_history=complete|"
        Check (-not $r.Text.Contains("branch_measurement_incomplete")) "three-clone depth-five emits no shallow-cut disclosure"
        Check ($incomplete -eq "0") "three-clone depth-five incomplete counter is 0"
    } else {
        Check-Contains "three-clone depth-two reports shallow repository" $r.Text "HISTORY|shallow=true|"
        Check-Contains "three-clone depth-two still counts the visible merge" $r.Text "PR|number=101|"
        Check-Contains "three-clone depth-two keeps the landed Task Record file" $r.Text "record_files=1"
        Check-Contains "three-clone depth-two discloses missing branch ancestry" $r.Text "TOPOLOGY|branch_measurement_incomplete|pr=101|"
        Check-Contains "three-clone depth-two branch history is unavailable" $r.Text "branch_history=unavailable|"
        Check ($incomplete -eq "1") "three-clone depth-two incomplete counter is exactly 1"
        Check-Contains "three-clone depth-two keeps landed PR count at 1" $r.Text "all_prs=1|"
        Check-Contains "three-clone depth-two keeps record PR count at 1" $r.Text "prs_with_record_changes=1|"
        Check-Contains "three-clone depth-two discloses unattributed record events honestly" $r.Text "record_events_unattributed_prs=1|"
    }
}
# Genuine truncated boundary: depth-two on the short PR-only history puts the
# boundary on the PR branch commit, genuinely truncating branch history.
$TruncSrc = Join-Path $TmpDir "trunc-src"
Copy-FixtureRepo $TruncSrc
GitFixture $TruncSrc
CommitAll $TruncSrc "fixture: seed trunc repo"
Invoke-Git $TruncSrc @("checkout", "-q", "-b", "pr-102")
Append-Utf8 (Join-Path $TruncSrc "docs/tasks/TASK-2026-01-01-alpha.md") "`n- dedicated reconciliation line`n"
CommitAll $TruncSrc "docs: dedicated reconciliation for alpha (#102)"
Invoke-Git $TruncSrc @("checkout", "-q", "main")
Invoke-Git $TruncSrc @("merge", "--no-ff", "-q", "-m", "Merge pull request #102 from fixture/pr-102", "pr-102")
$Trunc = Join-Path $TmpDir "trunc-shallow"
$truncUrl = if ($TruncSrc -match '^[A-Za-z]:') { "file:///" + ($TruncSrc -replace '\\', '/') } else { "file://" + $TruncSrc }
Invoke-Git $TmpDir @("clone", "-q", "--depth", "2", $truncUrl, $Trunc)
$r = Invoke-Engine @("lifecycle", "--repo", $Trunc, "--rev", "HEAD")
Check ($r.Rc -eq 0) "truncated-boundary lifecycle exits 0"
Check-Contains "truncated-boundary still counts the visible merge" $r.Text "PR|number=102|"
$truncTotal = Get-Line $r.Text "LIFECYCLE_TOTAL|"
$truncIncomplete = Get-Field $truncTotal "branch_measurements_incomplete"
Check ($truncIncomplete -eq "1") "truncated-boundary discloses the truncation"
Check (-not $r.Text.Contains("unsupported_nested_branch_merges=1")) "truncated-boundary never counts a boundary root as a nested merge"

# False-incomplete regression: complete history where a feature branch
# commits, main advances independently, main is merged into the feature
# branch, then the feature branch is merged into main. The available merge
# base must be recognized and the complete ancestry must NOT be marked
# incomplete.
$Sync = Join-Path $TmpDir "sync"
New-Item -ItemType Directory -Path (Join-Path $Sync "docs/tasks") -Force | Out-Null
GitFixture $Sync
Write-Utf8 (Join-Path $Sync "README.md") "# Sync fixture`n"
CommitAll $Sync "fixture: seed sync repo"
Invoke-Git $Sync @("checkout", "-q", "-b", "feature")
Write-Utf8 (Join-Path $Sync "feature.txt") "feature work`n"
CommitAll $Sync "feat: feature work"
Invoke-Git $Sync @("checkout", "-q", "main")
Write-Utf8 (Join-Path $Sync "main-side.txt") "main work`n"
CommitAll $Sync "chore: main advances"
Invoke-Git $Sync @("checkout", "-q", "feature")
Invoke-Git $Sync @("merge", "-q", "--no-edit", "main")
Invoke-Git $Sync @("checkout", "-q", "main")
Invoke-Git $Sync @("merge", "--no-ff", "-q", "-m", "Merge pull request #1 from fixture/feature", "feature")
$r = Invoke-Engine @("lifecycle", "--repo", $Sync, "--rev", "HEAD")
Check ($r.Rc -eq 0) "synced-branch lifecycle exits 0"
Check-Contains "synced-branch reports full history" $r.Text "HISTORY|shallow=false|"
$syncTotal = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check-Contains "synced-branch counts the PR" $r.Text "all_prs=1|"
$syncIncomplete = Get-Field $syncTotal "branch_measurements_incomplete"
Check ($syncIncomplete -eq "0") "synced-branch ancestry is not falsely marked incomplete"
Check (-not $r.Text.Contains("branch_measurement_incomplete")) "synced-branch emits no incomplete-branch disclosure"

# Inside/outside-target parity: the identical shallow target must classify
# identically whether measured from inside the repository or from outside.
$D5Dir = Join-Path $TmpDir "three-clone-depth5"
$inside = & pwsh -NoProfile -Command "Set-Location '$D5Dir'; & '$PsWrapper' lifecycle --repo . --rev HEAD 2>&1"
$insideText = (TextOf $inside) -replace "`r", ""
Check ($insideText.Contains("PR|number=101|")) "depth-five from inside target still counts the PR"
Check ($insideText.Contains("branch_history=complete|")) "depth-five from inside target stays complete"
Check (-not $insideText.Contains("branch_measurement_incomplete")) "depth-five from inside target emits no false shallow-cut"
$outside = & pwsh -NoProfile -File $PsWrapper lifecycle --repo $D5Dir --rev HEAD 2>&1
$outsideText = (TextOf $outside) -replace "`r", ""
Check ($insideText -eq $outsideText) "depth-five inside/outside-target outputs identical"

# Genuine branch-exclusive truncation: a deeper PR branch cut at the boundary
# leaves the branch commits below the cut unmeasurable while the landed scope
# stays complete.
$ExclSrc = Join-Path $TmpDir "excl-src"
Copy-FixtureRepo $ExclSrc
GitFixture $ExclSrc
CommitAll $ExclSrc "fixture: seed exclusive repo"
Invoke-Git $ExclSrc @("checkout", "-q", "-b", "pr-201")
Write-Utf8 (Join-Path $ExclSrc "branch-1.txt") "branch file 1`n"
CommitAll $ExclSrc "feat: branch work 1 (#201)"
Write-Utf8 (Join-Path $ExclSrc "branch-2.txt") "branch file 2`n"
CommitAll $ExclSrc "feat: branch work 2 (#201)"
Append-Utf8 (Join-Path $ExclSrc "docs/tasks/TASK-2026-01-01-alpha.md") "`n- dedicated reconciliation line`n"
CommitAll $ExclSrc "docs: dedicated reconciliation for alpha (#201)"
Invoke-Git $ExclSrc @("checkout", "-q", "main")
Invoke-Git $ExclSrc @("merge", "--no-ff", "-q", "-m", "Merge pull request #201 from fixture/pr-201", "pr-201")
$Excl = Join-Path $TmpDir "excl-shallow"
$exclUrl = if ($ExclSrc -match '^[A-Za-z]:') { "file:///" + ($ExclSrc -replace '\\', '/') } else { "file://" + $ExclSrc }
Invoke-Git $TmpDir @("clone", "-q", "--depth", "2", $exclUrl, $Excl)
$r = Invoke-Engine @("lifecycle", "--repo", $Excl, "--rev", "HEAD")
Check ($r.Rc -eq 0) "branch-exclusive truncation exits 0"
Check-Contains "branch-exclusive truncation retains landed PR" $r.Text "PR|number=201|"
Check-Contains "branch-exclusive truncation retains landed record file" $r.Text "record_files=1"
$exclTotal = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $exclTotal "branch_measurements_incomplete") -eq "1") "branch-exclusive truncation discloses incomplete measurement"
Check-Contains "branch-exclusive truncation marks boundary root unattributable" $r.Text "branch_commits_unattributable=1"

# Available merge base different from the first parent (synced branch):
# complete ancestry must never be marked incomplete.
$Sync2 = Join-Path $TmpDir "sync2"
New-Item -ItemType Directory -Path (Join-Path $Sync2 "docs/tasks") -Force | Out-Null
GitFixture $Sync2
Write-Utf8 (Join-Path $Sync2 "README.md") "# Sync2 fixture`n"
CommitAll $Sync2 "fixture: seed sync2 repo"
Invoke-Git $Sync2 @("checkout", "-q", "-b", "feature")
Write-Utf8 (Join-Path $Sync2 "feature.txt") "feature work`n"
CommitAll $Sync2 "feat: feature work"
Invoke-Git $Sync2 @("checkout", "-q", "main")
Write-Utf8 (Join-Path $Sync2 "main-side.txt") "main work`n"
CommitAll $Sync2 "chore: main advances"
Invoke-Git $Sync2 @("checkout", "-q", "feature")
# Merge main into the feature branch as a real merge commit so the later PR
# merge has a merge base that differs from the first parent.
Invoke-Git $Sync2 @("merge", "--no-ff", "-q", "-m", "sync main into feature", "main")
Invoke-Git $Sync2 @("checkout", "-q", "main")
Write-Utf8 (Join-Path $Sync2 "post-sync.txt") "post-sync main work`n"
CommitAll $Sync2 "chore: post-sync main work"
Invoke-Git $Sync2 @("merge", "--no-ff", "-q", "-m", "Merge pull request #1 from fixture/feature", "feature")
$sync2BaseOut = & git -C $Sync2 merge-base "HEAD^1" "HEAD^2" 2>$null
$sync2P1Out = & git -C $Sync2 rev-parse "HEAD^1" 2>$null
$sync2Base = if ($null -ne $sync2BaseOut) { ([string]($sync2BaseOut | Select-Object -First 1)).Trim() } else { "" }
$sync2P1 = if ($null -ne $sync2P1Out) { ([string]($sync2P1Out | Select-Object -First 1)).Trim() } else { "" }
Check (($sync2Base.Length -ge 40) -and ($sync2Base -ne $sync2P1)) "sync2 merge base differs from first parent"
$r = Invoke-Engine @("lifecycle", "--repo", $Sync2, "--rev", "HEAD")
Check ($r.Rc -eq 0) "sync2 lifecycle exits 0"
$sync2Total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $sync2Total "branch_measurements_incomplete") -eq "0") "sync2 ancestry is not falsely marked incomplete"
Check (-not $r.Text.Contains("branch_measurement_incomplete")) "sync2 emits no incomplete-branch disclosure"

# Linked-worktree path resolution: a worktree of the shallow clone must read
# the shallow metadata of its own git dir without crashing or silently
# inferring complete history.
$WtLink = Join-Path $TmpDir "wt-link"
$wtOut = & git -C (Join-Path $TmpDir "three-clone-depth2") worktree add -q $WtLink HEAD 2>&1
if (Test-Path $WtLink) {
    $r = Invoke-Engine @("lifecycle", "--repo", $WtLink, "--rev", "HEAD")
    Check ($r.Rc -eq 0) "linked-worktree lifecycle exits 0"
    Check-Contains "linked-worktree retains the visible merge" $r.Text "PR|number=101|"
    Check-Contains "linked-worktree discloses unavailable branch ancestry" $r.Text "branch_history=unavailable|"
} else {
    NotOk "linked-worktree creation failed"
}

# Unreadable boundary metadata fails explicitly: a shallow repository whose
# shallow file cannot be read must never be silently treated as complete
# history. On POSIX hosts the fixture makes the shallow file unreadable with
# chmod 000 and requires the explicit exit-2 failure. POSIX permission bits
# do not exist on Windows, where the same condition cannot be reproduced;
# the fixture is skipped there with a notice instead of asserting a failure
# that the platform cannot produce.
$Unread = Join-Path $TmpDir "unreadable-meta"
if ($IsWindows) {
    Write-Output "  SKIP: unreadable shallow metadata fixtures (POSIX permissions are unavailable on Windows)"
} else {
    $unreadUrl = if ($deepSrc -match '^[A-Za-z]:') { "file:///" + ($deepSrc -replace '\\', '/') } else { "file://" + $deepSrc }
    Invoke-Git $TmpDir @("clone", "-q", "--depth", "5", $unreadUrl, $Unread)
    $shallowPathOut = & git -C $Unread rev-parse --path-format=absolute --git-path shallow 2>$null
    $shallowPath = if ($null -ne $shallowPathOut) { ([string]($shallowPathOut | Select-Object -First 1)).Trim() } else { "" }
    if ($shallowPath -and (Test-Path $shallowPath -PathType Leaf)) {
        chmod 000 $shallowPath
        $r = Invoke-Engine @("lifecycle", "--repo", $Unread, "--rev", "HEAD")
        Check ($r.Rc -eq 2) "unreadable shallow metadata fails explicitly (exit 2)"
        Check ($r.Text.Contains("W2_ERROR|SHALLOW_METADATA_UNREADABLE|") -or $r.Text.Contains("W2_ERROR|GIT_FAILED|")) "unreadable shallow metadata names an explicit error"
        chmod 644 $shallowPath
    } else {
        NotOk "unreadable-meta fixture: no shallow file to disturb"
    }
}

# ---------------------------------------------------------------------------
# Boundary-measured-history regression fixtures. The measured PR branch
# history is p1..p2; a shallow boundary outside that range (unrelated
# main-side commits) never truncates the PR, while a boundary inside it does.
# Each topology is compared complete vs shallow on the same source.
# ---------------------------------------------------------------------------
function Build-UnrelatedMainSrc {
    param([string]$Dir)
    New-Item -ItemType Directory -Path (Join-Path $Dir "docs/tasks") -Force | Out-Null
    GitFixture $Dir
    Write-Utf8 (Join-Path $Dir "README.md") "# Seed`n"
    Write-Utf8 (Join-Path $Dir "docs/tasks/TASK-2026-01-01-alpha.md") "# Alpha`n`n- **Completion State**: Completed`n"
    CommitAll $Dir "fixture: seed unrelated-main repo"
    Invoke-Git $Dir @("checkout", "-q", "-b", "feature")
    Append-Utf8 (Join-Path $Dir "docs/tasks/TASK-2026-01-01-alpha.md") "`n- feature reconciliation line`n"
    CommitAll $Dir "docs: feature record update (#101)"
    Invoke-Git $Dir @("checkout", "-q", "main")
    Invoke-Git $Dir @("checkout", "-q", "-b", "unrelated")
    foreach ($i in 1..7) {
        Write-Utf8 (Join-Path $Dir "unrelated-$i.txt") "unrelated $i`n"
        CommitAll $Dir "chore: unrelated $i"
    }
    Invoke-Git $Dir @("checkout", "-q", "main")
    Invoke-Git $Dir @("merge", "--no-ff", "-q", "-m", "Merge branch 'unrelated'", "unrelated")
    Invoke-Git $Dir @("merge", "--no-ff", "-q", "-m", "Merge pull request #101 from fixture/feature", "feature")
}

# 1. Unrelated main-side truncation with available base: the seven unrelated
# commits land on main before the feature PR, so at depths 4 and 5 the shallow
# boundaries sit on unrelated main-side ancestry outside p1..p2. The feature
# history is complete and the merge base is available: the PR must stay
# complete, matching the complete-clone classification.
$UmSrc = Join-Path $TmpDir "unrelated-main-src"
Build-UnrelatedMainSrc $UmSrc
$umUrl = if ($UmSrc -match '^[A-Za-z]:') { "file:///" + ($UmSrc -replace '\\', '/') } else { "file://" + $UmSrc }
foreach ($spec in @(@("full", "complete"), @("4", "shallow"), @("5", "shallow"))) {
    $depth = $spec[0]
    $label = $spec[1]
    $clone = Join-Path $TmpDir ("unrelated-main-" + $label + "-" + $depth)
    if ($depth -eq "full") {
        Invoke-Git $TmpDir @("clone", "-q", $umUrl, $clone)
    } else {
        Invoke-Git $TmpDir @("clone", "-q", "--depth", $depth, $umUrl, $clone)
    }
    $r = Invoke-Engine @("lifecycle", "--repo", $clone, "--rev", "HEAD")
    Check ($r.Rc -eq 0) "unrelated-main $label(depth-$depth) lifecycle exits 0"
    Check-Contains "unrelated-main $label(depth-$depth) counts the feature PR" $r.Text "PR|number=101|"
    Check-Contains "unrelated-main $label(depth-$depth) feature history stays complete" $r.Text "branch_history=complete|"
    $umTotal = Get-Line $r.Text "LIFECYCLE_TOTAL|"
    Check ((Get-Field $umTotal "branch_measurements_incomplete") -eq "0") "unrelated-main $label(depth-$depth) incomplete counter is 0"
    Check (-not $r.Text.Contains("branch_measurement_incomplete")) "unrelated-main $label(depth-$depth) emits no false shallow-cut"
}

# 2/3. Genuine feature-side truncation with available base vs complete
# comparison: a two-commit feature branch where the shallow cut lands inside
# or outside the feature branch history. Depth 5 keeps the whole feature
# history (complete); a deeper cut that puts a boundary inside p1..p2 but not
# p1 discloses the truncation while retaining the landed PR.
$FsSrc = Join-Path $TmpDir "feature-cut-src"
New-Item -ItemType Directory -Path (Join-Path $FsSrc "docs/tasks") -Force | Out-Null
GitFixture $FsSrc
Write-Utf8 (Join-Path $FsSrc "README.md") "# Seed`n"
Write-Utf8 (Join-Path $FsSrc "docs/tasks/TASK-2026-01-01-alpha.md") "# Alpha`n`n- **Completion State**: Completed`n"
CommitAll $FsSrc "fixture: seed feature-cut repo"
foreach ($i in 1..3) {
    Write-Utf8 (Join-Path $FsSrc "u$i.txt") "u$i`n"
    CommitAll $FsSrc "chore: u$i"
}
Invoke-Git $FsSrc @("checkout", "-q", "-b", "feature")
Write-Utf8 (Join-Path $FsSrc "f1.txt") "f1`n"
CommitAll $FsSrc "feat: f1 (#101)"
Append-Utf8 (Join-Path $FsSrc "docs/tasks/TASK-2026-01-01-alpha.md") "`n- feature reconciliation line`n"
CommitAll $FsSrc "docs: f2 (#101)"
Invoke-Git $FsSrc @("checkout", "-q", "main")
Invoke-Git $FsSrc @("merge", "--no-ff", "-q", "-m", "Merge pull request #101 from fixture/feature", "feature")
$fsUrl = if ($FsSrc -match '^[A-Za-z]:') { "file:///" + ($FsSrc -replace '\\', '/') } else { "file://" + $FsSrc }
Invoke-Git $TmpDir @("clone", "-q", $fsUrl, (Join-Path $TmpDir "feature-cut-complete"))
$fsComplete = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "feature-cut-complete"), "--rev", "HEAD")
Check-Contains "feature-cut complete stays complete" $fsComplete.Text "branch_history=complete|"
Invoke-Git $TmpDir @("clone", "-q", "--depth", "5", $fsUrl, (Join-Path $TmpDir "feature-cut-d5"))
$r = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "feature-cut-d5"), "--rev", "HEAD")
Check ($r.Rc -eq 0) "feature-cut depth-five lifecycle exits 0"
Check-Contains "feature-cut depth-five feature history stays complete" $r.Text "branch_history=complete|"
$fs5Total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $fs5Total "branch_measurements_incomplete") -eq "0") "feature-cut depth-five incomplete counter is 0"
Invoke-Git $TmpDir @("clone", "-q", "--depth", "4", $fsUrl, (Join-Path $TmpDir "feature-cut-d4"))
$r = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "feature-cut-d4"), "--rev", "HEAD")
Check ($r.Rc -eq 0) "feature-cut depth-four lifecycle exits 0"
Check-Contains "feature-cut depth-four retains the landed PR" $r.Text "PR|number=101|"
Check-Contains "feature-cut depth-four retains the landed record file" $r.Text "record_files=1"
Check-Contains "feature-cut depth-four stays complete" $r.Text "branch_history=complete|"
$fs4Total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $fs4Total "branch_measurements_incomplete") -eq "0") "feature-cut depth-four incomplete counter is 0"
Check (-not $r.Text.Contains("branch_measurement_incomplete")) "feature-cut depth-four emits no shallow-cut disclosure"

# Synced-branch genuine truncation with available base: the reviewer
# topology. A feature branch synced with main (main merged into the feature
# branch with --no-ff) gives p2 a second ancestry path to the merge base
# while its first-parent feature history can still be truncated by a shallow
# cut inside the feature commits. Complete: 7 branch commits, complete.
# Depth 5 and 4: base available, truncated first-parent history, shallow-cut
# disclosed. Depth 2: base unavailable, disclosed with the landed PR
# retained.
$SyncSrc = Join-Path $TmpDir "synced-cut-src"
New-Item -ItemType Directory -Path (Join-Path $SyncSrc "docs/tasks") -Force | Out-Null
GitFixture $SyncSrc
Write-Utf8 (Join-Path $SyncSrc "README.md") "# Seed`n"
CommitAll $SyncSrc "chore: seed 1"
foreach ($i in 2..5) {
    Write-Utf8 (Join-Path $SyncSrc "s$i.txt") "s$i`n"
    CommitAll $SyncSrc "chore: seed $i"
}
Write-Utf8 (Join-Path $SyncSrc "docs/tasks/TASK-2026-01-01-alpha.md") "# Task Record: Alpha`n`n- **Completion State**: In Progress`n"
CommitAll $SyncSrc "docs: add alpha task record"
Invoke-Git $SyncSrc @("checkout", "-q", "-b", "feature")
foreach ($i in 1..5) {
    Write-Utf8 (Join-Path $SyncSrc "f$i.txt") "f$i`n"
    CommitAll $SyncSrc "feat: feature $i"
}
Append-Utf8 (Join-Path $SyncSrc "docs/tasks/TASK-2026-01-01-alpha.md") "`n- **Completion State**: Completed`n"
CommitAll $SyncSrc "docs: complete alpha task record"
Invoke-Git $SyncSrc @("checkout", "-q", "main")
Write-Utf8 (Join-Path $SyncSrc "indep.txt") "independent`n"
CommitAll $SyncSrc "chore: independent main commit"
Invoke-Git $SyncSrc @("checkout", "-q", "feature")
Invoke-Git $SyncSrc @("merge", "--no-ff", "-q", "-m", "sync main into feature", "main")
Invoke-Git $SyncSrc @("checkout", "-q", "main")
Invoke-Git $SyncSrc @("merge", "--no-ff", "-q", "-m", "Merge pull request #101 from fixture/feature", "feature")
$syncUrl = if ($SyncSrc -match '^[A-Za-z]:') { "file:///" + ($SyncSrc -replace '\\', '/') } else { "file://" + $SyncSrc }
Invoke-Git $TmpDir @("clone", "-q", $syncUrl, (Join-Path $TmpDir "synced-cut-complete"))
$r = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "synced-cut-complete"), "--rev", "HEAD")
Check ($r.Rc -eq 0) "synced-cut complete lifecycle exits 0"
$syncCompletePr = Get-Line $r.Text "PR|number=101|"
Check ((Get-Field $syncCompletePr "commits") -eq "7") "synced-cut complete has 7 branch commits"
Check-Contains "synced-cut complete stays complete" $r.Text "branch_history=complete|"
$syncCompleteTotal = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $syncCompleteTotal "branch_measurements_incomplete") -eq "0") "synced-cut complete incomplete counter is 0"
Invoke-Git $TmpDir @("clone", "-q", "--depth", "5", $syncUrl, (Join-Path $TmpDir "synced-cut-d5"))
$r = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "synced-cut-d5"), "--rev", "HEAD")
Check ($r.Rc -eq 0) "synced-cut depth-five lifecycle exits 0"
Check-Contains "synced-cut depth-five retains the landed PR" $r.Text "PR|number=101|"
$syncD5Pr = Get-Line $r.Text "PR|number=101|"
Check ((Get-Field $syncD5Pr "commits") -eq "4") "synced-cut depth-five has 4 branch commits"
Check-Contains "synced-cut depth-five discloses the feature-side truncation" $r.Text "branch_history=shallow-cut|"
Check-Contains "synced-cut depth-five names the truncating boundary" $r.Text "reason=shallow-boundary-truncates-branch-history"
$syncD5Total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $syncD5Total "branch_measurements_incomplete") -eq "1") "synced-cut depth-five incomplete counter is exactly 1"
Invoke-Git $TmpDir @("clone", "-q", "--depth", "4", $syncUrl, (Join-Path $TmpDir "synced-cut-d4"))
$r = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "synced-cut-d4"), "--rev", "HEAD")
Check ($r.Rc -eq 0) "synced-cut depth-four lifecycle exits 0"
Check-Contains "synced-cut depth-four retains the landed PR" $r.Text "PR|number=101|"
$syncD4Pr = Get-Line $r.Text "PR|number=101|"
Check ((Get-Field $syncD4Pr "commits") -eq "3") "synced-cut depth-four has 3 branch commits"
Check-Contains "synced-cut depth-four discloses the feature-side truncation" $r.Text "branch_history=shallow-cut|"
$syncD4Total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $syncD4Total "branch_measurements_incomplete") -eq "1") "synced-cut depth-four incomplete counter is exactly 1"
Invoke-Git $TmpDir @("clone", "-q", "--depth", "2", $syncUrl, (Join-Path $TmpDir "synced-cut-d2"))
$r = Invoke-Engine @("lifecycle", "--repo", (Join-Path $TmpDir "synced-cut-d2"), "--rev", "HEAD")
Check ($r.Rc -eq 0) "synced-cut depth-two lifecycle exits 0"
Check-Contains "synced-cut depth-two retains the landed PR" $r.Text "PR|number=101|"
$syncD2Total = Get-Line $r.Text "LIFECYCLE_TOTAL|"
Check ((Get-Field $syncD2Total "branch_measurements_incomplete") -eq "1") "synced-cut depth-two incomplete counter is exactly 1"
Check-Contains "synced-cut depth-two discloses unavailable ancestry" $r.Text "branch_history=unavailable|"

# Read-chain fixture.
function Get-NormalizedBytes {
    param([string]$Path)
    $text = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8) -replace "`r", ""
    return [System.Text.Encoding]::UTF8.GetByteCount($text)
}
$balBytes = Get-NormalizedBytes (Join-Path $Fixtures "mini-repo/templates/agent-directive-template.md")
$liteBytes = Get-NormalizedBytes (Join-Path $Fixtures "mini-repo/templates/agent-directive-lite-template.md")

$r = Invoke-Engine @("read-chain", "--repo", $Mini, "--rev", "HEAD", "--tokenizer", "off", "--strict")
Check ($r.Rc -eq 0) "read-chain fixture exits 0"
Check-Contains "read-chain selects median L2 Lite record" $r.Text "READ_CHAIN_SAMPLE|chain=L2-pr|level=L2|selection=median-completed-Lite-median-proxy-tokens|path=docs/tasks/TASK-2026-01-01-alpha.md|"
Check-Contains "read-chain selects median L3 Full record" $r.Text "READ_CHAIN_SAMPLE|chain=L3-release|level=L3|selection=median-completed-Full-median-proxy-tokens|path=docs/tasks/TASK-2026-01-02-beta.md|"
Check-Contains "read-chain keeps observed telemetry UNMEASURED" $r.Text "READ_CHAIN_OBSERVED|category=observed-host-telemetry|status=UNMEASURED|"
Check-Contains "read-chain tokenizer-off emits UNMEASURED" $r.Text "TOKENIZER_UNMEASURED|status=UNMEASURED|reason=disabled-by-flag"
Check-Contains "read-chain L0 balanced equals directive bytes" $r.Text "READ_CHAIN|chain=L0-direct|level=L0|scenario=direct|profile=balanced|view=minimal|events=1|full_file_events=1|excerpt_events=0|mandatory_events=1|conditional_events=0|absent_edges=0|cumulative_bytes=$balBytes|unique_bytes=$balBytes|repeated_bytes=0|"
Check-Contains "read-chain L0 lite equals lite directive bytes" $r.Text "READ_CHAIN|chain=L0-direct|level=L0|scenario=direct|profile=lite|view=minimal|events=1|full_file_events=1|excerpt_events=0|mandatory_events=1|conditional_events=0|absent_edges=0|cumulative_bytes=$liteBytes|unique_bytes=$liteBytes|repeated_bytes=0|"
$l2Min = Get-Line $r.Text "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=balanced|view=minimal|"
$l2Def = Get-Line $r.Text "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=balanced|view=default|"
$l2Ext = Get-Line $r.Text "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=balanced|view=extended|"
Check (([int](Get-Field $l2Def "cumulative_bytes") -gt [int](Get-Field $l2Min "cumulative_bytes")) -and ([int](Get-Field $l2Ext "cumulative_bytes") -gt [int](Get-Field $l2Def "cumulative_bytes"))) "read-chain apertures grow cumulative bytes"
Check (([int](Get-Field $l2Ext "repeated_bytes") -gt 0) -and ([int](Get-Field $l2Ext "unique_bytes") -lt [int](Get-Field $l2Ext "cumulative_bytes"))) "read-chain extended view separates repeated overlap"
Check (([int](Get-Field $l2Def "mandatory_bytes") -gt 0) -and ([int](Get-Field $l2Def "conditional_bytes") -gt 0) -and ([int](Get-Field $l2Def "ceremony_context_bytes") -gt [int](Get-Field $l2Def "task_payload_bytes"))) "read-chain separates mandatory/conditional and ceremony/task payload"
Check (([int](Get-Field $l2Def "full_file_events") -gt 0) -and ([int](Get-Field $l2Def "excerpt_events") -gt 0)) "read-chain separates full files from excerpts"

$r = Invoke-Engine @("read-chain", "--repo", $Mini, "--rev", "HEAD", "--profile", "lite", "--tokenizer", "auto", "--strict")
Check ($r.Rc -eq 0) "read-chain optional tokenizer run exits 0"
Check ($r.Text.Contains("TOKENIZER_PROVENANCE|status=measured|") -or $r.Text.Contains("TOKENIZER_UNMEASURED|status=UNMEASURED|")) "read-chain tokenizer auto preserves category"
Check-Contains "read-chain profile lite emits lite rows" $r.Text "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=lite|view=minimal|"
Check (-not $r.Text.Contains("profile=balanced|view=default|")) "read-chain profile lite excludes balanced rows"

$Missing = Join-Path $TmpDir "missing-read"
Copy-FixtureRepo $Missing
GitFixture $Missing
Remove-Item (Join-Path $Missing "workflows/fix.md") -Force
CommitAll $Missing "fixture: remove mandatory fix workflow"
$r = Invoke-Engine @("read-chain", "--repo", $Missing, "--rev", "HEAD", "--tokenizer", "off")
Check ($r.Rc -eq 2) "read-chain missing mandatory file fails closed"
Check-Contains "read-chain missing mandatory file names error" $r.Text "W2_ERROR|MISSING_REQUIRED_READ_CHAIN_FILE|"
$r = Invoke-Engine @("read-chain", "--repo", $Mini, "--rev", "HEAD", "--profile", "nope")
Check ($r.Rc -eq 2) "read-chain bad profile exits 2"
Check-Contains "read-chain bad profile names error" $r.Text "W2_ERROR|BAD_ARGS|"

# Session fixtures.
$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/basic/session.jsonl"), "--label", "basic")
Check ($r.Rc -eq 0) "session basic exits 0"
Check-Contains "session basic parses usage and user input" $r.Text "SESSION|label=basic|model=fixture-model|usage_rows=1|agent_response_steps=2|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|user_input_events=1|input_tokens=10|output_tokens=5|thinking_tokens=2|cache_read_tokens=3|total_tokens_reported=15|coverage_note=usage_rows_are_measured_subtotals_not_complete_totals|user_input_note=user-input-events-not-approval-interruptions"
Check-Contains "session basic computes read bytes" $r.Text "SESSION_READS|label=basic|read_events=4|full_file_reads=2|excerpt_reads=2|full_file_bytes=200|excerpt_bytes=100|cumulative_read_bytes=300|unique_read_bytes=200|repeated_read_bytes=100|distinct_paths=2|reread_path_calls=2|unmeasured_reads=0|unique_bytes_definition=exact-read-unit-uniqueness-sum-distinct-path-access-start-end-units-not-content-union"
Check-Contains "session basic classifies state reads" $r.Text "SESSION_READ_CLASS|label=basic|class=state|reads=3|full_reads=2|excerpt_reads=1|bytes=260|unmeasured_reads=0"
Check-Contains "session basic classifies workflow reads" $r.Text "SESSION_READ_CLASS|label=basic|class=workflow|reads=1|full_reads=0|excerpt_reads=1|bytes=40|unmeasured_reads=0"
Check-Contains "session aggregate is labelled historical fixture" $r.Text "note=historical-fixture-captures-are-not-W2.1b-real-work-baseline"
Check-Contains "session partial coverage emits explicit completeness UNMEASURED" $r.Text "SESSION_UNMEASURED|label=basic|field=host_token_usage_completeness|status=not-measured|reason=1-of-2-eligible-responses-carried-no-usage-object"
# Permanent absent/partial/complete coverage regression. Zero usage-bearing
# responses classify as absent regardless of eligible-response count; mixed
# coverage is partial; full coverage is complete. Coverage sessions are
# generated synthetically in the temp directory so the shared fixture set
# keeps its exact file count. Measured subtotals and UNMEASURED semantics
# are preserved.
$Cov = Join-Path $TmpDir "coverage-sessions"
New-Item -ItemType Directory -Path $Cov -Force | Out-Null
Write-Utf8 (Join-Path $Cov "multi-eligible-no-usage.jsonl") "{`"event`":`"init`",`"init`":{`"model`":`"m`"}}`n{`"event`":`"step_update`",`"step_update`":{`"step_type`":`"agent_response`",`"state`":`"DONE`"}}`n{`"event`":`"step_update`",`"step_update`":{`"step_type`":`"agent_response`",`"state`":`"DONE`"}}`n{`"event`":`"step_update`",`"step_update`":{`"step_type`":`"agent_response`",`"state`":`"DONE`"}}`n"
Write-Utf8 (Join-Path $Cov "complete-coverage.jsonl") "{`"event`":`"init`",`"init`":{`"model`":`"m`"}}`n{`"event`":`"step_update`",`"step_update`":{`"step_type`":`"agent_response`",`"state`":`"DONE`",`"usage`":{`"input_tokens`":4,`"output_tokens`":2,`"thinking_tokens`":1,`"cache_read_tokens`":1,`"total_tokens`":6}}}`n"
$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/no-usage/session.jsonl"), "--label", "no-usage")
Check-Contains "zero-eligible zero-usage classifies absent" $r.Text "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=0|absent_usage_sessions=1|eligible_responses=0|usage_bearing_responses=0|responses_missing_usage=0|coverage=absent|"
$r = Invoke-Engine @("session", "--session", (Join-Path $Cov "multi-eligible-no-usage.jsonl"), "--label", "multi-no-usage")
Check-Contains "multi-eligible zero-usage classifies absent" $r.Text "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=0|absent_usage_sessions=1|eligible_responses=3|usage_bearing_responses=0|responses_missing_usage=3|coverage=absent|"
Check-Contains "multi-eligible zero-usage keeps token fields UNMEASURED" $r.Text "input_tokens=UNMEASURED|output_tokens=UNMEASURED|thinking_tokens=UNMEASURED|cache_read_tokens=UNMEASURED|total_tokens_reported=UNMEASURED|"
$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/basic/session.jsonl"), "--label", "basic")
Check-Contains "mixed coverage classifies partial" $r.Text "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|coverage=partial|"
$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/partial-usage/session.jsonl"), "--label", "partial")
Check-Contains "partial-usage keeps measured subtotal and missing fields UNMEASURED" $r.Text "input_tokens=7|output_tokens=UNMEASURED"
Check-Contains "partial-usage classifies partial (usage-bearing present, fields incomplete)" $r.Text "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|eligible_responses=1|usage_bearing_responses=1|responses_missing_usage=0|coverage=partial|"
$r = Invoke-Engine @("session", "--session", (Join-Path $Cov "complete-coverage.jsonl"), "--label", "complete")
Check-Contains "complete coverage classifies complete" $r.Text "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=1|partial_usage_sessions=0|absent_usage_sessions=0|eligible_responses=1|usage_bearing_responses=1|responses_missing_usage=0|coverage=complete|"
# Permanent aggregate-coverage regression: the basic fixture has exactly two
# eligible responses, one usage-bearing response, so its aggregate coverage
# must be partial, with the observed subtotal preserved and the incomplete
# session never reported as fully measured.
$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/basic/session.jsonl"), "--label", "basic")
Check-Contains "session basic aggregate coverage is partial" $r.Text "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|coverage=partial|"
Check-Contains "session basic aggregate carries coverage categories" $r.Text "OBSERVED_AGGREGATE|sessions=1|usage_rows=1|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|usage_coverage=partial|"

$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/no-usage/session.jsonl"), "--label", "no-usage")
Check ($r.Rc -eq 0) "session no-usage exits 0"
Check-Contains "session no-usage marks tokens UNMEASURED" $r.Text "SESSION|label=no-usage|model=fixture-model|usage_rows=0|agent_response_steps=0|eligible_responses=0|usage_bearing_responses=0|responses_missing_usage=0|user_input_events=1|input_tokens=UNMEASURED|output_tokens=UNMEASURED|thinking_tokens=UNMEASURED|cache_read_tokens=UNMEASURED|total_tokens_reported=UNMEASURED|"
Check-Contains "session no-usage emits unmeasured telemetry line" $r.Text "SESSION_UNMEASURED|label=no-usage|field=host_token_usage|status=not-measured|reason=no-agent-response-usage-events"
Check-Contains "session no-usage reports zero read events" $r.Text "SESSION_READS|label=no-usage|read_events=0|full_file_reads=0|excerpt_reads=0|full_file_bytes=0|excerpt_bytes=0|cumulative_read_bytes=0|unique_read_bytes=0|repeated_read_bytes=0|distinct_paths=0|reread_path_calls=0|unmeasured_reads=0"

$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/partial-usage/session.jsonl"), "--label", "partial")
Check ($r.Rc -eq 0) "session partial usage exits 0"
Check-Contains "session partial usage preserves measured fields" $r.Text "SESSION|label=partial|model=fixture-model|usage_rows=1|agent_response_steps=1|eligible_responses=1|usage_bearing_responses=1|responses_missing_usage=0|user_input_events=0|input_tokens=7|output_tokens=UNMEASURED|thinking_tokens=UNMEASURED|cache_read_tokens=UNMEASURED|total_tokens_reported=UNMEASURED|"
Check-Contains "session partial usage names missing fields" $r.Text "SESSION_UNMEASURED|label=partial|field=output_tokens,thinking_tokens,cache_read_tokens,total_tokens|status=not-measured|"

$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/unmeasured-read/session.jsonl"), "--label", "unmeasured-read")
Check ($r.Rc -eq 0) "session unmeasured read exits 0"
Check-Contains "session unmeasured read marks bytes UNMEASURED" $r.Text "SESSION_READS|label=unmeasured-read|read_events=1|full_file_reads=1|excerpt_reads=0|full_file_bytes=UNMEASURED|excerpt_bytes=UNMEASURED|cumulative_read_bytes=UNMEASURED|unique_read_bytes=UNMEASURED|repeated_read_bytes=UNMEASURED|distinct_paths=1|reread_path_calls=0|unmeasured_reads=1"
Check-Contains "session unmeasured read explains missing output" $r.Text "SESSION_UNMEASURED|label=unmeasured-read|field=read_bytes|status=not-measured|"

$r = Invoke-Engine @("session", "--session-dir", (Join-Path $Fixtures "sessions"))
Check ($r.Rc -eq 0) "session directory aggregate exits 0"
Check-Contains "session aggregate counts sessions and unmeasured rows" $r.Text "OBSERVED_AGGREGATE|sessions=4|usage_rows=2|eligible_responses=3|usage_bearing_responses=2|responses_missing_usage=1|complete_usage_sessions=0|partial_usage_sessions=2|absent_usage_sessions=2|usage_coverage=partial|input_tokens=UNMEASURED|"
Check-Contains "session aggregate exposes measured-session read subtotal" $r.Text "measured_read_sessions=3|measured_sessions_cumulative_read_bytes=300|measured_sessions_unique_read_bytes=200|measured_sessions_repeated_read_bytes=100|unmeasured_sessions=3|"

$malformed = Join-Path $TmpDir "malformed.jsonl"
Write-Utf8 $malformed "{broken json`n"
$r = Invoke-Engine @("session", "--session", $malformed)
Check ($r.Rc -eq 2) "session malformed JSONL exits 2"
Check-Contains "session malformed JSONL names error" $r.Text "W2_ERROR|MALFORMED_JSONL|"
foreach ($invalidSpec in @(@("array.jsonl", "MALFORMED_JSONL"), @("null.jsonl", "MALFORMED_JSONL"), @("scalar.jsonl", "MALFORMED_JSONL"), @("unsupported-event.jsonl", "UNSUPPORTED_SESSION_SCHEMA"), @("bad-step-update.jsonl", "UNSUPPORTED_SESSION_SCHEMA"), @("bad-usage-array.jsonl", "UNSUPPORTED_SESSION_SCHEMA"), @("negative-tokens.jsonl", "INVALID_USAGE_VALUE"), @("fractional-tokens.jsonl", "INVALID_USAGE_VALUE"), @("unsafe-tokens.jsonl", "INVALID_USAGE_VALUE"), @("unknown-usage-field.jsonl", "INVALID_USAGE_VALUE"))) {
    $r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "invalid-sessions" $invalidSpec[0]))
    Check ($r.Rc -eq 2) "session invalid fixture $($invalidSpec[0]) exits 2"
    Check-Contains "session invalid fixture $($invalidSpec[0]) names error" $r.Text "W2_ERROR|$($invalidSpec[1])|"
}
$emptySession = Join-Path $TmpDir "empty-session.jsonl"
Write-Utf8 $emptySession ""
$r = Invoke-Engine @("session", "--session", $emptySession)
Check ($r.Rc -eq 2) "session empty file exits 2"
Check-Contains "session empty file names error" $r.Text "W2_ERROR|EMPTY_SESSION_FILE|"
$blankSession = Join-Path $TmpDir "blank-session.jsonl"
Write-Utf8 $blankSession "`n`n"
$r = Invoke-Engine @("session", "--session", $blankSession)
Check ($r.Rc -eq 2) "session blank-lines-only file exits 2"
Check-Contains "session blank-lines-only file names error" $r.Text "W2_ERROR|EMPTY_SESSION_FILE|"
$r = Invoke-Engine @("session", "--session", (Join-Path $TmpDir "not-there.jsonl"))
Check ($r.Rc -eq 2) "session missing file exits 2"
Check-Contains "session missing file names error" $r.Text "W2_ERROR|SESSION_UNREADABLE|"
$r = Invoke-Engine @("session", "--session", (Join-Path $Fixtures "sessions/basic/session.jsonl"), "--session-dir", (Join-Path $Fixtures "sessions"))
Check ($r.Rc -eq 2) "session both file and dir exits 2"
Check-Contains "session both file and dir names error" $r.Text "W2_ERROR|BAD_ARGS|"
$emptyDir = Join-Path $TmpDir "empty-sessions"
New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null
$r = Invoke-Engine @("session", "--session-dir", $emptyDir)
Check ($r.Rc -eq 2) "session empty directory exits 2"
Check-Contains "session empty directory names error" $r.Text "W2_ERROR|NO_SESSIONS|"

$r = Invoke-Engine @("bogus-mode")
Check ($r.Rc -eq 2) "unknown mode exits 2"
Check-Contains "unknown mode names error" $r.Text "W2_ERROR|BAD_MODE|"
$r = Invoke-Engine @("corpus", "--bogus")
Check ($r.Rc -eq 2) "unknown option exits 2"
Check-Contains "unknown option names error" $r.Text "W2_ERROR|BAD_ARGS|"
$r = Invoke-Engine @("corpus", "--rev")
Check ($r.Rc -eq 2) "missing option value exits 2"
Check-Contains "missing option value names error" $r.Text "W2_ERROR|BAD_ARGS|"

$pwshPath = (Get-Command pwsh).Source
$noNode = Join-Path $TmpDir "no-node-bin"
New-Item -ItemType Directory -Path $noNode -Force | Out-Null
$oldPath = $env:PATH
$wrapperOut = $null
$wrapperRc = -1
try {
    $env:PATH = $noNode
    $wrapperOut = & $pwshPath -NoProfile -File $PsWrapper --help 2>&1
    $wrapperRc = $LASTEXITCODE
} finally {
    $env:PATH = $oldPath
}
Check ($wrapperRc -eq 2) "PowerShell wrapper missing node exits 2"
Check-Contains "PowerShell wrapper missing node explains failure" (TextOf $wrapperOut) "measure-w2-baseline: node is required but was not found on PATH"

Cleanup
Write-Output ""
Write-Output "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
Write-Output "Passed: $PASS | Failed: $FAIL"
if ($FAIL -gt 0) {
    Write-Output "❌ W2.1a baseline fixture tests FAILED"
    exit 1
}
Write-Output "✅ W2.1a baseline fixture tests passed"
exit 0
