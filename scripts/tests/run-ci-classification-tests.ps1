# End-to-end regression suite for PromptKit OS CI change classification and
# targeted governance validation (W1.1). Exercises the actual production
# classifier (scripts/classify-ci-changes.ps1) together with production
# validators (validate-execution-control.ps1, validate-release-manifest.ps1).
#
# Run from repository root: pwsh -NoProfile -File scripts/tests/run-ci-classification-tests.ps1

param()

$ErrorActionPreference = 'Continue'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $ScriptDir '../..')).ProviderPath
$Classifier = Join-Path $RepoRoot 'scripts/classify-ci-changes.ps1'
$ExecValidator = Join-Path $RepoRoot 'scripts/validate-execution-control.ps1'
$ManifestValidator = Join-Path $RepoRoot 'scripts/validate-release-manifest.ps1'
$ReleaseRecordsValidator = Join-Path $RepoRoot 'scripts/validate-release-records.ps1'
$ValidSeed = Join-Path $RepoRoot 'scripts/tests/fixtures/execution-control/valid/docs'
$ManifestValidFixture = Join-Path $RepoRoot 'scripts/tests/fixtures/release-manifest/valid'

$script:Pass = 0
$script:Fail = 0

function Pass-Case {
    param([string]$Label)
    Write-Host "  PASS: $Label"
    $script:Pass++
}

function Fail-Case {
    param([string]$Label, [string]$Detail)
    Write-Host "  FAIL: $Label ($Detail)"
    $script:Fail++
}

function Assert-Eq {
    param([string]$Label, [string]$Expected, [string]$Actual)
    if ($Expected -ceq $Actual) {
        Pass-Case $Label
    } else {
        Fail-Case $Label "expected '$Expected', got '$Actual'"
    }
}

function Assert-Exit {
    param([string]$Label, [int]$Expected, [int]$Actual, [string]$Out = '')
    if ($Expected -eq $Actual) {
        Pass-Case $Label
    } else {
        Fail-Case $Label "expected exit $Expected, got $Actual :: $Out"
    }
}

function Get-KV {
    param([string]$Payload, [string]$Key)
    foreach ($line in ($Payload -split "`r?`n")) {
        if ($line.StartsWith("$Key=")) {
            return $line.Substring($Key.Length + 1).Trim()
        }
    }
    return ''
}

function New-SeededRepo {
    param([string]$Dir)
    New-Item -ItemType Directory -Path (Join-Path $Dir 'scripts') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Dir 'docs/tasks') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Dir 'docs/releases') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $RepoRoot 'scripts/validate-authorization-evidence.sh') -Destination (Join-Path $Dir 'scripts/') -Force
    Copy-Item -LiteralPath (Join-Path $RepoRoot 'scripts/validate-authorization-evidence.ps1') -Destination (Join-Path $Dir 'scripts/') -Force
    Get-ChildItem -LiteralPath $ValidSeed | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $Dir 'docs') -Recurse -Force
    }
    Set-Content -LiteralPath (Join-Path $Dir 'README.md') -Value '# Repo README'
    Set-Content -LiteralPath (Join-Path $Dir 'docs/releases/2026-09-10-v1.1.0-evaluation.md') -Value '# Historical Release'
    Set-Content -LiteralPath (Join-Path $Dir 'scripts/placeholder.txt') -Value '# Eval Scenario'
    & git -C $Dir init -q .
    & git -C $Dir config user.email 'test@example.com'
    & git -C $Dir config user.name 'TestUser'
    & git -C $Dir add -A
    & git -C $Dir commit -q -m 'chore: seed baseline'
    return (& git -C $Dir rev-parse HEAD).Trim()
}

function Invoke-Classifier {
    param([string]$Repo, [string]$Event, [string]$Base, [string]$Head)
    $out = & pwsh -NoProfile -File $Classifier -Root $Repo -Event $Event -Base $Base -Head $Head 2>&1 | Out-String
    return @{ Exit = $LASTEXITCODE; Out = $out }
}

$Work = Join-Path ([System.IO.Path]::GetTempPath()) ('ci-cls-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Work -Force | Out-Null

try {
    Write-Host '=== CI Change-Classification & Targeted Validation Tests (PowerShell) ==='

    # 1. Ordinary README.md edit -> lightweight docs lane
    $r1 = Join-Path $Work 'readme-only'
    $b1 = New-SeededRepo $r1
    Add-Content -LiteralPath (Join-Path $r1 'README.md') -Value "`nDocs tweak."
    & git -C $r1 add README.md
    & git -C $r1 commit -q -m 'docs: update readme'
    $h1 = (& git -C $r1 rev-parse HEAD).Trim()
    $c1 = Invoke-Classifier $r1 'pull_request' $b1 $h1
    Assert-Exit '1. Ordinary README edit classifier exit 0' 0 $c1.Exit $c1.Out
    Assert-Eq '1. README edit stays lane=docs' 'docs' (Get-KV $c1.Out 'lane')
    Assert-Eq '1. README edit keeps gov_exec_control=false' 'false' (Get-KV $c1.Out 'gov_exec_control')
    Assert-Eq '1. README edit keeps gov_state=false' 'false' (Get-KV $c1.Out 'gov_state')
    Assert-Eq '1. README edit keeps gov_release_manifest=false' 'false' (Get-KV $c1.Out 'gov_release_manifest')
    Assert-Eq '1. README edit without manifest keeps release_manifest_present=false' 'false' (Get-KV $c1.Out 'release_manifest_present')

    # 2. Valid Task Record -> lane=docs + gov_exec_control=true, validator PASSES
    $r2 = Join-Path $Work 'valid-task'
    $b2 = New-SeededRepo $r2
    Add-Content -LiteralPath (Join-Path $r2 'docs/tasks/TASK-2026-09-08-validator.md') -Value "`n<!-- benign note -->"
    & git -C $r2 add docs/tasks/TASK-2026-09-08-validator.md
    & git -C $r2 commit -q -m 'docs(tasks): note valid record'
    $h2 = (& git -C $r2 rev-parse HEAD).Trim()
    $c2 = Invoke-Classifier $r2 'pull_request' $b2 $h2
    Assert-Exit '2. Valid Task Record classifier exit 0' 0 $c2.Exit $c2.Out
    Assert-Eq '2. Valid Task Record stays lane=docs' 'docs' (Get-KV $c2.Out 'lane')
    Assert-Eq '2. Valid Task Record sets gov_exec_control=true' 'true' (Get-KV $c2.Out 'gov_exec_control')
    $v2 = & pwsh -NoProfile -File $ExecValidator -Root $r2 -Strict -AuthorizationBaseline (Get-KV $c2.Out 'auth_baseline') 2>&1 | Out-String
    Assert-Exit '2. Valid Task Record targeted validator passes' 0 $LASTEXITCODE $v2

    # 3. Invalid Task Record -> gov_exec_control=true, validator FAILS
    $r3 = Join-Path $Work 'invalid-task'
    $b3 = New-SeededRepo $r3
    $badTask = @(
        '# Task Record: Missing Fields'
        '<a id="TASK-2026-12-19-bad"></a>'
        '## Identity'
        '- **Record Type**: `Task Record`'
        '- **Task ID**: `TASK-2026-12-19-bad`'
        '- **Execution State**: `completed`'
    ) -join "`n"
    Set-Content -LiteralPath (Join-Path $r3 'docs/tasks/TASK-2026-12-19-bad.md') -Value $badTask
    & git -C $r3 add docs/tasks/TASK-2026-12-19-bad.md
    & git -C $r3 commit -q -m 'docs(tasks): broken record'
    $h3 = (& git -C $r3 rev-parse HEAD).Trim()
    $c3 = Invoke-Classifier $r3 'pull_request' $b3 $h3
    Assert-Exit '3. Invalid Task Record classifier exit 0' 0 $c3.Exit $c3.Out
    Assert-Eq '3. Invalid Task Record sets gov_exec_control=true' 'true' (Get-KV $c3.Out 'gov_exec_control')
    $v3 = & pwsh -NoProfile -File $ExecValidator -Root $r3 -Strict -AuthorizationBaseline (Get-KV $c3.Out 'auth_baseline') 2>&1 | Out-String
    Assert-Exit '3. Invalid Task Record rejected by validator (exit 1)' 1 $LASTEXITCODE $v3

    # 4. Missing authorization evidence -> gov_exec_control=true, validator FAILS
    $r4 = Join-Path $Work 'missing-authz'
    $b4 = New-SeededRepo $r4
    Add-Content -LiteralPath (Join-Path $r4 'docs/tasks/TASK-2026-09-08-validator.md') -Value '- Commit Evidence Entry: `abcdef1` | Verification Evidence: `ok` | Authorization Source: `PR review`'
    & git -C $r4 add docs/tasks/TASK-2026-09-08-validator.md
    & git -C $r4 commit -q -m 'docs(tasks): missing authz id'
    $h4 = (& git -C $r4 rev-parse HEAD).Trim()
    $c4 = Invoke-Classifier $r4 'pull_request' $b4 $h4
    Assert-Exit '4. Missing authz classifier exit 0' 0 $c4.Exit $c4.Out
    Assert-Eq '4. Missing authz sets gov_exec_control=true' 'true' (Get-KV $c4.Out 'gov_exec_control')
    $v4 = & pwsh -NoProfile -File $ExecValidator -Root $r4 -Strict -AuthorizationBaseline (Get-KV $c4.Out 'auth_baseline') 2>&1 | Out-String
    Assert-Exit '4. Missing authorization evidence rejected (exit 1)' 1 $LASTEXITCODE $v4

    # 5. Invalid release manifest JSON -> gov_release_manifest=true, validator FAILS
    $r5 = Join-Path $Work 'invalid-manifest'
    $b5 = New-SeededRepo $r5
    Set-Content -LiteralPath (Join-Path $r5 'docs/releases/v9.9.9.json') -Value '{"schema_version": "2", "version": "not-semver"}'
    & git -C $r5 add docs/releases/v9.9.9.json
    & git -C $r5 commit -q -m 'docs(releases): bad json manifest'
    $h5 = (& git -C $r5 rev-parse HEAD).Trim()
    $c5 = Invoke-Classifier $r5 'pull_request' $b5 $h5
    Assert-Exit '5. Invalid manifest classifier exit 0' 0 $c5.Exit $c5.Out
    Assert-Eq '5. Invalid manifest keeps lane=docs' 'docs' (Get-KV $c5.Out 'lane')
    Assert-Eq '5. Invalid manifest sets gov_release_manifest=true' 'true' (Get-KV $c5.Out 'gov_release_manifest')
    Assert-Eq '5. Invalid manifest sets release_manifest_present=true' 'true' (Get-KV $c5.Out 'release_manifest_present')
    & pwsh -NoProfile -File $ManifestValidator -Root $r5 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Pass-Case '5. Invalid release manifest rejected by validator'
    } else {
        Fail-Case '5. Invalid release manifest rejected' 'validator unexpectedly exited 0'
    }

    # 6. Historical/markdown release doc edit preserves compatibility
    $r6 = Join-Path $Work 'release-md'
    $b6 = New-SeededRepo $r6
    Add-Content -LiteralPath (Join-Path $r6 'docs/releases/2026-09-10-v1.1.0-evaluation.md') -Value "`nNote."
    & git -C $r6 add docs/releases/2026-09-10-v1.1.0-evaluation.md
    & git -C $r6 commit -q -m 'docs(releases): md edit'
    $h6 = (& git -C $r6 rev-parse HEAD).Trim()
    $c6 = Invoke-Classifier $r6 'pull_request' $b6 $h6
    Assert-Exit '6. Release md classifier exit 0' 0 $c6.Exit $c6.Out
    Assert-Eq '6. Release md keeps gov_release_manifest=false' 'false' (Get-KV $c6.Out 'gov_release_manifest')

    # 7. Invalid STATE projection -> gov_exec_control=true, gov_state=true, validator FAILS
    $r7 = Join-Path $Work 'invalid-state'
    $b7 = New-SeededRepo $r7
    $statePath = Join-Path $r7 'docs/STATE.md'
    $stateRaw = Get-Content -LiteralPath $statePath -Raw
    Set-Content -LiteralPath $statePath -Value ($stateRaw -replace '- \*\*Execution State\*\*: `completed`', '- **Execution State**: `in_progress`')
    & git -C $r7 add docs/STATE.md
    & git -C $r7 commit -q -m 'docs(state): corrupt pointer'
    $h7 = (& git -C $r7 rev-parse HEAD).Trim()
    $c7 = Invoke-Classifier $r7 'pull_request' $b7 $h7
    Assert-Exit '7. Invalid STATE classifier exit 0' 0 $c7.Exit $c7.Out
    Assert-Eq '7. Invalid STATE sets gov_exec_control=true' 'true' (Get-KV $c7.Out 'gov_exec_control')
    Assert-Eq '7. Invalid STATE sets gov_state=true' 'true' (Get-KV $c7.Out 'gov_state')
    $v7 = & pwsh -NoProfile -File $ExecValidator -Root $r7 -Strict 2>&1 | Out-String
    Assert-Exit '7. Invalid STATE rejected by validator (exit 1)' 1 $LASTEXITCODE $v7

    # 8. Task Record + README together -> lane=docs + gov_exec_control=true
    $r8 = Join-Path $Work 'task-plus-readme'
    $b8 = New-SeededRepo $r8
    Add-Content -LiteralPath (Join-Path $r8 'README.md') -Value "`nNote."
    Add-Content -LiteralPath (Join-Path $r8 'docs/tasks/TASK-2026-09-08-validator.md') -Value "`n<!-- edit -->"
    & git -C $r8 add -A
    & git -C $r8 commit -q -m 'docs: task + readme'
    $h8 = (& git -C $r8 rev-parse HEAD).Trim()
    $c8 = Invoke-Classifier $r8 'pull_request' $b8 $h8
    Assert-Eq '8. Task + README keeps lane=docs' 'docs' (Get-KV $c8.Out 'lane')
    Assert-Eq '8. Task + README sets gov_exec_control=true' 'true' (Get-KV $c8.Out 'gov_exec_control')

    # 9. Task Record + runtime script together -> lane=full + gov_exec_control=true
    $r9 = Join-Path $Work 'task-plus-code'
    $b9 = New-SeededRepo $r9
    Add-Content -LiteralPath (Join-Path $r9 'docs/tasks/TASK-2026-09-08-validator.md') -Value "`n<!-- edit -->"
    Set-Content -LiteralPath (Join-Path $r9 'scripts/placeholder.txt') -Value '# runtime'
    & git -C $r9 add -A
    & git -C $r9 commit -q -m 'feat: task + code'
    $h9 = (& git -C $r9 rev-parse HEAD).Trim()
    $c9 = Invoke-Classifier $r9 'pull_request' $b9 $h9
    Assert-Eq '9. Task + code triggers lane=full' 'full' (Get-KV $c9.Out 'lane')
    Assert-Eq '9. Task + code retains gov_exec_control=true' 'true' (Get-KV $c9.Out 'gov_exec_control')

    # 10. Renamed or deleted governance files trigger their gates cleanly
    $r10 = Join-Path $Work 'rename-delete'
    $b10 = New-SeededRepo $r10
    & git -C $r10 mv docs/tasks/TASK-2026-09-08-validator.md docs/tasks/TASK-2026-09-08-renamed.md
    & git -C $r10 commit -q -m 'docs(tasks): rename'
    $h10 = (& git -C $r10 rev-parse HEAD).Trim()
    $c10 = Invoke-Classifier $r10 'pull_request' $b10 $h10
    Assert-Eq '10. Renamed Task Record triggers gov_exec_control=true' 'true' (Get-KV $c10.Out 'gov_exec_control')
    Assert-Eq '10. Renamed Task Record keeps lane=docs' 'docs' (Get-KV $c10.Out 'lane')

    $r10d = Join-Path $Work 'delete-manifest'
    $null = New-SeededRepo $r10d
    Set-Content -LiteralPath (Join-Path $r10d 'docs/releases/old.json') -Value '{"schema_version": "2"}'
    & git -C $r10d add docs/releases/old.json
    & git -C $r10d commit -q -m 'add json'
    $b10d2 = (& git -C $r10d rev-parse HEAD).Trim()
    & git -C $r10d rm -q docs/releases/old.json
    & git -C $r10d commit -q -m 'remove json'
    $h10d = (& git -C $r10d rev-parse HEAD).Trim()
    $c10d = Invoke-Classifier $r10d 'pull_request' $b10d2 $h10d
    Assert-Eq '10b. Deleted release json sets gov_release_manifest=true' 'true' (Get-KV $c10d.Out 'gov_release_manifest')
    Assert-Eq '10b. Deleted release json reports release_manifest_present=false' 'false' (Get-KV $c10d.Out 'release_manifest_present')

    # 11. eval-scenarios md and PROMPTKIT.md trigger lane=full
    $r11 = Join-Path $Work 'fixture-md'
    $b11 = New-SeededRepo $r11
    New-Item -ItemType Directory -Path (Join-Path $r11 'scripts/tests/eval-scenarios') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $r11 'scripts/tests/eval-scenarios/sample.md') -Value '# Eval'
    & git -C $r11 add -A
    & git -C $r11 commit -q -m 'test: eval scenario md'
    $h11 = (& git -C $r11 rev-parse HEAD).Trim()
    $c11 = Invoke-Classifier $r11 'pull_request' $b11 $h11
    Assert-Eq '11. eval-scenarios md triggers lane=full' 'full' (Get-KV $c11.Out 'lane')

    $r11p = Join-Path $Work 'promptkit-md'
    $b11p = New-SeededRepo $r11p
    Set-Content -LiteralPath (Join-Path $r11p 'PROMPTKIT.md') -Value 'profile: lite'
    & git -C $r11p add PROMPTKIT.md
    & git -C $r11p commit -q -m 'docs: promptkit md'
    $h11p = (& git -C $r11p rev-parse HEAD).Trim()
    $c11p = Invoke-Classifier $r11p 'pull_request' $b11p $h11p
    Assert-Eq '11b. PROMPTKIT.md triggers lane=full' 'full' (Get-KV $c11p.Out 'lane')

    # 12. Events & unavailable baselines
    $cp = Invoke-Classifier $r2 'push' $b2 $h2
    Assert-Exit '12a. push with valid before SHA exits 0' 0 $cp.Exit $cp.Out
    Assert-Eq '12a. push uses before SHA as auth_baseline' $b2 (Get-KV $cp.Out 'auth_baseline')
    Assert-Eq '12a. push preserves gov_exec_control=true' 'true' (Get-KV $cp.Out 'gov_exec_control')

    $zero = '0000000000000000000000000000000000000000'
    $cz = Invoke-Classifier $r2 'push' $zero $h2
    Assert-Exit '12b. push with zero before SHA conservatively succeeds' 0 $cz.Exit $cz.Out
    Assert-Eq '12b. zero push defaults to lane=full' 'full' (Get-KV $cz.Out 'lane')
    Assert-Eq '12b. zero push uses parent HEAD~1 baseline' $b2 (Get-KV $cz.Out 'auth_baseline')

    $cs = Invoke-Classifier $r2 'schedule' '' $h2
    Assert-Exit '12c. schedule exits 0' 0 $cs.Exit $cs.Out
    $schedSig = "$(Get-KV $cs.Out 'lane')/$(Get-KV $cs.Out 'gov_exec_control')/$(Get-KV $cs.Out 'gov_state')/$(Get-KV $cs.Out 'gov_release_manifest')"
    Assert-Eq '12c. schedule sets lane=full + all gov=true' 'full/true/true/true' $schedSig

    $cd = Invoke-Classifier $r1 'workflow_dispatch' '' $b1
    Assert-Exit '12d. workflow_dispatch single-commit exits 0' 0 $cd.Exit $cd.Out
    Assert-Eq '12d. workflow_dispatch single-commit auth_baseline empty' '' (Get-KV $cd.Out 'auth_baseline')
    Assert-Eq '12d. workflow_dispatch baseline_mode=fallback' 'fallback' (Get-KV $cd.Out 'baseline_mode')

    $cbad = Invoke-Classifier $r2 'pull_request' 'deadbeefdeadbeefdeadbeefdeadbeefdeadbeef' $h2
    Assert-Exit '12e. unresolvable non-zero pull_request base fails closed (exit 2)' 2 $cbad.Exit $cbad.Out

    $cempty = Invoke-Classifier $r2 'pull_request' '' $h2
    Assert-Exit '12f. missing pull_request base fails closed (exit 2)' 2 $cempty.Exit $cempty.Out

    # 13. Structural CI workflow wiring + behavioral execution of fail-closed gate assertions
    $ciLines = Get-Content -LiteralPath (Join-Path $RepoRoot '.github/workflows/ci.yml')
    function Get-JobStepProperty {
        param([string]$JobName, [string]$StepId, [string]$StepName, [string]$Property)
        $inJob = $false; $inStep = $false; $found = $false; $curIf = ''; $runLines = @(); $inRun = $false; $runIndent = -1
        foreach ($line in $ciLines) {
            if ($line -match '^  ([a-zA-Z0-9_-]+):') {
                if ($inJob -and $Matches[1] -ne $JobName) { break }
                $inJob = ($Matches[1] -eq $JobName)
                continue
            }
            if (-not $inJob) { continue }
            if ($line -match '^      - ') {
                if ($found) { break }
                $inStep = $true; $curIf = ''; $runLines = @(); $inRun = $false; $runIndent = -1
                if ($StepName -and $line -match '^      - name:\s*(.+)$' -and $Matches[1].Trim() -eq $StepName) { $found = $true }
                continue
            }
            if ($inStep -and $StepName -and $line -match '^        name:\s*(.+)$') {
                if ($Matches[1].Trim() -eq $StepName) { $found = $true }
                continue
            }
            if ($inStep -and $StepId -and $line -match '^        id:\s*(.+)$') {
                if ($Matches[1].Trim() -eq $StepId) { $found = $true }
                continue
            }
            if ($inStep -and $line -match '^        if:\s*(.+)$') {
                $curIf = $Matches[1].Trim()
                continue
            }
            if ($found -and $Property -eq 'if' -and $curIf -ne '') { return $curIf }
            if ($inStep -and $line -match '^        run:\s*\|\s*$') {
                if ($found -and $Property -eq 'run') { $inRun = $true; $runIndent = -1 }
                continue
            }
            if ($inStep -and $line -match '^        run:\s*([^|].*)$') {
                if ($found -and $Property -eq 'run') { return $Matches[1].Trim() }
                continue
            }
            if ($found -and $inRun -and $Property -eq 'run') {
                if ($line -match '^\s*$') { $runLines += ''; continue }
                if ($line -match '^( +)') {
                    $ind = $Matches[1].Length
                    if ($ind -lt 10) { break }
                    if ($runIndent -lt 0) { $runIndent = $ind }
                    $runLines += $line.Substring([Math]::Min($runIndent, $line.Length))
                }
            }
        }
        if ($Property -eq 'if') { return $curIf }
        return ($runLines -join "`n")
    }

    $linuxLiveIf = Get-JobStepProperty 'linux-docs' 'live_manifest' '' 'if'
    $linuxLiveRun = Get-JobStepProperty 'linux-docs' 'live_manifest' '' 'run'
    $winLiveIf = Get-JobStepProperty 'windows-docs' 'live_manifest' '' 'if'
    $winLiveRun = Get-JobStepProperty 'windows-docs' 'live_manifest' '' 'run'
    $linuxGovIf = Get-JobStepProperty 'linux-docs' 'gov_manifest' '' 'if'
    $linuxGovRun = Get-JobStepProperty 'linux-docs' 'gov_manifest' '' 'run'
    $winGovIf = Get-JobStepProperty 'windows-docs' 'gov_manifest' '' 'if'
    $winGovRun = Get-JobStepProperty 'windows-docs' 'gov_manifest' '' 'run'

    Assert-Eq '13a. linux-docs live_manifest runs unconditionally when release_manifest_present=true' "needs.changes.outputs.release_manifest_present == 'true'" $linuxLiveIf
    Assert-Eq '13a. windows-docs live_manifest runs unconditionally when release_manifest_present=true' "needs.changes.outputs.release_manifest_present == 'true'" $winLiveIf
    if ($linuxLiveRun.Contains('validate-release-manifest.sh') -and $winLiveRun.Contains('validate-release-manifest.ps1')) {
        Pass-Case '13a. both live_manifest steps invoke production validate-release-manifest'
    } else {
        Fail-Case '13a. live_manifest command' 'missing validate-release-manifest invocation'
    }
    Assert-Eq '13a. linux-docs gov_manifest keeps docs/push fixture condition' "(needs.changes.outputs.lane == 'docs' || github.event_name == 'push') && needs.changes.outputs.gov_release_manifest == 'true'" $linuxGovIf
    Assert-Eq '13a. windows-docs gov_manifest keeps docs/push fixture condition' "(needs.changes.outputs.lane == 'docs' || github.event_name == 'push') && needs.changes.outputs.gov_release_manifest == 'true'" $winGovIf
    if ($linuxGovRun.Contains('run-release-manifest-tests.sh') -and (-not $linuxGovRun.Contains('validate-release-manifest')) `
        -and $winGovRun.Contains('run-release-manifest-tests.ps1') -and (-not $winGovRun.Contains('validate-release-manifest'))) {
        Pass-Case '13a. both gov_manifest steps run fixtures cleanly without duplicating live validation'
    } else {
        Fail-Case '13a. gov_manifest separation' 'fixture step missing run-release-manifest-tests or still runs live validator'
    }
    $ciText = $ciLines -join "`n"
    if ($ciText.Contains('Authorization fallback mode active') -and $ciText.Contains('Execution-control check running with parent fallback')) {
        Pass-Case '13a. ci.yml emits explicit fallback CI notices'
    } else {
        Fail-Case '13a. ci.yml fallback notices' 'missing expected ::notice:: log lines'
    }

    $psAssertBody = Get-JobStepProperty 'windows-docs' '' 'Assert Required Targeted Governance Gates Executed (PowerShell)' 'run'
    $psAssertFile = Join-Path $Work 'ci-ps-assert.ps1'
    Set-Content -LiteralPath $psAssertFile -Value $psAssertBody -Encoding UTF8
    function Invoke-CiAssertScript {
        param([string]$Lane, [string]$Ev, [string]$Exec, [string]$State, [string]$Man, [string]$Pres, [string]$Mode, [string]$Base, [string]$OExec, [string]$OState, [string]$OMan, [string]$OLive)
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = 'pwsh'
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.ArgumentList.Add('-NoProfile')
        $psi.ArgumentList.Add('-File')
        $psi.ArgumentList.Add($psAssertFile)
        $psi.Environment['LANE'] = $Lane
        $psi.Environment['EVENT_NAME'] = $Ev
        $psi.Environment['GOV_EXEC'] = $Exec
        $psi.Environment['GOV_STATE'] = $State
        $psi.Environment['GOV_MANIFEST'] = $Man
        $psi.Environment['MANIFEST_PRESENT'] = $Pres
        $psi.Environment['BASELINE_MODE'] = $Mode
        $psi.Environment['AUTH_BASELINE'] = $Base
        $psi.Environment['OUT_EXEC'] = $OExec
        $psi.Environment['OUT_STATE'] = $OState
        $psi.Environment['OUT_MANIFEST'] = $OMan
        $psi.Environment['OUT_LIVE_MANIFEST'] = $OLive
        $p = [System.Diagnostics.Process]::Start($psi)
        $null = $p.StandardOutput.ReadToEndAsync()
        $null = $p.StandardError.ReadToEndAsync()
        $p.WaitForExit()
        return $p.ExitCode
    }
    Assert-Exit '13b. ci.yml assert fails closed when MANIFEST_PRESENT is empty' 1 (Invoke-CiAssertScript 'full' 'pull_request' 'false' 'false' 'true' '' 'exact' 'abc123' 'skipped' 'skipped' 'skipped' 'skipped')
    Assert-Exit '13c. ci.yml assert fails closed when MANIFEST_PRESENT=true and live_manifest skipped on lane=full' 1 (Invoke-CiAssertScript 'full' 'pull_request' 'false' 'false' 'true' 'true' 'exact' 'abc123' 'skipped' 'skipped' 'skipped' 'skipped')
    Assert-Exit '13d. ci.yml assert fails closed when BASELINE_MODE=exact with empty AUTH_BASELINE' 1 (Invoke-CiAssertScript 'docs' 'pull_request' 'true' 'false' 'false' 'false' 'exact' '' 'success' 'skipped' 'skipped' 'skipped')
    Assert-Exit '13e. ci.yml assert fails closed when LANE is missing' 1 (Invoke-CiAssertScript '' 'pull_request' 'false' 'false' 'false' 'false' 'fallback' '' 'skipped' 'skipped' 'skipped' 'skipped')
    Assert-Exit '13f. ci.yml assert allows legitimate structural-only fallback when manifest absent' 0 (Invoke-CiAssertScript 'full' 'schedule' 'true' 'true' 'true' 'false' 'fallback' '' 'skipped' 'skipped' 'skipped' 'skipped')
    Assert-Exit '13g. ci.yml assert passes when lane=full live_manifest succeeded' 0 (Invoke-CiAssertScript 'full' 'pull_request' 'false' 'false' 'true' 'true' 'exact' 'abc123' 'skipped' 'skipped' 'skipped' 'success')

    function New-ManifestFixtureRepo {
        param([string]$Dir)
        New-Item -ItemType Directory -Path $Dir -Force | Out-Null
        Get-ChildItem -LiteralPath $ManifestValidFixture | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $Dir -Recurse -Force
        }
        & git -C $Dir init -q .
        & git -C $Dir config user.email 'test@example.com'
        & git -C $Dir config user.name 'TestUser'
        & git -C $Dir add -A
        & git -C $Dir commit -q -m 'chore: seed valid manifest fixture'
        return (& git -C $Dir rev-parse HEAD).Trim()
    }

    # 14. Mixed runtime code + invalid release manifest (lane=full) + schedule/workflow_dispatch
    $r14 = Join-Path $Work 'mixed-code-invalid-manifest'
    $b14 = New-SeededRepo $r14
    Set-Content -LiteralPath (Join-Path $r14 'scripts/example.sh') -Value "echo ok"
    Set-Content -LiteralPath (Join-Path $r14 'docs/releases/9.9.9.json') -Value '{"schema_version": "2", "version": "not-semver"}'
    & git -C $r14 add -A
    & git -C $r14 commit -q -m 'feat: code + invalid manifest'
    $h14 = (& git -C $r14 rev-parse HEAD).Trim()
    $c14 = Invoke-Classifier $r14 'pull_request' $b14 $h14
    Assert-Exit '14a. Mixed PR classifier exit 0' 0 $c14.Exit $c14.Out
    Assert-Eq '14a. Mixed PR routes to lane=full' 'full' (Get-KV $c14.Out 'lane')
    Assert-Eq '14a. Mixed PR sets gov_release_manifest=true' 'true' (Get-KV $c14.Out 'gov_release_manifest')
    Assert-Eq '14a. Mixed PR sets release_manifest_present=true' 'true' (Get-KV $c14.Out 'release_manifest_present')
    & pwsh -NoProfile -File $ManifestValidator -Root $r14 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Pass-Case '14a. Mixed PR invalid manifest rejected by live validator'
    } else {
        Fail-Case '14a. Mixed PR invalid manifest rejected' 'validator unexpectedly exited 0'
    }

    $c14s = Invoke-Classifier $r14 'schedule' '' $h14
    Assert-Exit '14b. schedule with manifest classifier exit 0' 0 $c14s.Exit $c14s.Out
    Assert-Eq '14b. schedule with manifest sets release_manifest_present=true' 'true' (Get-KV $c14s.Out 'release_manifest_present')
    Assert-Eq '14b. schedule sets baseline_mode=fallback' 'fallback' (Get-KV $c14s.Out 'baseline_mode')

    $c14d = Invoke-Classifier $r14 'workflow_dispatch' '' $h14
    Assert-Exit '14c. workflow_dispatch with manifest classifier exit 0' 0 $c14d.Exit $c14d.Out
    Assert-Eq '14c. workflow_dispatch with manifest sets release_manifest_present=true' 'true' (Get-KV $c14d.Out 'release_manifest_present')
    Assert-Eq '14c. workflow_dispatch sets baseline_mode=fallback' 'fallback' (Get-KV $c14d.Out 'baseline_mode')

    # 15. README.md-only status-owner drift with existing valid manifest triggers live_manifest and fails
    $r15 = Join-Path $Work 'readme-owner-drift'
    $b15 = New-ManifestFixtureRepo $r15
    $v15base = & pwsh -NoProfile -File $ManifestValidator -Root $r15 2>&1 | Out-String
    Assert-Exit '15. Baseline manifest fixture valid (exit 0)' 0 $LASTEXITCODE $v15base
    $readme15Path = Join-Path $r15 'README.md'
    $readme15Raw = Get-Content -LiteralPath $readme15Path -Raw
    Set-Content -LiteralPath $readme15Path -Value ($readme15Raw -replace '(?m)^status: published\r?$', 'status: candidate')
    & git -C $r15 add README.md
    & git -C $r15 commit -q -m 'docs: drift readme release status'
    $h15 = (& git -C $r15 rev-parse HEAD).Trim()
    $c15 = Invoke-Classifier $r15 'pull_request' $b15 $h15
    Assert-Exit '15. README status-owner drift classifier exit 0' 0 $c15.Exit $c15.Out
    Assert-Eq '15. README status-owner drift stays on lane=docs' 'docs' (Get-KV $c15.Out 'lane')
    Assert-Eq '15. README status-owner drift sets gov_release_manifest=false' 'false' (Get-KV $c15.Out 'gov_release_manifest')
    Assert-Eq '15. README status-owner drift sets release_manifest_present=true' 'true' (Get-KV $c15.Out 'release_manifest_present')
    $v15 = & pwsh -NoProfile -File $ManifestValidator -Root $r15 2>&1 | Out-String
    Assert-Exit '15. README status-owner drift caught by live validator (exit 1)' 1 $LASTEXITCODE $v15

    # 16. Multiple manifests -> release_manifest_present=true and live validator fails closed (exit 2)
    $r16 = Join-Path $Work 'multi-manifest'
    $null = New-ManifestFixtureRepo $r16
    Copy-Item -LiteralPath (Join-Path $r16 'docs/releases/1.2.3.json') -Destination (Join-Path $r16 'docs/releases/9.9.9.json') -Force
    & git -C $r16 add docs/releases/9.9.9.json
    & git -C $r16 commit -q -m 'docs(releases): second manifest'
    $h16 = (& git -C $r16 rev-parse HEAD).Trim()
    $b16 = (& git -C $r16 rev-parse "$h16~1").Trim()
    $c16 = Invoke-Classifier $r16 'pull_request' $b16 $h16
    Assert-Eq '16. Multiple manifests set release_manifest_present=true' 'true' (Get-KV $c16.Out 'release_manifest_present')
    $v16 = & pwsh -NoProfile -File $ManifestValidator -Root $r16 2>&1 | Out-String
    Assert-Exit '16. Multiple manifests fail closed (exit 2)' 2 $LASTEXITCODE $v16

    # 17. Deleted final manifest sets gov_release_manifest=true, release_manifest_present=false; historical Markdown intact
    $r17 = Join-Path $Work 'deleted-final-manifest'
    $b17 = New-ManifestFixtureRepo $r17
    & git -C $r17 rm -q docs/releases/1.2.3.json
    & git -C $r17 commit -q -m 'docs(releases): remove optional json manifest'
    $h17 = (& git -C $r17 rev-parse HEAD).Trim()
    $c17 = Invoke-Classifier $r17 'pull_request' $b17 $h17
    Assert-Eq '17. Deleted final manifest sets gov_release_manifest=true' 'true' (Get-KV $c17.Out 'gov_release_manifest')
    Assert-Eq '17. Deleted final manifest sets release_manifest_present=false' 'false' (Get-KV $c17.Out 'release_manifest_present')
    $v17 = & pwsh -NoProfile -File $ManifestValidator -Root $r17 2>&1 | Out-String
    Assert-Exit '17. Direct manifest validator on 0 manifests fails closed (exit 2)' 2 $LASTEXITCODE $v17
    $md17 = & pwsh -NoProfile -File $ReleaseRecordsValidator -Root (Join-Path $RepoRoot 'scripts/tests/fixtures/release-records/valid') -Strict 2>&1 | Out-String
    Assert-Exit '17. Historical Markdown release records remain valid (exit 0)' 0 $LASTEXITCODE $md17

    # 18. Renamed manifest filename mismatch caught by live validator (exit 1)
    $r18 = Join-Path $Work 'renamed-manifest'
    $b18 = New-ManifestFixtureRepo $r18
    & git -C $r18 mv docs/releases/1.2.3.json docs/releases/2.0.0.json
    & git -C $r18 commit -q -m 'docs(releases): rename without version bump'
    $h18 = (& git -C $r18 rev-parse HEAD).Trim()
    $c18 = Invoke-Classifier $r18 'pull_request' $b18 $h18
    Assert-Eq '18. Renamed manifest sets gov_release_manifest=true' 'true' (Get-KV $c18.Out 'gov_release_manifest')
    Assert-Eq '18. Renamed manifest sets release_manifest_present=true' 'true' (Get-KV $c18.Out 'release_manifest_present')
    $v18 = & pwsh -NoProfile -File $ManifestValidator -Root $r18 2>&1 | Out-String
    Assert-Exit '18. Renamed manifest filename mismatch caught (exit 1)' 1 $LASTEXITCODE $v18

    # 19. Malformed existing manifest cannot be mistaken for an absent manifest
    $r19 = Join-Path $Work 'malformed-not-absent'
    $b19 = New-ManifestFixtureRepo $r19
    Set-Content -LiteralPath (Join-Path $r19 'docs/releases/1.2.3.json') -Value '{"bad":'
    & git -C $r19 add docs/releases/1.2.3.json
    & git -C $r19 commit -q -m 'docs(releases): truncate json'
    $h19 = (& git -C $r19 rev-parse HEAD).Trim()
    $c19 = Invoke-Classifier $r19 'pull_request' $b19 $h19
    Assert-Eq '19. Malformed manifest still reports release_manifest_present=true' 'true' (Get-KV $c19.Out 'release_manifest_present')
    $v19 = & pwsh -NoProfile -File $ManifestValidator -Root $r19 2>&1 | Out-String
    Assert-Exit '19. Malformed manifest rejected by validator (exit 2)' 2 $LASTEXITCODE $v19

    # 20. Git-quoted Unicode, spaces, single-quote, and renamed paths across pull_request and push
    $r20 = Join-Path $Work 'unicode-quoted-paths'
    $b20 = New-SeededRepo $r20
    & git -C $r20 config core.quotePath true
    $uE = [char]0x00E9
    $uNameA = "docs/tasks/TASK-2026-12-19-caf$uE.md"
    $uNameB = "docs/tasks/TASK-2026-12-19-caf$uE with spaces.md"
    $uNameC = "docs/tasks/TASK-2026-12-19-'quoted' caf$uE.md"
    $uNameD = "docs/tasks/TASK-2026-12-19-caf$uE-v2.md"

    Set-Content -LiteralPath (Join-Path $r20 $uNameA) -Value '# broken unicode task' -Encoding UTF8
    & git -C $r20 add $uNameA
    & git -C $r20 commit -q -m 'docs(tasks): unicode pr'
    $h20a = (& git -C $r20 rev-parse HEAD).Trim()
    $c20a = Invoke-Classifier $r20 'pull_request' $b20 $h20a
    Assert-Exit '20a. Unicode Task Record pull_request exits 0' 0 $c20a.Exit $c20a.Out
    Assert-Eq '20a. Unicode Task Record pull_request lane=docs' 'docs' (Get-KV $c20a.Out 'lane')
    Assert-Eq '20a. Unicode Task Record pull_request gov_exec_control=true' 'true' (Get-KV $c20a.Out 'gov_exec_control')
    $v20a = & pwsh -NoProfile -File $ExecValidator -Root $r20 -Strict -AuthorizationBaseline (Get-KV $c20a.Out 'auth_baseline') 2>&1 | Out-String
    Assert-Exit '20a. Unicode malformed Task Record rejected by validator (exit 1)' 1 $LASTEXITCODE $v20a

    Set-Content -LiteralPath (Join-Path $r20 $uNameB) -Value '# broken unicode spaces task' -Encoding UTF8
    & git -C $r20 add $uNameB
    & git -C $r20 commit -q -m 'docs(tasks): unicode spaces push'
    $h20b = (& git -C $r20 rev-parse HEAD).Trim()
    $c20b = Invoke-Classifier $r20 'push' $h20a $h20b
    Assert-Exit '20b. Unicode+spaces Task Record push exits 0' 0 $c20b.Exit $c20b.Out
    Assert-Eq '20b. Unicode+spaces Task Record push lane=docs' 'docs' (Get-KV $c20b.Out 'lane')
    Assert-Eq '20b. Unicode+spaces Task Record push gov_exec_control=true' 'true' (Get-KV $c20b.Out 'gov_exec_control')
    Assert-Eq '20b. Unicode+spaces Task Record push baseline_mode=exact' 'exact' (Get-KV $c20b.Out 'baseline_mode')

    Set-Content -LiteralPath (Join-Path $r20 $uNameC) -Value '# mixed quoted unicode' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $r20 'scripts/helper.sh') -Value 'echo hi'
    & git -C $r20 add -A
    & git -C $r20 commit -q -m 'feat: mixed unicode+code push'
    $h20c = (& git -C $r20 rev-parse HEAD).Trim()
    $c20c = Invoke-Classifier $r20 'push' $h20b $h20c
    Assert-Exit '20c. Mixed quoted+Unicode+code push exits 0' 0 $c20c.Exit $c20c.Out
    Assert-Eq '20c. Mixed quoted+Unicode+code push lane=full' 'full' (Get-KV $c20c.Out 'lane')
    Assert-Eq '20c. Mixed quoted+Unicode+code push gov_exec_control=true' 'true' (Get-KV $c20c.Out 'gov_exec_control')

    & git -C $r20 mv $uNameA $uNameD
    & git -C $r20 commit -q -m 'docs(tasks): rename unicode push'
    $h20d = (& git -C $r20 rev-parse HEAD).Trim()
    $c20d = Invoke-Classifier $r20 'push' $h20c $h20d
    Assert-Exit '20d. Renamed Unicode Task Record push exits 0' 0 $c20d.Exit $c20d.Out
    Assert-Eq '20d. Renamed Unicode Task Record push lane=docs' 'docs' (Get-KV $c20d.Out 'lane')
    Assert-Eq '20d. Renamed Unicode Task Record push gov_exec_control=true' 'true' (Get-KV $c20d.Out 'gov_exec_control')

    # 21. P3 parity: nested benchmark JSON, top-level benchmark JSON, benchmarks/runs, uppercase extension
    $r21 = Join-Path $Work 'parity-paths'
    $b21 = New-SeededRepo $r21
    New-Item -ItemType Directory -Path (Join-Path $r21 'benchmarks/nest'), (Join-Path $r21 'benchmarks/runs/run1') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $r21 'benchmarks/nest/x.json') -Value '{"x": 1}'
    & git -C $r21 add -A
    & git -C $r21 commit -q -m 'bench: nested json'
    $h21a = (& git -C $r21 rev-parse HEAD).Trim()
    $c21a = Invoke-Classifier $r21 'pull_request' $b21 $h21a
    Assert-Eq '21a. Nested benchmarks/nest/x.json routes to lane=full' 'full' (Get-KV $c21a.Out 'lane')

    Set-Content -LiteralPath (Join-Path $r21 'benchmarks/metrics.json') -Value '{"m": 1}'
    & git -C $r21 add -A
    & git -C $r21 commit -q -m 'bench: top-level json'
    $h21b = (& git -C $r21 rev-parse HEAD).Trim()
    $c21b = Invoke-Classifier $r21 'pull_request' $h21a $h21b
    Assert-Eq '21b. Top-level benchmarks/metrics.json stays lane=docs' 'docs' (Get-KV $c21b.Out 'lane')

    Set-Content -LiteralPath (Join-Path $r21 'benchmarks/runs/run1/data.json') -Value '{"r": 1}'
    & git -C $r21 add -A
    & git -C $r21 commit -q -m 'bench: runs subdir json'
    $h21c = (& git -C $r21 rev-parse HEAD).Trim()
    $c21c = Invoke-Classifier $r21 'pull_request' $h21b $h21c
    Assert-Eq '21c. benchmarks/runs/run1/data.json stays lane=docs' 'docs' (Get-KV $c21c.Out 'lane')

    Set-Content -LiteralPath (Join-Path $r21 'NOTES.MD') -Value '# Case test'
    & git -C $r21 add -A
    & git -C $r21 commit -q -m 'docs: uppercase extension'
    $h21d = (& git -C $r21 rev-parse HEAD).Trim()
    $c21d = Invoke-Classifier $r21 'pull_request' $h21c $h21d
    Assert-Eq '21d. Uppercase NOTES.MD routes to lane=full (case-sensitive)' 'full' (Get-KV $c21d.Out 'lane')

    Write-Host ''
    Write-Host "CI_CLASSIFICATION_TESTS|$($script:Pass) passed|$($script:Fail) failed"
    if ($script:Fail -ne 0) { exit 1 }
} finally {
    Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
}
