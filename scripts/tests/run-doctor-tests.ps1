# Regression harness for the read-only pk:doctor detector (#547).
# Run from repository root: /usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1
#
# Every fixture is a real nested install: the project root ($root) holds
# PROMPTKIT.md, docs/, host files and the project git repo, while the engine
# lives at $root/.promptkit (a copy of the real checker plus the templates and
# workflows it references). Git-init the engine for version fixtures and the
# project for ignore fixtures. S10 asserts the default (no -Fix) run leaves the
# tree byte-identical.

[CmdletBinding()]
param(
    [int]$Shard = 0,
    [switch]$SingleProcess
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
$repoRoot = (Split-Path -Parent (Split-Path -Parent $scriptDir)).TrimEnd('\', '/')
$script:SrcChecker = Join-Path $repoRoot 'scripts/check-doctor.ps1'
$pwshExe = '/usr/bin/pwsh'
if (-not (Test-Path -LiteralPath $pwshExe)) { $pwshExe = 'pwsh' }

if ($Shard -eq 0 -and -not $SingleProcess -and $env:PROMPTKIT_DOCTOR_JOBS -ne '1') {
    $selfPath = $MyInvocation.MyCommand.Path
    $coordTmp = Join-Path ([IO.Path]::GetTempPath()) ('pk-doc-coord-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $coordTmp -Force | Out-Null
    try {
        $procs = @()
        foreach ($s in 1..4) {
            $outFile = Join-Path $coordTmp "shard-$s.out"
            $errFile = Join-Path $coordTmp "shard-$s.err"
            $argList = @('-NoProfile', '-File', $selfPath, '-Shard', "$s")
            $p = Start-Process -FilePath $pwshExe -ArgumentList $argList -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -PassThru
            $procs += [pscustomobject]@{ Shard = $s; Proc = $p; Out = $outFile; Err = $errFile }
        }
        $totalPass = 0
        $totalFail = 0
        $totalSkip = 0
        $anyBad = $false
        foreach ($item in $procs) {
            $item.Proc.WaitForExit()
            if (Test-Path -LiteralPath $item.Out) {
                foreach ($line in [IO.File]::ReadAllLines($item.Out)) {
                    if ($line -match '^Passed:\s*(\d+)\s*\|\s*Failed:\s*(\d+)\s*\|\s*Skipped:\s*(\d+)') {
                        $totalPass += [int]$Matches[1]
                        $totalFail += [int]$Matches[2]
                        $totalSkip += [int]$Matches[3]
                    } else {
                        Write-Output $line
                    }
                }
            }
            if (Test-Path -LiteralPath $item.Err) {
                $errTxt = [IO.File]::ReadAllText($item.Err)
                if (-not [string]::IsNullOrWhiteSpace($errTxt)) {
                    [Console]::Error.Write($errTxt)
                }
            }
            if ($item.Proc.ExitCode -ne 0) { $anyBad = $true }
        }
        Write-Output "Passed: $totalPass | Failed: $totalFail | Skipped: $totalSkip"
        if ($anyBad -or $totalFail -ne 0) { exit 1 }
        exit 0
    } finally {
        Remove-Item -LiteralPath $coordTmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('pk-doctor-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
$utf8 = [Text.UTF8Encoding]::new($false)

$script:PASS = 0
$script:FAIL = 0
$script:SKIPPED = 0
$script:SCENARIO_OK = $true
$script:STATUS = 0
$script:OUT = ''

function Skip-Scenario { param([string]$Label) Write-Output "SKIP: $Label"; $script:SKIPPED++ }

function Test-ReadableFile {
    param([string]$Path)
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $stream.Dispose()
        return $true
    } catch { return $false }
}

function Test-AccessDenied {
    param([string]$Path, [switch]$Directory)
    if ($Directory) {
        try {
            $null = Get-Item -LiteralPath (Join-Path $Path '2026-01-01-intake-fixture.md') -Force -ErrorAction Stop
            return $false
        } catch { return $true }
    }
    return (-not (Test-ReadableFile $Path))
}

# Runs one doctor invocation while the target genuinely cannot be read, then
# always restores access. Returns $false when this platform/user cannot deny
# read, so callers report an explicit capability skip instead of a false pass.
function Invoke-DoctorWithoutRead {
    param([string]$Root, [string]$Path, [switch]$Directory)
    if ($IsWindows) {
        $user = if ($env:USERDOMAIN) { "$env:USERDOMAIN\$env:USERNAME" } elseif ($env:USERNAME) { $env:USERNAME } else { [Environment]::UserName }
        $right = if ($Directory) { '(X)' } else { '(RD)' }
        & icacls $Path /deny "${user}:$right" *> $null
        if ($LASTEXITCODE -ne 0) { return $false }
        try {
            if (-not (Test-AccessDenied $Path -Directory:$Directory)) { return $false }
            Invoke-Doctor -Root $Root
        } finally {
            & icacls $Path /remove:d $user *> $null
        }
        return $true
    }
    $orig = [IO.File]::GetUnixFileMode($Path)
    try {
        [IO.File]::SetUnixFileMode($Path, [IO.UnixFileMode]::None)
        if (-not (Test-AccessDenied $Path -Directory:$Directory)) { return $false }
        Invoke-Doctor -Root $Root
    } finally {
        [IO.File]::SetUnixFileMode($Path, $orig)
    }
    return $true
}

function Write-Pass { param([string]$Label) Write-Output "PASS: $Label"; $script:PASS++ }
function Write-Fail { param([string]$Label) Write-Output "FAIL: $Label"; $script:FAIL++ }
function Begin-Scenario { $script:SCENARIO_OK = $true }
function Report-Scenario { param([string]$Label) if ($script:SCENARIO_OK) { Write-Pass $Label } else { Write-Fail $Label } }
function Assert-Scenario {
    param([bool]$Condition, [string]$Description)
    if (-not $Condition) { Write-Output "  - $Description"; $script:SCENARIO_OK = $false }
}
function Want-Status { param([int]$Expected) Assert-Scenario ($script:STATUS -eq $Expected) "expected exit $Expected, got $($script:STATUS)" }
function Want-Contains { param([string]$Needle) Assert-Scenario ($script:OUT.Contains($Needle)) "stdout missing: $Needle" }
function Want-NotContains { param([string]$Needle) Assert-Scenario (-not $script:OUT.Contains($Needle)) "stdout unexpectedly contains: $Needle" }
function Want-AllOk {
    # SKIP rows are non-failing by the doctor's own exit contract (exit 0 for
    # OK/IGNORED/SKIP), so only non-OK, non-SKIP rows offend.
    $bad = @($script:OUT -split "`n" | Where-Object { $f = @($_.Split("`t")); $f.Count -ge 2 -and $f[1] -notmatch '^OK(\([0-9]+/[0-9]+\))?$' -and -not $f[1].StartsWith('SKIP') })
    Assert-Scenario ($bad.Count -eq 0) "expected every row OK; offending rows: $($bad -join '; ')"
}

$script:DoctorCliSmokeDone = $false
function Invoke-Doctor {
    param([string]$Root, [string[]]$ExtraArgs = @(), [hashtable]$EnvOverrides = @{}, [string]$Checker = '')
    if ([string]::IsNullOrEmpty($Checker)) {
        $Checker = Join-Path $Root '.promptkit/scripts/check-doctor.ps1'
        if (-not (Test-Path -LiteralPath $Checker -PathType Leaf)) { $Checker = $script:SrcChecker }
    }
    $saved = @{}
    foreach ($key in $EnvOverrides.Keys) {
        $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
        [Environment]::SetEnvironmentVariable($key, [string]$EnvOverrides[$key], 'Process')
    }
    try {
        # Run one real CLI smoke call to verify external entry-point semantics, then
        # execute remaining calls in isolated in-process runspaces (avoids ~170 OS process starts).
        if (-not $script:DoctorCliSmokeDone) {
            $script:DoctorCliSmokeDone = $true
            $arguments = @('-NoProfile', '-File', $Checker, '-KitRoot', $Root) + $ExtraArgs
            $raw = @(& $pwshExe @arguments 2>$null)
            $script:STATUS = $LASTEXITCODE
        } else {
            $ps = [PowerShell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault())
            try {
                $argParts = [System.Collections.Generic.List[string]]::new()
                foreach ($a in $ExtraArgs) {
                    if ($a -match '^-[A-Za-z][A-Za-z0-9]*$') {
                        $argParts.Add($a)
                    } else {
                        $argParts.Add("'" + $a.Replace("'", "''") + "'")
                    }
                }
                $extraText = if ($argParts.Count -gt 0) { ' ' + ($argParts -join ' ') } else { '' }
                $escChecker = $Checker.Replace("'", "''")
                $escRoot = $Root.Replace("'", "''")
                $scriptBody = "`$global:LASTEXITCODE = 0`n& '$escChecker' -KitRoot '$escRoot'$extraText 2>`$null`n`$script:DoctorExitCode = `$LASTEXITCODE"
                $null = $ps.AddScript($scriptBody)
                $raw = @($ps.Invoke())
                $exitVar = $ps.Runspace.SessionStateProxy.GetVariable('LASTEXITCODE')
                if ($null -ne $exitVar) {
                    $script:STATUS = [int]$exitVar
                } elseif ($ps.HadErrors) {
                    $script:STATUS = 1
                } else {
                    $script:STATUS = 0
                }
            } finally {
                $ps.Dispose()
            }
        }
    } finally {
        foreach ($key in $EnvOverrides.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process') }
    }
    $script:OUT = ((@($raw | ForEach-Object { $_.ToString() }) -join "`n")).Replace("`r", '')
}

function Get-TreeSnapshot {
    param([string]$Root)
    $files = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' } | Sort-Object FullName)
    $sb = [System.Text.StringBuilder]::new()
    foreach ($f in $files) {
        $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
        [void]$sb.Append($f.FullName.Substring($Root.Length)).Append('|').Append($hash).Append("`n")
    }
    return $sb.ToString()
}

$hostRels = @(
    'AGENTS.md', 'CLAUDE.md', '.opencode/rules.md', '.cursorrules', 'GEMINI.md',
    '.windsurfrules', '.github/copilot-instructions.md', '.clinerules', '.traerules', 'CONVENTIONS.md'
)

function Invoke-SetupGit {
    param([string]$Dir, [string[]]$GitArgs)
    & git -C $Dir @GitArgs 2>$null | Out-Null
}

# Lay down the engine copy at $Dir/.promptkit: the real checker plus the
# templates and the route workflow its rendered block references.
function Install-Engine {
    param([string]$Dir)
    $engine = Join-Path $Dir '.promptkit'
    foreach ($sub in @('scripts', 'templates', 'workflows')) {
        New-Item -ItemType Directory -Path (Join-Path $engine $sub) -Force | Out-Null
    }
    Copy-Item -LiteralPath $script:SrcChecker -Destination (Join-Path $engine 'scripts/check-doctor.ps1')
    $valSrc = Join-Path $repoRoot 'scripts/validate-release-manifest.ps1'
    if (Test-Path -LiteralPath $valSrc -PathType Leaf) {
        Copy-Item -LiteralPath $valSrc -Destination (Join-Path $engine 'scripts/validate-release-manifest.ps1')
    }
    Copy-Item -LiteralPath (Join-Path $repoRoot 'templates/agent-directive-template.md') -Destination (Join-Path $engine 'templates/agent-directive-template.md')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'templates/agent-directive-lite-template.md') -Destination (Join-Path $engine 'templates/agent-directive-lite-template.md')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'workflows/route.md') -Destination (Join-Path $engine 'workflows/route.md')
}

function Initialize-EngineRepo {
    param([string]$Dir)
    $engine = Join-Path $Dir '.promptkit'
    Invoke-SetupGit $engine @('init', '-q')
    Invoke-SetupGit $engine @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $engine @('config', 'user.email', 'fixture@example.invalid')
    [IO.File]::WriteAllText((Join-Path $engine 'ENGINE.md'), "# engine`n", $utf8)
    Invoke-SetupGit $engine @('add', '-A')
    Invoke-SetupGit $engine @('commit', '-qm', 'engine base')
    Invoke-SetupGit $engine @('branch', '-M', 'main')
    Invoke-SetupGit $engine @('update-ref', 'refs/remotes/origin/main', 'HEAD')
}

$script:TemplateKit = $null
function New-Kit {
    param([string]$Name, [string]$Profile = 'balanced')
    if ($null -eq $script:TemplateKit -or -not (Test-Path -LiteralPath $script:TemplateKit)) {
        $base = Join-Path $tmp '_template_kit'
        New-Item -ItemType Directory -Path (Join-Path $base 'docs/tasks') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $base '.opencode') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $base '.github') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $base 'PROMPTKIT.md'), "profile: balanced`n", $utf8)
        Install-Engine $base
        Initialize-EngineRepo $base
        Invoke-SetupGit $base @('init', '-q')
        $script:TemplateKit = $base
    }
    $dir = Join-Path $tmp $Name
    Copy-Item -LiteralPath $script:TemplateKit -Destination $dir -Recurse -Force
    if ($Profile -ne 'balanced') {
        [IO.File]::WriteAllText((Join-Path $dir 'PROMPTKIT.md'), "profile: $Profile`n", $utf8)
    }
    return $dir
}

function Get-ShortSha {
    param([string]$Dir)
    return ((& git -C $Dir rev-parse --short HEAD | Out-String)).Trim()
}

function Write-HostFile {
    param([string]$Dir, [string]$Rel, [string]$Sha)
    $full = Join-Path $Dir $Rel
    New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force | Out-Null
    $content = "<!-- PROMPTKIT_START -->`n## PromptKit OS`nEngine: v1.2.3 ($Sha) - stamped at install time`nLite - 6 workflows`n<!-- PROMPTKIT_END -->`n"
    [IO.File]::WriteAllText($full, $content, $utf8)
}

function Write-Hosts {
    param([string]$Dir, [string]$Sha)
    foreach ($rel in $hostRels) {
        # #764: a normal install writes the managed block to AGENTS.md only.
        # GEMINI.md is written explicitly by the split fixtures below.
        if ($rel -eq 'GEMINI.md') { continue }
        Write-HostFile $Dir $rel $Sha
    }
}

function Write-State {
    param([string]$Dir, [string]$Sha, [string]$ExecState = 'completed', [string]$Id = 'TASK-2026-01-01-fixture')
    $template = @'
# Project State & Living Execution Tracker

## 1. Executive Summary & Current Position
- **Engine Version**: v1.2.3 @ __SHA__

---

## 3A. Execution-Control Projection (Optional)

- **Task ID**: `__ID__`
- **Task Record**: `docs/tasks/__ID__.md`
- **Execution State**: `__EXEC__`
- **Active Task Pointer**: `docs/tasks/__ID__.md`
- **Next Action**: `Complete fixture`
- **Owner / Current Actor**: `Implementor`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Fixture specification`
- **Execution Scope**: `fixture scope`
- **Start Time**: `2026-01-01T00:00:00Z`
- **Mapped `pk:tasks` Status**: `__EXEC__`

---

## 4. Locked Technical Invariants (Do Not Undo)
- none
'@
    $content = $template.Replace('__SHA__', $Sha).Replace('__ID__', $Id).Replace('__EXEC__', $ExecState)
    [IO.File]::WriteAllText((Join-Path $Dir 'docs/STATE.md'), $content, $utf8)
}

function Write-Task {
    param([string]$Dir, [string]$Id, [string]$ExecState = 'completed')
    $template = @'
# Task Record: fixture

- **Task ID**: `__ID__`
- **Owner / Actor**: `Implementor`
- **Current Actor**: `Implementor`
- **Active Task Pointer**: `docs/tasks/__ID__.md`
- **Next Action**: `Complete fixture`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Fixture specification`
- **Execution Scope**: `fixture scope`
- **Start Time**: `2026-01-01T00:00:00Z`
- **Mapped `pk:tasks` Status**: `__EXEC__`

## 5. State and Active Ownership
- **Execution State**: `__EXEC__`
'@
    $content = $template.Replace('__ID__', $Id).Replace('__EXEC__', $ExecState)
    [IO.File]::WriteAllText((Join-Path $Dir "docs/tasks/$Id.md"), $content, $utf8)
}

$script:IntakeRecordRel = 'docs/specs/2026-01-01-intake-fixture.md'

function Write-IntakeComplete {
    param([string]$Dir)
    New-Item -ItemType Directory -Path (Join-Path $Dir 'docs/specs') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $Dir $script:IntakeRecordRel), "# Intake Record`n`n- **close_reason**: complete`n", $utf8)
    [IO.File]::AppendAllText((Join-Path $Dir 'PROMPTKIT.md'), "intake-status: complete`nintake-record: $($script:IntakeRecordRel)`n", $utf8)
}

function Set-IntakeLines {
    param([string]$Dir, [string]$Status = '', [string]$Record = '')
    $content = "profile: balanced`n"
    if (-not [string]::IsNullOrEmpty($Status)) { $content += "intake-status: $Status`n" }
    if (-not [string]::IsNullOrEmpty($Record)) { $content += "intake-record: $Record`n" }
    [IO.File]::WriteAllText((Join-Path $Dir 'PROMPTKIT.md'), $content, $utf8)
}

function New-HealthyKit {
    param([string]$Name, [string]$Profile = 'balanced')
    $dir = New-Kit $Name $Profile
    $sha = Get-ShortSha (Join-Path $dir '.promptkit')
    Write-Hosts $dir $sha
    Write-State $dir $sha
    Write-Task $dir 'TASK-2026-01-01-fixture' 'completed'
    Write-IntakeComplete $dir
    return $dir
}

# --- Issue #902: shared near-guard fixture helpers -----------------------
function Add-StateGuard {
    param([string]$Dir, [string]$Line)
    [IO.File]::AppendAllText((Join-Path $Dir 'PROMPTKIT.md'), "$Line`n", $utf8)
}

function Pad-StateToLines {
    param([string]$Path, [int]$Target)
    # Every appended filler line ends with a newline, so match the doctor's
    # newline-based line count directly. ReadAllLines() and the base file's
    # unterminated last line each count one extra line and would overshoot.
    $text = [IO.File]::ReadAllText($Path)
    $current = ([regex]::Matches($text, "`n")).Count
    while ($current -lt $Target) {
        [IO.File]::AppendAllText($Path, "- filler row`n", $utf8)
        $current++
    }
}

# One long filler line makes (bytes + 2) / 4 equal the target token count
# exactly while the line count stays far below 90% of the 500-line guard.
function Pad-StateToTokens {
    param([string]$Path, [int]$TargetTokens)
    $targetBytes = [int64]$TargetTokens * 4 - 2
    $current = [int64](Get-Item -LiteralPath $Path -Force).Length
    if ($current -ge $targetBytes) {
        throw "cannot pad $Path from $current bytes to $targetBytes bytes"
    }
    $pad = $targetBytes - $current - 1
    $filler = if ($pad -gt 0) { [string]::new('x', [int]$pad) } else { '' }
    [IO.File]::AppendAllText($Path, $filler + "`n", $utf8)
}

function Invoke-CommitFixture {
    param([string]$Dir, [string]$Message)
    Invoke-SetupGit $Dir @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $Dir @('config', 'user.email', 'fixture@example.invalid')
    Invoke-SetupGit $Dir @('add', 'PROMPTKIT.md', 'docs')
    Invoke-SetupGit $Dir @('commit', '-qm', $Message)
}

$script:SymlinkCapable = $false
try {
    $probeRoot = Join-Path $tmp 'symlink-probe'
    New-Item -ItemType Directory -Path (Join-Path $probeRoot 'target') -Force | Out-Null
    $probeLink = Join-Path $probeRoot 'link'
    New-Item -ItemType SymbolicLink -Path $probeLink -Target (Join-Path $probeRoot 'target') -ErrorAction Stop | Out-Null
    $script:SymlinkCapable = $null -ne (Get-Item -LiteralPath $probeLink -Force -ErrorAction SilentlyContinue)
} catch {
    $script:SymlinkCapable = $false
}

try {
    if ($Shard -eq 0 -or $Shard -eq 1) {
    # S1 (Scenario 1): a healthy Balanced install reports every row OK, exit 0.
    Begin-Scenario
    $root1 = New-HealthyKit 's1' 'balanced'
    Invoke-Doctor -Root $root1
    Want-Status 0
    Want-AllOk
    Report-Scenario 'S1 healthy Balanced install -> all OK, exit 0'

    # S2 (Scenario 2): stale engine, ignored managed path, diverged projection.
    Begin-Scenario
    $root2 = New-HealthyKit 's2' 'balanced'
    $engine2 = Join-Path $root2 '.promptkit'
    Invoke-SetupGit $engine2 @('checkout', '-q', '-b', 'stale')
    for ($i = 1; $i -le 8; $i++) {
        [IO.File]::AppendAllText((Join-Path $engine2 'stale.txt'), "stale $i`n", $utf8)
        Invoke-SetupGit $engine2 @('add', 'stale.txt')
        Invoke-SetupGit $engine2 @('commit', '-qm', "stale $i")
    }
    $tip2 = ((& git -C $engine2 rev-parse HEAD | Out-String)).Trim()
    Invoke-SetupGit $engine2 @('checkout', '-q', 'main')
    Invoke-SetupGit $engine2 @('update-ref', 'refs/remotes/origin/main', $tip2)
    [IO.File]::WriteAllText((Join-Path $root2 '.gitignore'), "docs/`n", $utf8)
    Write-State $root2 (Get-ShortSha $engine2) 'in_progress'
    Invoke-Doctor -Root $root2
    Want-Status 1
    Want-Contains "version`tSTALE(+8)"
    Want-Contains 'engine v1.2.3 is 8 commit(s) behind'
    Want-Contains "ignore:docs`tIGNORED("
    Want-Contains '.gitignore:1:docs/'
    Want-Contains "docs-drift`tDIVERGED("
    Want-Contains 'Execution State'
    Report-Scenario 'S2 stale engine + ignored path + diverged projection -> exit 1'

    # S3 (Scenario 3): an intentional ignore alone does not fail health.
    Begin-Scenario
    $root3 = New-HealthyKit 's3' 'balanced'
    [IO.File]::WriteAllText((Join-Path $root3 '.gitignore'), "docs/`n", $utf8)
    Invoke-Doctor -Root $root3
    Want-Status 0
    Want-Contains "ignore:docs`tIGNORED(.gitignore:1:docs/)"
    Want-NotContains 'STALE'
    Want-NotContains "`tMISSING"
    Want-NotContains 'DIVERGED'
    Report-Scenario 'S3 intentional ignore alone -> IGNORED, exit 0'

    # S4 (Scenario 4): no handoff.md and no canonical Task Record -> SKIP.
    Begin-Scenario
    $root4 = New-Kit 's4' 'balanced'
    $sha4 = Get-ShortSha (Join-Path $root4 '.promptkit')
    Write-Hosts $root4 $sha4
    $state4 = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-<task-id>`
- **Task Record**: `docs/tasks/<task-id>.md`
- **Execution State**: `[planned]`
'@
    [IO.File]::WriteAllText((Join-Path $root4 'docs/STATE.md'), $state4.Replace('__SHA__', $sha4), $utf8)
    Invoke-Doctor -Root $root4
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no task record)"
    Want-Contains 'coverage=0/10'
    Want-NotContains 'DIVERGED'
    Report-Scenario 'S4 no handoff and no Task Record -> docs-drift SKIP'

    # S13: the shipped state-tracker template writes the 3A Task ID with trailing
    # prose after the backticked value; the doctor must treat the whole value as a
    # placeholder and emit the clean SKIP, never deriving a Task Record path from
    # template prose.
    Begin-Scenario
    $root13 = New-Kit 's13' 'balanced'
    $sha13 = Get-ShortSha (Join-Path $root13 '.promptkit')
    Write-Hosts $root13 $sha13
    $state13 = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-<task-slug>` (preserve `TASK-YYYY-MM-DD-<slug>` for legacy/`none`-profile records)
- **Task Record**: `docs/tasks/<task-id>.md`
- **Execution State**: `[planned]`
'@
    [IO.File]::WriteAllText((Join-Path $root13 'docs/STATE.md'), $state13.Replace('__SHA__', $sha13), $utf8)
    Invoke-Doctor -Root $root13
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no task record)"
    Want-Contains 'coverage=0/10'
    Want-NotContains 'preserve'
    Want-NotContains 'TASK-<task-slug>'
    Want-NotContains 'DIVERGED'
    Report-Scenario 'S13 template-prose Task ID -> clean docs-drift SKIP'

    # S14: a canonical Task ID with a placeholder Task Record path still derives
    # the canonical record path and reports it truthfully when the file is absent
    # — the grammar wall must not over-broaden into rejecting real Task IDs.
    Begin-Scenario
    $root14 = New-Kit 's14' 'balanced'
    $sha14 = Get-ShortSha (Join-Path $root14 '.promptkit')
    Write-Hosts $root14 $sha14
    $state14 = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-11-10-example`
- **Task Record**: `docs/tasks/<task-id>.md`
- **Execution State**: `[planned]`
'@
    [IO.File]::WriteAllText((Join-Path $root14 'docs/STATE.md'), $state14.Replace('__SHA__', $sha14), $utf8)
    Invoke-Doctor -Root $root14
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no task record)"
    Want-Contains 'canonical Task Record not found at docs/tasks/TASK-2026-11-10-example.md'
    Want-Contains 'coverage=0/10'
    Want-NotContains 'DIVERGED'
    Report-Scenario 'S14 canonical-but-missing Task ID -> truthful not-found path'

    # S15: concrete record prose may legitimately contain angle tokens (an HTML
    # element such as <button>); placeholder detection stays scoped to the literal
    # <task-id> token, so such values are still compared and a real divergence is
    # reported instead of being silently skipped as a placeholder.
    Begin-Scenario
    $root15 = New-Kit 's15' 'balanced'
    $sha15 = Get-ShortSha (Join-Path $root15 '.promptkit')
    Write-Hosts $root15 $sha15
    $state15 = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-01-01-s15`
- **Task Record**: `docs/tasks/TASK-2026-01-01-s15.md`
- **Execution State**: `in_progress`
- **Next Action**: `Deploy the application`
'@
    [IO.File]::WriteAllText((Join-Path $root15 'docs/STATE.md'), $state15.Replace('__SHA__', $sha15), $utf8)
    $record15 = @'
# Task Record: s15
- **Task ID**: `TASK-2026-01-01-s15`
- **Execution State**: `in_progress`
- **Next Action**: `Fix rendering of <button> before deployment`
'@
    [IO.File]::WriteAllText((Join-Path $root15 'docs/tasks/TASK-2026-01-01-s15.md'), $record15, $utf8)
    Invoke-Doctor -Root $root15
    Want-Status 1
    Want-Contains "docs-drift`tDIVERGED(3/10: Next Action)"
    Report-Scenario 'S15 angle-token record prose still compared -> DIVERGED(3/10: Next Action)'

    # S5 (Scenario 5): a Lite install is not flagged for Balanced-only workflows.
    Begin-Scenario
    $root5 = New-HealthyKit 's5' 'lite'
    Invoke-Doctor -Root $root5
    Want-Status 0
    Want-AllOk
    Want-NotContains "`tMISSING"
    Report-Scenario 'S5 Lite install -> no MISSING for Balanced-only'

    # S6 (Scenario 6): an unexpected git exit status is fail-closed INCOMPLETE.
    Begin-Scenario
    $root6 = New-HealthyKit 's6' 'balanced'
    $fakebin6 = Join-Path $tmp 's6-bin'
    New-Item -ItemType Directory -Path $fakebin6 -Force | Out-Null
    # Windows PATH resolution ignores extensionless scripts, so ship a .cmd/.bat
    # shim alongside the POSIX shell shim; each returns exit code 3.
    [IO.File]::WriteAllText((Join-Path $fakebin6 'git'), "#!/bin/sh`nexit 3`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fakebin6 'git.cmd'), "@echo off`nexit /b 3`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fakebin6 'git.bat'), "@echo off`nexit /b 3`n", $utf8)
    if (Get-Command chmod -ErrorAction SilentlyContinue) {
        & chmod +x (Join-Path $fakebin6 'git') 2>$null | Out-Null
    }
    $overridePath = $fakebin6 + [IO.Path]::PathSeparator + $env:PATH
    Invoke-Doctor -Root $root6 -EnvOverrides @{ PATH = $overridePath }
    Want-Status 1
    Want-Contains "ignore:.promptkit`tINCOMPLETE"
    Want-Contains 'unexpected status 3'
    Want-NotContains "ignore:.promptkit`tOK"
    Report-Scenario 'S6 unexpected git status -> INCOMPLETE, exit 1'

    # S7 (Scenario 7): a host file present but missing the block is MISSING.
    Begin-Scenario
    $root7 = New-Kit 's7' 'balanced'
    $sha7 = Get-ShortSha (Join-Path $root7 '.promptkit')
    Write-Hosts $root7 $sha7
    [IO.File]::WriteAllText((Join-Path $root7 'AGENTS.md'), "# Agent notes without the managed block`n", $utf8)
    Invoke-Doctor -Root $root7
    Want-Status 1
    Want-Contains "host:AGENTS.md`tMISSING"
    Report-Scenario 'S7 host file missing the block -> MISSING'

    # S8 (Scenario 8): absent PROMPTKIT.md is the exit-2 could-not-run prerequisite.
    Begin-Scenario
    $root8 = Join-Path $tmp 's8'
    New-Item -ItemType Directory -Path $root8 -Force | Out-Null
    Invoke-Doctor -Root $root8
    Want-Status 2
    Want-Contains "prereq`tINCOMPLETE"
    Want-Contains 'no PROMPTKIT.md at KIT_ROOT'
    Report-Scenario 'S8 absent PROMPTKIT.md -> exit 2'

    # S9 (-Fix): re-emits the missing block and leaves a healthy run.
    Begin-Scenario
    $root9 = New-Kit 's9' 'balanced'
    $sha9 = Get-ShortSha (Join-Path $root9 '.promptkit')
    Write-Hosts $root9 $sha9
    [IO.File]::WriteAllText((Join-Path $root9 'AGENTS.md'), "# Agent notes without the managed block`n", $utf8)
    Invoke-Doctor -Root $root9
    Want-Status 1
    Want-Contains "host:AGENTS.md`tMISSING"
    Invoke-Doctor -Root $root9 -ExtraArgs @('-Fix')
    Want-Status 0
    Want-Contains 're-emitted by --fix'
    Want-Contains "host:AGENTS.md`tOK"
    $fixed9 = Get-Content -LiteralPath (Join-Path $root9 'AGENTS.md') -Raw
    Assert-Scenario ([bool]([regex]::IsMatch($fixed9, '(?m)^[ \t]*<!-- PROMPTKIT_START -->[ \t\r]*$'))) 'AGENTS.md does not contain the managed block after -Fix'
    Report-Scenario 'S9 -Fix re-emits the missing block'

    # S10: without -Fix the doctor is read-only; the tree is byte-identical.
    Begin-Scenario
    $root10 = New-HealthyKit 's10' 'balanced'
    $before10 = Get-TreeSnapshot $root10
    Invoke-Doctor -Root $root10
    $after10 = Get-TreeSnapshot $root10
    Want-Status 0
    Assert-Scenario ($before10 -eq $after10) 'tree changed across a default (no -Fix) run'
    Report-Scenario 'S10 default run is read-only (tree unchanged)'

    # N1: a nested engine one commit behind its OWN origin/main is STALE(+1), and
    # a project ignore rule on the engine directory is reported against .promptkit.
    Begin-Scenario
    $rootN1 = New-HealthyKit 'n1' 'balanced'
    $engineN1 = Join-Path $rootN1 '.promptkit'
    [IO.File]::WriteAllText((Join-Path $engineN1 'extra.txt'), "engine +1`n", $utf8)
    Invoke-SetupGit $engineN1 @('add', 'extra.txt')
    Invoke-SetupGit $engineN1 @('commit', '-qm', 'engine +1')
    $tipN1 = ((& git -C $engineN1 rev-parse HEAD | Out-String)).Trim()
    Invoke-SetupGit $engineN1 @('reset', '-q', '--hard', 'HEAD~1')
    Invoke-SetupGit $engineN1 @('update-ref', 'refs/remotes/origin/main', $tipN1)
    Write-Hosts $rootN1 (Get-ShortSha $engineN1)
    [IO.File]::WriteAllText((Join-Path $rootN1 '.gitignore'), ".promptkit/`n", $utf8)
    Invoke-Doctor -Root $rootN1
    Want-Status 1
    Want-Contains "version`tSTALE(+1)"
    Want-Contains 'engine v1.2.3 is 1 commit(s) behind'
    Want-Contains "ignore:.promptkit`tIGNORED("
    Want-Contains '.gitignore:1:.promptkit/'
    Want-NotContains "ignore:.`t"
    Report-Scenario 'N1 nested engine STALE(+1) against its own origin/main + engine ignore'

    # N2: -Fix renders <engine_relpath>/workflows/... and that path exists.
    Begin-Scenario
    $rootN2 = New-Kit 'n2' 'balanced'
    [IO.File]::WriteAllText((Join-Path $rootN2 'AGENTS.md'), "# Agent notes without the managed block`n", $utf8)
    Invoke-Doctor -Root $rootN2 -ExtraArgs @('-Fix')
    Want-Status 0
    Want-Contains 're-emitted by --fix'
    Assert-Scenario (Test-Path -LiteralPath (Join-Path $rootN2 '.promptkit/workflows/route.md') -PathType Leaf) 'engine route.md missing before -Fix check'
    $fixedN2 = Get-Content -LiteralPath (Join-Path $rootN2 'AGENTS.md') -Raw
    Assert-Scenario ($fixedN2.Contains('.promptkit/workflows/route.md')) 'rendered block does not reference .promptkit/workflows/route.md'
    Assert-Scenario (-not $fixedN2.Contains('KIT_DIR_REL')) 'rendered block left an unsubstituted $KIT_DIR_REL token'
    Report-Scenario 'N2 -Fix renders <engine_relpath>/workflows/... and path exists'

    # N3: docs-drift reports coverage (OK(N/N), PARTIAL(n/N), DIVERGED(n/N: fields))
    # and never bare-OKs a partial comparison (#885).
    Begin-Scenario
    $rootN3 = New-Kit 'n3' 'balanced'
    $shaN3 = Get-ShortSha (Join-Path $rootN3 '.promptkit')
    Write-Hosts $rootN3 $shaN3

    # (a) one concrete pair disagrees -> DIVERGED(1/10): coverage counts the pair
    $stateN3a = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-01-01-n3`
- **Task Record**: `docs/tasks/TASK-2026-01-01-n3.md`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/STATE.md'), $stateN3a.Replace('__SHA__', $shaN3), $utf8)
    $recN3a = @'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3-other`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3.md'), $recN3a, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 1
    Want-Contains "docs-drift`tDIVERGED(1/10: Task ID)"
    Want-Contains 'coverage=1/10 matched=0/10 diverged=1'

    # (b) two concrete pairs, one disagrees -> DIVERGED(2/10)
    $stateN3b = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-01-01-n3`
- **Task Record**: `docs/tasks/TASK-2026-01-01-n3.md`
- **Execution State**: `in_progress`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/STATE.md'), $stateN3b.Replace('__SHA__', $shaN3), $utf8)
    $recN3b = @'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `blocked`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3.md'), $recN3b, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 1
    Want-Contains "docs-drift`tDIVERGED(2/10: Execution State)"
    Want-Contains 'coverage=2/10 matched=1/10 diverged=1'

    # (c) no shared field concrete on either side -> SKIP, never OK
    $stateN3c = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-<task-id>`
- **Task Record**: `docs/tasks/TASK-2026-01-01-n3-ph.md`
- **Execution State**: `[planned]`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/STATE.md'), $stateN3c.Replace('__SHA__', $shaN3), $utf8)
    $recN3c = @'
# Task Record: n3-ph
- **Task ID**: `TASK-<task-id>`
- **Execution State**: `[planned]`
- **Next Action**: `[action]`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3-ph.md'), $recN3c, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no comparable field)"
    Want-Contains 'coverage=0/10'
    Want-NotContains "docs-drift`tOK"
    Want-NotContains 'DIVERGED'

    # (d) two concrete fields diverge -> one verdict naming every field (#670)
    $stateN3d = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-01-01-n3`
- **Task Record**: `docs/tasks/TASK-2026-01-01-n3.md`
- **Execution State**: `in_progress`
- **Next Action**: `Finalize the fixture`
- **Owner / Current Actor**: `Implementor`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/STATE.md'), $stateN3d.Replace('__SHA__', $shaN3), $utf8)
    $recN3d = @'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Next Action**: `Ship the different action`
- **Current Actor**: `Reviewer`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3.md'), $recN3d, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 1
    Want-Contains "docs-drift`tDIVERGED(4/10: Next Action; Owner / Current Actor)"
    Want-Contains 'coverage=4/10 matched=2/10 diverged=2'
    Want-NotContains "docs-drift`tDIVERGED(4/10: Task ID)"
    # (#824) asymmetric labels name both sides in the detail and remediation
    Want-Contains 'STATE 3A "Owner / Current Actor" maps to Task Record "Current Actor"'
    Want-Contains 'Copy the record''s "Current Actor" value into 3A''s "Owner / Current Actor"'

    # (e) prose normalization: reflowed whitespace and extra backticks agree (#671)
    $stateN3e = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-01-01-n3`
- **Task Record**: `docs/tasks/TASK-2026-01-01-n3.md`
- **Execution State**: `in_progress`
- **Next Action**: ``  Finalize   the   fixture  ``
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/STATE.md'), $stateN3e.Replace('__SHA__', $shaN3), $utf8)
    $recN3e = @'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Next Action**: `Finalize the fixture`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3.md'), $recN3e, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 0
    Want-Contains "docs-drift`tPARTIAL(3/10)"
    Want-Contains 'coverage=3/10'
    Want-NotContains 'DIVERGED'
    Want-NotContains 'Next Action ('

    # (f) ceremony vocabulary: record uses the legacy "Controlled Work" prose, 3A the
    # canonical enum — same level, so the projection agrees (#668)
    $stateN3f = @'
# Project State
- **Engine Version**: v1.2.3 @ __SHA__

## 3A. Execution-Control Projection (Optional)
- **Task ID**: `TASK-2026-01-01-n3`
- **Task Record**: `docs/tasks/TASK-2026-01-01-n3.md`
- **Execution State**: `in_progress`
- **Ceremony Level**: `Level 2 (Controlled)`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/STATE.md'), $stateN3f.Replace('__SHA__', $shaN3), $utf8)
    $recN3f = @'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Ceremony Level**: `Level 2 (Controlled Work)`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3.md'), $recN3f, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 0
    Want-Contains "docs-drift`tPARTIAL(3/10)"
    Want-NotContains 'DIVERGED'

    # (g) ceremony level 1 vs 2 still diverges after normalization
    $recN3g = @'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Ceremony Level**: `Level 1 (Standard)`
'@
    [IO.File]::WriteAllText((Join-Path $rootN3 'docs/tasks/TASK-2026-01-01-n3.md'), $recN3g, $utf8)
    Invoke-Doctor -Root $rootN3
    Want-Status 1
    Want-Contains "docs-drift`tDIVERGED(3/10: Ceremony Level)"
    Want-Contains 'coverage=3/10 matched=2/10 diverged=1'
    Report-Scenario 'N3 docs-drift reports coverage: OK(n/N), PARTIAL(n/N), DIVERGED(n/N: fields)'

    # N20: coverage verdicts — OK only when every required field is concrete and
    # agrees (10/10); a missing or placeholder record field is PARTIAL(9/10), which
    # stays advisory by default and fails under -Strict/-Release (#885).
    Begin-Scenario
    $rootN20 = New-Kit 'n20' 'balanced'
    $shaN20 = Get-ShortSha (Join-Path $rootN20 '.promptkit')
    Write-Hosts $rootN20 $shaN20
    $idN20 = 'TASK-2026-01-01-n20'
    Write-State $rootN20 $shaN20 'in_progress' $idN20
    Write-Task $rootN20 $idN20 'in_progress'

    # 10/10: every required shared field is concrete and agrees.
    Invoke-Doctor -Root $rootN20
    Want-Status 0
    Want-Contains "docs-drift`tOK(10/10)"
    Want-Contains 'coverage=10/10'

    # 9/10: a missing record header is reported, not silently skipped.
    $recN20 = Join-Path $rootN20 "docs/tasks/$idN20.md"
    $keptN20 = @(Get-Content -LiteralPath $recN20 | Where-Object { $_ -notmatch 'Start Time' })
    [IO.File]::WriteAllLines($recN20, [string[]]$keptN20, $utf8)
    Invoke-Doctor -Root $rootN20
    Want-Status 0
    Want-Contains "docs-drift`tPARTIAL(9/10)"
    Want-Contains 'Start Time (missing in Task Record)'
    Want-Contains 'coverage=9/10'
    Invoke-Doctor -Root $rootN20 -ExtraArgs @('-Strict')
    Want-Status 1
    Want-Contains "docs-drift`tPARTIAL(9/10)"
    Invoke-Doctor -Root $rootN20 -ExtraArgs @('-Release')
    Want-Status 1
    Want-Contains "docs-drift`tPARTIAL(9/10)"

    # 9/10: a placeholder record value is reported the same way.
    Write-Task $rootN20 $idN20 'in_progress'
    $recTextN20 = [IO.File]::ReadAllText($recN20, $utf8)
    $recTextN20 = $recTextN20.Replace('`2026-01-01T00:00:00Z`', '`[pending]`')
    [IO.File]::WriteAllText($recN20, $recTextN20, $utf8)
    Invoke-Doctor -Root $rootN20
    Want-Status 0
    Want-Contains "docs-drift`tPARTIAL(9/10)"
    Want-Contains 'Start Time (placeholder in Task Record)'

    # 10/10 with exactly one concrete divergence: coverage stays 10/10 (#885).
    Write-State $rootN20 $shaN20 'completed' $idN20
    Write-Task $rootN20 $idN20 'completed'
    $stateN20 = Join-Path $rootN20 'docs/STATE.md'
    $stateTextN20 = [IO.File]::ReadAllText($stateN20, $utf8)
    $stateTextN20 = $stateTextN20.Replace('- **Next Action**: `Complete fixture`', '- **Next Action**: `Ship something else`')
    [IO.File]::WriteAllText($stateN20, $stateTextN20, $utf8)
    Invoke-Doctor -Root $rootN20
    Want-Status 1
    Want-Contains "docs-drift`tDIVERGED(10/10: Next Action)"
    Want-Contains 'coverage=10/10 matched=9/10 diverged=1'
    Report-Scenario 'N20 docs-drift coverage N/N -> OK, missing/placeholder -> PARTIAL + strict fail, 10/10 divergence -> DIVERGED'

    # N21: every early-return docs-drift SKIP names coverage=0/10 (#885).
    Begin-Scenario
    $rootN21 = New-Kit 'n21' 'balanced'
    $shaN21 = Get-ShortSha (Join-Path $rootN21 '.promptkit')
    Write-Hosts $rootN21 $shaN21
    Invoke-Doctor -Root $rootN21
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no STATE.md)"
    Want-Contains 'coverage=0/10'

    $idN21 = 'TASK-2026-01-01-n21'
    Write-State $rootN21 $shaN21 'in_progress' $idN21
    $stateN21 = Join-Path $rootN21 'docs/STATE.md'
    $stateTextN21 = [IO.File]::ReadAllText($stateN21, $utf8)
    $stateTextN21 = $stateTextN21.Replace('- **Task ID**: `TASK-2026-01-01-n21`', '- **Task ID**: `not-a-task-id`')
    $stateTextN21 = $stateTextN21.Replace('- **Task Record**: `docs/tasks/TASK-2026-01-01-n21.md`', '- **Task Record**: `docs/tasks/<task-id>.md`')
    [IO.File]::WriteAllText($stateN21, $stateTextN21, $utf8)
    Invoke-Doctor -Root $rootN21
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no task record)"
    Want-Contains 'Task ID is not a canonical task identifier'
    Want-Contains 'coverage=0/10'

    Write-State $rootN21 $shaN21 'in_progress' $idN21
    $stateTextN21 = [IO.File]::ReadAllText($stateN21, $utf8)
    $stateTextN21 = $stateTextN21.Replace('- **Task Record**: `docs/tasks/TASK-2026-01-01-n21.md`', '- **Task Record**: `../outside.md`')
    [IO.File]::WriteAllText($stateN21, $stateTextN21, $utf8)
    Invoke-Doctor -Root $rootN21
    Want-Status 0
    Want-Contains 'canonical Task Record path is absent or unusable'
    Want-Contains 'coverage=0/10'
    Report-Scenario 'N21 early docs-drift SKIP paths name coverage=0/10'

    Begin-Scenario
    $rootN4 = New-HealthyKit 'n4' 'balanced'
    Remove-Item -LiteralPath (Join-Path $rootN4 'AGENTS.md') -Force
    Invoke-Doctor -Root $rootN4
    Want-Status 1
    Want-Contains "host:AGENTS.md`tMISSING"
    Want-Contains 'universal host file absent'
    Report-Scenario 'N4 deleted AGENTS.md -> MISSING, exit 1'

    # N5: the engine lives OUTSIDE the project root (a project that does not
    # contain the running kit). The kit-directory ignore row must degrade to
    # SKIP(engine outside project root); the phantom basename must never be OK.
    Begin-Scenario
    $rootN5 = Join-Path $tmp 'n5-project'
    $engineN5 = Join-Path $tmp 'n5-engine'
    New-Item -ItemType Directory -Path (Join-Path $rootN5 'docs/tasks') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $rootN5 '.opencode') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $rootN5 '.github') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $rootN5 'PROMPTKIT.md'), "profile: balanced`n", $utf8)
    foreach ($sub in @('scripts', 'templates', 'workflows')) {
        New-Item -ItemType Directory -Path (Join-Path $engineN5 $sub) -Force | Out-Null
    }
    Copy-Item -LiteralPath $script:SrcChecker -Destination (Join-Path $engineN5 'scripts/check-doctor.ps1')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'templates/agent-directive-template.md') -Destination (Join-Path $engineN5 'templates/agent-directive-template.md')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'templates/agent-directive-lite-template.md') -Destination (Join-Path $engineN5 'templates/agent-directive-lite-template.md')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'workflows/route.md') -Destination (Join-Path $engineN5 'workflows/route.md')
    Invoke-SetupGit $engineN5 @('init', '-q')
    Invoke-SetupGit $engineN5 @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $engineN5 @('config', 'user.email', 'fixture@example.invalid')
    [IO.File]::WriteAllText((Join-Path $engineN5 'ENGINE.md'), "# engine`n", $utf8)
    Invoke-SetupGit $engineN5 @('add', '-A')
    Invoke-SetupGit $engineN5 @('commit', '-qm', 'engine base')
    Invoke-SetupGit $engineN5 @('branch', '-M', 'main')
    Invoke-SetupGit $engineN5 @('update-ref', 'refs/remotes/origin/main', 'HEAD')
    Invoke-SetupGit $rootN5 @('init', '-q')
    $shaN5 = Get-ShortSha $engineN5
    Write-Hosts $rootN5 $shaN5
    Write-State $rootN5 $shaN5
    Write-Task $rootN5 'TASK-2026-01-01-fixture' 'completed'
    Invoke-Doctor -Root $rootN5 -Checker (Join-Path $engineN5 'scripts/check-doctor.ps1')
    Want-Status 0
    Want-Contains "ignore:n5-engine`tSKIP(engine outside project root)`t-`t-"
    Want-NotContains "ignore:n5-engine`tOK"
    Want-NotContains "ignore:n5-engine`tINCOMPLETE"
    Report-Scenario 'N5 engine outside project root -> kit-dir ignore SKIP, no phantom OK'

    # N6: an engine strictly AHEAD of its own origin/main is not drift. A single
    # is-ancestor probe cannot tell "ahead" from "diverged", so the doctor probes
    # the reverse direction and reports the existing OK status instead of DIVERGED.
    Begin-Scenario
    $rootN6 = New-HealthyKit 'n6' 'balanced'
    $engineN6 = Join-Path $rootN6 '.promptkit'
    [IO.File]::WriteAllText((Join-Path $engineN6 'extra.txt'), "engine +1`n", $utf8)
    Invoke-SetupGit $engineN6 @('add', 'extra.txt')
    Invoke-SetupGit $engineN6 @('commit', '-qm', 'engine +1')
    Write-Hosts $rootN6 (Get-ShortSha $engineN6)
    Write-State $rootN6 (Get-ShortSha $engineN6)
    Invoke-Doctor -Root $rootN6
    Want-Status 0
    Want-Contains "version`tOK"
    Want-NotContains "version`tDIVERGED"
    Want-NotContains "version`tSTALE"
    Report-Scenario 'N6 engine strictly ahead of origin/main -> version OK, exit 0'

    # N7: an engine that has genuinely DIVERGED from its own origin/main still
    # reports DIVERGED and exits 1 - the ahead probe must not mask real drift.
    Begin-Scenario
    $rootN7 = New-HealthyKit 'n7' 'balanced'
    $engineN7 = Join-Path $rootN7 '.promptkit'
    $baseN7 = ((& git -C $engineN7 rev-parse HEAD | Out-String)).Trim()
    [IO.File]::WriteAllText((Join-Path $engineN7 'extra.txt'), "engine +1`n", $utf8)
    Invoke-SetupGit $engineN7 @('add', 'extra.txt')
    Invoke-SetupGit $engineN7 @('commit', '-qm', 'engine +1')
    $treeN7 = ((& git -C $engineN7 rev-parse 'HEAD^{tree}' | Out-String)).Trim()
    $otherN7 = ((& git -C $engineN7 commit-tree $treeN7 -p $baseN7 -m 'diverged' | Out-String)).Trim()
    Invoke-SetupGit $engineN7 @('update-ref', 'refs/remotes/origin/main', $otherN7)
    Write-Hosts $rootN7 (Get-ShortSha $engineN7)
    Write-State $rootN7 (Get-ShortSha $engineN7)
    Invoke-Doctor -Root $rootN7
    Want-Status 1
    Want-Contains "version`tDIVERGED"
    Want-NotContains "version`tOK"
    Report-Scenario 'N7 engine genuinely diverged from origin/main -> version DIVERGED, exit 1'

    # S11: a directory-form cline install (.clinerules/promptkit.md) is OK.
    Begin-Scenario
    $root11 = New-HealthyKit 's11' 'balanced'
    $sha11 = Get-ShortSha (Join-Path $root11 '.promptkit')
    Remove-Item -LiteralPath (Join-Path $root11 '.clinerules') -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path (Join-Path $root11 '.clinerules') -Force | Out-Null
    $block11 = "<!-- PROMPTKIT_START -->`n## PromptKit OS`nEngine: v1.2.3 ($sha11) - stamped at install time`n<!-- PROMPTKIT_END -->`n"
    [IO.File]::WriteAllText((Join-Path $root11 '.clinerules/promptkit.md'), $block11, $utf8)
    Invoke-Doctor -Root $root11
    Want-Status 0
    Want-Contains "host:.clinerules/promptkit.md`tOK"
    Want-NotContains 'host file unreadable'
    Report-Scenario 'S11 cline directory-form install -> host OK'

    # S12: a cursor mdc-only install (.cursor/rules/promptkit.mdc) is OK.
    Begin-Scenario
    $root12 = New-HealthyKit 's12' 'balanced'
    $sha12 = Get-ShortSha (Join-Path $root12 '.promptkit')
    Remove-Item -LiteralPath (Join-Path $root12 '.cursorrules') -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path (Join-Path $root12 '.cursor/rules') -Force | Out-Null
    $block12 = "<!-- PROMPTKIT_START -->`n## PromptKit OS`nEngine: v1.2.3 ($sha12) - stamped at install time`n<!-- PROMPTKIT_END -->`n"
    [IO.File]::WriteAllText((Join-Path $root12 '.cursor/rules/promptkit.mdc'), $block12, $utf8)
    Invoke-Doctor -Root $root12
    Want-Status 0
    Want-Contains "host:.cursor/rules/promptkit.mdc`tOK"
    Report-Scenario 'S12 cursor mdc-only install -> host OK'
    }

    if ($Shard -eq 0 -or $Shard -eq 2) {
    # P1: a completed intake with a resolvable record path is OK.
    Begin-Scenario
    $rootP1 = New-HealthyKit 'p1' 'balanced'
    Invoke-Doctor -Root $rootP1
    Want-Status 0
    Want-Contains "provenance`tOK"
    Want-Contains 'intake-record resolves to'
    Report-Scenario 'P1 completed intake with resolvable record -> provenance OK'

    # P2: complete without intake-record is a non-fatal compatibility advisory (#641).
    Begin-Scenario
    $rootP2 = New-HealthyKit 'p2' 'balanced'
    Set-IntakeLines $rootP2 'complete'
    Invoke-Doctor -Root $rootP2
    Want-Status 0
    Want-Contains "provenance`tSKIP(no intake-record line)"
    Report-Scenario 'P2 complete without intake-record -> non-fatal advisory'

    # P3: a placeholder record path is an advisory, never a completed-intake OK.
    Begin-Scenario
    $rootP3 = New-HealthyKit 'p3' 'balanced'
    Set-IntakeLines $rootP3 'complete' '[docs/specs/YYYY-MM-DD-intake-<project>.md]'
    Invoke-Doctor -Root $rootP3
    Want-Status 0
    Want-Contains "provenance`tSKIP(placeholder intake-record)"
    Report-Scenario 'P3 placeholder intake-record -> non-fatal advisory'

    # P4: a record path that does not exist is MISSING, exit 1.
    Begin-Scenario
    $rootP4 = New-HealthyKit 'p4' 'balanced'
    Set-IntakeLines $rootP4 'complete' 'docs/specs/missing.md'
    Invoke-Doctor -Root $rootP4
    Want-Status 1
    Want-Contains "provenance`tMISSING"
    Want-Contains 'intake-record not found at docs/specs/missing.md'
    Report-Scenario 'P4 nonexistent intake-record -> MISSING, exit 1'

    # P5: parent-directory traversal is rejected as INCOMPLETE, exit 1.
    Begin-Scenario
    $rootP5 = New-HealthyKit 'p5' 'balanced'
    Set-IntakeLines $rootP5 'complete' '../../outside.md'
    Invoke-Doctor -Root $rootP5
    Want-Status 1
    Want-Contains "provenance`tINCOMPLETE"
    Want-Contains 'not a project-relative path'
    Report-Scenario 'P5 parent-traversal intake-record -> INCOMPLETE, exit 1'

    # P6: an absolute path is rejected as INCOMPLETE, exit 1.
    Begin-Scenario
    $rootP6 = New-HealthyKit 'p6' 'balanced'
    Set-IntakeLines $rootP6 'complete' '/etc/passwd'
    Invoke-Doctor -Root $rootP6
    Want-Status 1
    Want-Contains "provenance`tINCOMPLETE"
    Report-Scenario 'P6 absolute intake-record -> INCOMPLETE, exit 1'

    # P7: every non-complete status stays compatible and is never treated as complete.
    Begin-Scenario
    $rootP7 = New-HealthyKit 'p7' 'balanced'
    foreach ($st in @('unanswered', 'partial', 'legacy-partial', 'invented-value')) {
        Set-IntakeLines $rootP7 $st
        Invoke-Doctor -Root $rootP7
        Want-Status 0
        Want-Contains "provenance`tSKIP("
        Want-NotContains "provenance`tOK"
    }
    Set-IntakeLines $rootP7 ''
    Invoke-Doctor -Root $rootP7
    Want-Status 0
    Want-Contains "provenance`tSKIP(no intake-status line)"
    Report-Scenario 'P7 non-complete intake statuses -> SKIP, never OK'

    # P8: a Windows-separator record path resolves on both twins.
    Begin-Scenario
    $rootP8 = New-HealthyKit 'p8' 'balanced'
    New-Item -ItemType Directory -Path (Join-Path $rootP8 'docs/specs') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $rootP8 'docs/specs/2026-01-01-intake-fixture.md'), "# Intake Record`n", $utf8)
    Set-IntakeLines $rootP8 'complete' 'docs\specs\2026-01-01-intake-fixture.md'
    Invoke-Doctor -Root $rootP8
    Want-Status 0
    Want-Contains "provenance`tOK"
    Report-Scenario 'P8 Windows-separator intake-record -> OK on both twins'

    # P9: trailing spaces on intake-status are trimmed, not reclassified.
    Begin-Scenario
    $rootP9 = New-HealthyKit 'p9' 'balanced'
    Set-IntakeLines $rootP9 'complete   ' 'docs/specs/2026-01-01-intake-fixture.md'
    Invoke-Doctor -Root $rootP9
    Want-Status 0
    Want-Contains "provenance`tOK"
    Report-Scenario 'P9 trailing spaces on intake-status -> OK'

    # P10: trailing spaces on intake-record are trimmed.
    Begin-Scenario
    $rootP10 = New-HealthyKit 'p10' 'balanced'
    Set-IntakeLines $rootP10 'complete' 'docs/specs/2026-01-01-intake-fixture.md   '
    Invoke-Doctor -Root $rootP10
    Want-Status 0
    Want-Contains "provenance`tOK"
    Report-Scenario 'P10 trailing spaces on intake-record -> OK'

    # P11: trailing tabs on intake-record are trimmed.
    Begin-Scenario
    $rootP11 = New-HealthyKit 'p11' 'balanced'
    Set-IntakeLines $rootP11 'complete' ("docs/specs/2026-01-01-intake-fixture.md" + "`t`t")
    Invoke-Doctor -Root $rootP11
    Want-Status 0
    Want-Contains "provenance`tOK"
    Report-Scenario 'P11 trailing tabs on intake-record -> OK'

    # P12: a parent-directory symlink that escapes the root is rejected.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootP12 = New-HealthyKit 'p12' 'balanced'
        $outsideP12 = Join-Path $tmp 'p12-outside'
        New-Item -ItemType Directory -Path $outsideP12 -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $outsideP12 'rec.md'), "# outside record`n", $utf8)
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootP12 'linked') -Target $outsideP12 -ErrorAction Stop | Out-Null
        Set-IntakeLines $rootP12 'complete' 'linked/rec.md'
        Invoke-Doctor -Root $rootP12
        Want-Status 1
        Want-Contains "provenance`tINCOMPLETE"
        Want-Contains 'outside the project root'
        Report-Scenario 'P12 parent-directory symlink escape -> INCOMPLETE, exit 1'
    } else {
        Skip-Scenario 'P12 parent-directory symlink escape (symlink creation unavailable on this platform)'
    }

    # P13: a final-file symlink that escapes the root is rejected.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootP13 = New-HealthyKit 'p13' 'balanced'
        $outsideP13 = Join-Path $tmp 'p13-outside'
        New-Item -ItemType Directory -Path $outsideP13 -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $outsideP13 'rec.md'), "# outside record`n", $utf8)
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootP13 'docs/specs/outlink.md') -Target (Join-Path $outsideP13 'rec.md') -ErrorAction Stop | Out-Null
        Set-IntakeLines $rootP13 'complete' 'docs/specs/outlink.md'
        Invoke-Doctor -Root $rootP13
        Want-Status 1
        Want-Contains "provenance`tINCOMPLETE"
        Want-Contains 'outside the project root'
        Report-Scenario 'P13 final-file symlink escape -> INCOMPLETE, exit 1'
    } else {
        Skip-Scenario 'P13 final-file symlink escape (symlink creation unavailable on this platform)'
    }

    # P14: an in-root final-file symlink resolves and stays OK.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootP14 = New-HealthyKit 'p14' 'balanced'
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootP14 'docs/specs/inlink.md') -Target (Join-Path $rootP14 'docs/specs/2026-01-01-intake-fixture.md') -ErrorAction Stop | Out-Null
        Set-IntakeLines $rootP14 'complete' 'docs/specs/inlink.md'
        Invoke-Doctor -Root $rootP14
        Want-Status 0
        Want-Contains "provenance`tOK"
        Report-Scenario 'P14 in-root final-file symlink -> OK'
    } else {
        Skip-Scenario 'P14 in-root final-file symlink (symlink creation unavailable on this platform)'
    }

    # P15: an in-root parent-directory symlink stays OK.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootP15 = New-HealthyKit 'p15' 'balanced'
        $aliasTarget = Join-Path $rootP15 'docs/alias-target'
        New-Item -ItemType Directory -Path $aliasTarget -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $aliasTarget 'rec.md'), "# intake`n", $utf8)
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootP15 'docs/alias-parent') -Target $aliasTarget -ErrorAction Stop | Out-Null
        Set-IntakeLines $rootP15 'complete' 'docs/alias-parent/rec.md'
        Invoke-Doctor -Root $rootP15
        Want-Status 0
        Want-Contains "provenance`tOK"
        Report-Scenario 'P15 in-root parent-directory symlink -> OK'
    } else {
        Skip-Scenario 'P15 in-root parent-directory symlink (symlink creation unavailable on this platform)'
    }

    # P16: a dangling link to a missing in-root target is MISSING, exit 1.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootP16 = New-HealthyKit 'p16' 'balanced'
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootP16 'docs/specs/dangling-in.md') -Target (Join-Path $rootP16 'docs/specs/ghost.md') -ErrorAction Stop | Out-Null
        Set-IntakeLines $rootP16 'complete' 'docs/specs/dangling-in.md'
        Invoke-Doctor -Root $rootP16
        Want-Status 1
        Want-Contains "provenance`tMISSING"
        Report-Scenario 'P16 dangling in-root link -> MISSING, exit 1'
    } else {
        Skip-Scenario 'P16 dangling in-root link (symlink creation unavailable on this platform)'
    }

    # P17: a link whose target directory does not exist fails closed, exit 1.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootP17 = New-HealthyKit 'p17' 'balanced'
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootP17 'docs/specs/dangling-noparent.md') -Target (Join-Path $rootP17 'no-such-dir/ghost.md') -ErrorAction Stop | Out-Null
        Set-IntakeLines $rootP17 'complete' 'docs/specs/dangling-noparent.md'
        Invoke-Doctor -Root $rootP17
        Want-Status 1
        Want-Contains "provenance`tINCOMPLETE"
        Want-Contains 'could not be resolved'
        Report-Scenario 'P17 link with missing target directory -> INCOMPLETE, exit 1'
    } else {
        Skip-Scenario 'P17 link with missing target directory (symlink creation unavailable on this platform)'
    }

    # P18: the scaffold's own placeholder intake-status is an advisory skip.
    Begin-Scenario
    $rootP18 = New-HealthyKit 'p18' 'balanced'
    Set-IntakeLines $rootP18 '[unanswered | partial | legacy-partial | complete]' $script:IntakeRecordRel
    Invoke-Doctor -Root $rootP18
    Want-Status 0
    Want-Contains "provenance`tSKIP(placeholder intake-status)"
    Want-NotContains "provenance`tOK"
    Report-Scenario 'P18 scaffold placeholder intake-status -> SKIP, exit 0'

    # P19: an unreadable PROMPTKIT.md is the exit-2 prerequisite, never a partial report.
    Begin-Scenario
    $rootP19 = New-HealthyKit 'p19' 'balanced'
    if (Invoke-DoctorWithoutRead -Root $rootP19 -Path (Join-Path $rootP19 'PROMPTKIT.md')) {
        Want-Status 2
        Want-Contains "prereq`tINCOMPLETE"
        Want-NotContains "provenance`tOK"
        Report-Scenario 'P19 unreadable PROMPTKIT.md -> exit 2 prerequisite'
    } else {
        Skip-Scenario 'P19 unreadable PROMPTKIT.md (cannot deny read on this platform/user)'
    }

    # P20: an inaccessible record directory fails closed, never healthy.
    Begin-Scenario
    $rootP20 = New-HealthyKit 'p20' 'balanced'
    if (Invoke-DoctorWithoutRead -Root $rootP20 -Path (Join-Path $rootP20 'docs/specs') -Directory) {
        Want-Status 1
        Want-Contains "provenance`tMISSING"
        Want-NotContains "provenance`tOK"
        Report-Scenario 'P20 inaccessible docs/specs -> MISSING, exit 1'
    } else {
        Skip-Scenario 'P20 inaccessible docs/specs (cannot deny read on this platform/user)'
    }

    # P21: a component beyond the platform name limit cannot exist -> MISSING.
    Begin-Scenario
    $rootP21 = New-HealthyKit 'p21' 'balanced'
    Set-IntakeLines $rootP21 'complete' ('a' * 260)
    Invoke-Doctor -Root $rootP21
    Want-Status 1
    Want-Contains "provenance`tMISSING"
    Report-Scenario 'P21 overlong record component -> MISSING, exit 1'

    # P22: canonical single-backtick wrapping is unwrapped, matching the bash twin.
    Begin-Scenario
    $rootP22 = New-HealthyKit 'p22' 'balanced'
    $bt = [char]96
    Set-IntakeLines $rootP22 'complete' ($bt + $script:IntakeRecordRel + $bt)
    Invoke-Doctor -Root $rootP22
    Want-Status 0
    Want-Contains "provenance`tOK"
    Report-Scenario 'P22 single-backtick wrapping -> OK'

    # P23: non-canonical double-backtick wrapping resolves to nothing -> MISSING.
    Begin-Scenario
    $rootP23 = New-HealthyKit 'p23' 'balanced'
    Set-IntakeLines $rootP23 'complete' ($bt + $bt + $script:IntakeRecordRel + $bt + $bt)
    Invoke-Doctor -Root $rootP23
    Want-Status 1
    Want-Contains "provenance`tMISSING"
    Want-NotContains "provenance`tOK"
    Report-Scenario 'P23 double-backtick wrapping -> MISSING, exit 1'

    # P24: a trailing separator is normalized instead of changing the classification.
    Begin-Scenario
    $rootP24 = New-HealthyKit 'p24' 'balanced'
    Set-IntakeLines $rootP24 'complete' ($script:IntakeRecordRel + '/')
    Invoke-Doctor -Root $rootP24
    Want-Status 0
    Want-Contains "provenance`tOK"
    Report-Scenario 'P24 trailing-separator record -> OK'

    # P25: an existing but unreadable record is not path-healthy.
    Begin-Scenario
    $rootP25 = New-HealthyKit 'p25' 'balanced'
    if (Invoke-DoctorWithoutRead -Root $rootP25 -Path (Join-Path $rootP25 $script:IntakeRecordRel)) {
        Want-Status 1
        Want-Contains "provenance`tMISSING"
        Want-Contains 'is not readable at'
        Want-NotContains "provenance`tOK"
        Report-Scenario 'P25 unreadable record file -> MISSING, exit 1'
    } else {
        Skip-Scenario 'P25 unreadable record file (cannot deny read on this platform/user)'
    }

    # H1: a dangling symlinked host file is INCOMPLETE and -Fix writes nothing.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootH1 = New-HealthyKit 'h1' 'balanced'
        Remove-Item -LiteralPath (Join-Path $rootH1 'AGENTS.md') -Force
        $h1Target = Join-Path $tmp 'h1-missing-target.md'
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootH1 'AGENTS.md') -Target $h1Target -ErrorAction Stop | Out-Null
        Invoke-Doctor -Root $rootH1 -ExtraArgs @('-Fix')
        Want-Status 1
        Want-Contains "host:AGENTS.md`tINCOMPLETE"
        Want-Contains 'host path is or contains a symlink'
        Want-NotContains 're-emitted by --fix'
        Assert-Scenario (-not (Test-Path -LiteralPath $h1Target)) 'wrote through a dangling symlinked host file'
        Report-Scenario 'H1 dangling symlinked host file -> INCOMPLETE, zero writes'
    } else {
        Skip-Scenario 'H1 dangling symlinked host file (symlink creation unavailable on this platform)'
    }

    # H2: a symlinked host file that escapes the root is INCOMPLETE; the
    # external target stays byte-identical under -Fix.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootH2 = New-HealthyKit 'h2' 'balanced'
        $h2Outside = Join-Path $tmp 'h2-outside.md'
        [IO.File]::WriteAllText($h2Outside, "# outside host file`n", $utf8)
        $h2Before = (Get-FileHash -LiteralPath $h2Outside -Algorithm SHA256).Hash
        Remove-Item -LiteralPath (Join-Path $rootH2 'CLAUDE.md') -Force
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootH2 'CLAUDE.md') -Target $h2Outside -ErrorAction Stop | Out-Null
        Invoke-Doctor -Root $rootH2 -ExtraArgs @('-Fix')
        $h2After = (Get-FileHash -LiteralPath $h2Outside -Algorithm SHA256).Hash
        Want-Status 1
        Want-Contains "host:CLAUDE.md`tINCOMPLETE"
        Want-Contains 'host path is or contains a symlink'
        Assert-Scenario ($h2Before -eq $h2After) 'external target mutated through a symlinked host file'
        Report-Scenario 'H2 symlinked host file escape -> INCOMPLETE, target unchanged'
    } else {
        Skip-Scenario 'H2 symlinked host file escape (symlink creation unavailable on this platform)'
    }

    # H3: even an in-root symlinked host file is INCOMPLETE (no write-through).
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootH3 = New-HealthyKit 'h3' 'balanced'
        $h3Real = Join-Path $rootH3 'CLAUDE.real.md'
        Move-Item -LiteralPath (Join-Path $rootH3 'CLAUDE.md') -Destination $h3Real -Force
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootH3 'CLAUDE.md') -Target $h3Real -ErrorAction Stop | Out-Null
        $h3Before = (Get-FileHash -LiteralPath $h3Real -Algorithm SHA256).Hash
        Invoke-Doctor -Root $rootH3 -ExtraArgs @('-Fix')
        $h3After = (Get-FileHash -LiteralPath $h3Real -Algorithm SHA256).Hash
        Want-Status 1
        Want-Contains "host:CLAUDE.md`tINCOMPLETE"
        Assert-Scenario ($h3Before -eq $h3After) 'in-root symlink target mutated under -Fix'
        Report-Scenario 'H3 in-root symlinked host file -> INCOMPLETE, no write-through'
    } else {
        Skip-Scenario 'H3 in-root symlinked host file (symlink creation unavailable on this platform)'
    }

    # H4: a symlinked parent directory (.opencode) is INCOMPLETE, zero writes.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootH4 = New-HealthyKit 'h4' 'balanced'
        $h4Outside = Join-Path $tmp 'h4-opencode'
        New-Item -ItemType Directory -Path $h4Outside -Force | Out-Null
        $h4Rules = Join-Path $h4Outside 'rules.md'
        Move-Item -LiteralPath (Join-Path $rootH4 '.opencode/rules.md') -Destination $h4Rules -Force
        Remove-Item -LiteralPath (Join-Path $rootH4 '.opencode') -Recurse -Force
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootH4 '.opencode') -Target $h4Outside -ErrorAction Stop | Out-Null
        $h4Before = (Get-FileHash -LiteralPath $h4Rules -Algorithm SHA256).Hash
        Invoke-Doctor -Root $rootH4 -ExtraArgs @('-Fix')
        $h4After = (Get-FileHash -LiteralPath $h4Rules -Algorithm SHA256).Hash
        Want-Status 1
        Want-Contains "host:.opencode/rules.md`tINCOMPLETE"
        Want-Contains 'host path is or contains a symlink'
        Assert-Scenario ($h4Before -eq $h4After) 'external target mutated through a symlinked parent directory'
        Report-Scenario 'H4 symlinked parent directory -> INCOMPLETE, zero writes'
    } else {
        Skip-Scenario 'H4 symlinked parent directory (symlink creation unavailable on this platform)'
    }

    # H5: -Fix verifies engine usability before touching the host file.
    Begin-Scenario
    $rootH5 = New-HealthyKit 'h5' 'balanced'
    $h5Agents = Join-Path $rootH5 'AGENTS.md'
    [IO.File]::WriteAllText($h5Agents, "# Agent notes without the managed block`n", $utf8)
    Remove-Item -LiteralPath (Join-Path $rootH5 '.promptkit/workflows/route.md') -Force
    $h5Before = (Get-FileHash -LiteralPath $h5Agents -Algorithm SHA256).Hash
    Invoke-Doctor -Root $rootH5 -ExtraArgs @('-Fix')
    $h5After = (Get-FileHash -LiteralPath $h5Agents -Algorithm SHA256).Hash
    Want-Status 1
    Want-Contains 'repaired block would reference a missing engine path'
    Want-NotContains 're-emitted by --fix'
    Assert-Scenario ($h5Before -eq $h5After) 'host file mutated even though the engine path was unusable'
    Report-Scenario 'H5 unusable engine path -> MISSING, host file untouched'
    }

    if ($Shard -eq 0 -or $Shard -eq 3) {
    # N8: a .promptkit gitlink without a .gitmodules mapping is MISSING, exit 1 (#667);
    # with the mapping it is OK, exit 0 — including compact `path=.promptkit` syntax and
    # CRLF line endings (a core.autocrlf=true checkout), which must parse identically.
    Begin-Scenario
    $rootN8 = New-HealthyKit 'n8' 'balanced'
    git -C $rootN8 init -q 2>$null
    git -C $rootN8 update-index --add --cacheinfo '160000' '0cfa09390e4f6f0ffe090a6ba193db912b9a3c6d' '.promptkit' 2>$null
    Invoke-Doctor -Root $rootN8
    Want-Status 1
    Want-Contains "submodule`tMISSING(.gitmodules)"
    [IO.File]::WriteAllText((Join-Path $rootN8 '.gitmodules'), "[submodule `"promptkit`"]`n    path = .promptkit`n    url = https://github.com/lowqualityloey/promptkit-os.git`n", $utf8)
    Invoke-Doctor -Root $rootN8
    Want-Status 0
    Want-Contains "submodule`tOK"
    Want-NotContains "submodule`tMISSING"
    [IO.File]::WriteAllText((Join-Path $rootN8 '.gitmodules'), "[submodule `"promptkit`"]`n`tpath=.promptkit`n`turl = https://github.com/lowqualityloey/promptkit-os.git`n", $utf8)
    Invoke-Doctor -Root $rootN8
    Want-Status 0
    Want-Contains "submodule`tOK"
    [IO.File]::WriteAllText((Join-Path $rootN8 '.gitmodules'), "[submodule `"promptkit`"]`r`n`tpath=.promptkit`r`n`turl = https://github.com/lowqualityloey/promptkit-os.git`r`n", $utf8)
    Invoke-Doctor -Root $rootN8
    Want-Status 0
    Want-Contains "submodule`tOK"
    Want-NotContains "submodule`tMISSING"
    Report-Scenario 'N8 gitlink registration -> MISSING(.gitmodules) without mapping, OK with'

    # N9 (#832): a populated 3A projection, a real Task Record, and zero
    # comparable labels must fail closed with INCOMPLETE instead of SKIP.
    Begin-Scenario
    $rootN9 = New-HealthyKit 'n9' 'balanced'
    [IO.File]::WriteAllText((Join-Path $rootN9 'docs/tasks/TASK-2026-01-01-fixture.md'), "# Task Record: header-mismatch fixture`n`n- **Status**: ``in_progress```n- **Owner / Approver**: ``Implementor```n- **Level**: ``2```n", $utf8)
    Invoke-Doctor -Root $rootN9
    Want-Status 1
    Want-Contains "docs-drift`tINCOMPLETE(no comparable labels)"
    Want-Contains 'Mapped `pk:tasks` Status'
    Want-Contains 'Ceremony Level'
    Want-Contains 'Current Actor'
    Want-NotContains "docs-drift`tSKIP(no comparable field)"
    Report-Scenario 'N9 populated 3A + unlabeled Task Record -> INCOMPLETE(no comparable labels)'

    # N10 (#832): a genuinely absent 3A section still degrades to SKIP.
    Begin-Scenario
    $rootN10 = New-HealthyKit 'n10' 'balanced'
    $stateN10 = ([IO.File]::ReadAllText((Join-Path $rootN10 'docs/STATE.md')))
    $cutN10 = $stateN10.IndexOf("## 3A.")
    if ($cutN10 -ge 0) { $stateN10 = $stateN10.Substring(0, $cutN10) }
    [IO.File]::WriteAllText((Join-Path $rootN10 'docs/STATE.md'), $stateN10, $utf8)
    Invoke-Doctor -Root $rootN10
    Want-Status 0
    Want-Contains "docs-drift`tSKIP(no execution-control projection)"
    Want-Contains 'coverage=0/10'
    Want-NotContains 'INCOMPLETE(no comparable labels)'
    Report-Scenario 'N10 absent 3A section -> docs-drift SKIP'

    # Tracked-project fixture for branch-freshness (#834): one commit, a
    # local origin/main ref, and an upstream configured by ref only.
    function New-TrackedKit {
        param([string]$Name)
        $root = New-HealthyKit $Name 'balanced'
        Invoke-SetupGit $root @('config', 'user.name', 'Fixture')
        Invoke-SetupGit $root @('config', 'user.email', 'fixture@example.invalid')
        [IO.File]::WriteAllText((Join-Path $root '.gitignore'), ".promptkit/`n", $utf8)
        Invoke-SetupGit $root @('add', '-A')
        Invoke-SetupGit $root @('commit', '-qm', 'tracked baseline')
        $branchName = ((& git -C $root symbolic-ref --short HEAD | Out-String)).Trim()
        Invoke-SetupGit $root @('remote', 'add', 'origin', 'https://example.invalid/promptkit.git')
        Invoke-SetupGit $root @('update-ref', 'refs/remotes/origin/main', 'HEAD')
        Invoke-SetupGit $root @('config', "branch.$branchName.remote", 'origin')
        Invoke-SetupGit $root @('config', "branch.$branchName.merge", 'refs/heads/main')
        return $root
    }

    function New-UpstreamCommit {
        param([string]$Root, [string]$Base)
        $tree = ((& git -C $Root rev-parse ($Base + '^{tree}') | Out-String)).Trim()
        return ((& git -C $Root commit-tree $tree -p $Base -m 'upstream' | Out-String)).Trim()
    }

    # N11 (#834): branch level with its upstream -> OK.
    Begin-Scenario
    $rootN11 = New-TrackedKit 'n11'
    Invoke-Doctor -Root $rootN11
    Want-Status 0
    Want-Contains "branch-freshness`tOK"
    Want-Contains 'level with origin/main'
    Report-Scenario 'N11 branch level with upstream -> branch-freshness OK'

    # N12 (#834): strictly ahead -> OK.
    Begin-Scenario
    $rootN12 = New-TrackedKit 'n12'
    [IO.File]::WriteAllText((Join-Path $rootN12 'local.txt'), "local`n", $utf8)
    Invoke-SetupGit $rootN12 @('add', 'local.txt')
    Invoke-SetupGit $rootN12 @('commit', '-qm', 'local only')
    Invoke-Doctor -Root $rootN12
    Want-Status 0
    Want-Contains "branch-freshness`tOK"
    Want-Contains 'ahead of origin/main'
    Report-Scenario 'N12 branch strictly ahead -> branch-freshness OK'

    # N13 (#834): strictly behind -> STALE(+1), exit 1.
    Begin-Scenario
    $rootN13 = New-TrackedKit 'n13'
    $baseN13 = ((& git -C $rootN13 rev-parse HEAD | Out-String)).Trim()
    $extraN13 = New-UpstreamCommit $rootN13 $baseN13
    Invoke-SetupGit $rootN13 @('update-ref', 'refs/remotes/origin/main', $extraN13)
    Invoke-Doctor -Root $rootN13
    Want-Status 1
    Want-Contains "branch-freshness`tSTALE(+1)"
    Want-Contains 'behind origin/main'
    Report-Scenario 'N13 branch strictly behind -> STALE(+1), exit 1'

    # N14 (#834): diverged -> STALE(+1) naming the divergence.
    Begin-Scenario
    $rootN14 = New-TrackedKit 'n14'
    $baseN14 = ((& git -C $rootN14 rev-parse HEAD | Out-String)).Trim()
    [IO.File]::WriteAllText((Join-Path $rootN14 'local.txt'), "local`n", $utf8)
    Invoke-SetupGit $rootN14 @('add', 'local.txt')
    Invoke-SetupGit $rootN14 @('commit', '-qm', 'local only')
    $extraN14 = New-UpstreamCommit $rootN14 $baseN14
    Invoke-SetupGit $rootN14 @('update-ref', 'refs/remotes/origin/main', $extraN14)
    Invoke-Doctor -Root $rootN14
    Want-Status 1
    Want-Contains "branch-freshness`tSTALE(+1)"
    Want-Contains 'diverged'
    Report-Scenario 'N14 branch diverged -> STALE(+1) naming divergence, exit 1'

    # N15 (#834): detached HEAD -> SKIP(detached).
    Begin-Scenario
    $rootN15 = New-TrackedKit 'n15'
    Invoke-SetupGit $rootN15 @('checkout', '-q', '--detach', 'HEAD')
    Invoke-Doctor -Root $rootN15
    Want-Status 0
    Want-Contains "branch-freshness`tSKIP(detached)"
    Report-Scenario 'N15 detached HEAD -> SKIP(detached), exit 0'

    # N16 (#834): no configured upstream -> SKIP(no-upstream).
    Begin-Scenario
    $rootN16 = New-HealthyKit 'n16' 'balanced'
    Invoke-SetupGit $rootN16 @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $rootN16 @('config', 'user.email', 'fixture@example.invalid')
    [IO.File]::WriteAllText((Join-Path $rootN16 '.gitignore'), ".promptkit/`n", $utf8)
    Invoke-SetupGit $rootN16 @('add', '-A')
    Invoke-SetupGit $rootN16 @('commit', '-qm', 'no upstream')
    Invoke-Doctor -Root $rootN16
    Want-Status 0
    Want-Contains "branch-freshness`tSKIP(no-upstream)"
    Report-Scenario 'N16 no configured upstream -> SKIP(no-upstream), exit 0'

    # N17 (#835): Section 8 rows beyond the retention window -> eligible.
    Begin-Scenario
    $rootN17 = New-HealthyKit 'n17' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootN17 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
    $s8 = [System.Text.StringBuilder]::new()
    [void]$s8.Append("`n## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n")
    for ($i = 1; $i -le 12; $i++) { [void]$s8.Append("| 2026-01-{0:D2} | Fixture | filler | filler |`n" -f $i) }
    [IO.File]::AppendAllText((Join-Path $rootN17 'docs/STATE.md'), $s8.ToString(), $utf8)
    Invoke-Doctor -Root $rootN17
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: eligible)"
    Want-Contains '2 archivable entry(ies) in 1 contiguous block(s)'
    Want-Contains 'docs/STATE-ARCHIVE.md'
    Report-Scenario 'N17 oversized Section 8 -> STALE(bloat: eligible)'

    # N18 (#835): overage confined to Section 1 -> irreducible.
    Begin-Scenario
    $rootN18 = New-HealthyKit 'n18' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootN18 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
    $stateN18 = [System.Text.StringBuilder]::new()
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $rootN18 'docs/STATE.md'))) {
        [void]$stateN18.Append($line).Append("`n")
        if ($line -like '- **Engine Version**') { for ($i = 1; $i -le 15; $i++) { [void]$stateN18.Append("- narrative filler line $i`n") } }
    }
    [IO.File]::WriteAllText((Join-Path $rootN18 'docs/STATE.md'), $stateN18.ToString(), $utf8)
    Invoke-Doctor -Root $rootN18
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
    Want-Contains 'Section 1 compaction'
    Want-NotContains 'STALE(bloat: eligible)'
    Report-Scenario 'N18 oversized Section 1 only -> STALE(bloat: irreducible)'

    # N19 (#835): after bounded Section 1 compaction -> OK.
    Begin-Scenario
    $rootN19 = New-HealthyKit 'n19' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootN19 'PROMPTKIT.md'), "state-guard: lines=40 tokens=5000 commits=25`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $rootN19 '.gitignore'), ".promptkit/`n", $utf8)
    Invoke-SetupGit $rootN19 @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $rootN19 @('config', 'user.email', 'fixture@example.invalid')
    Invoke-SetupGit $rootN19 @('add', '-A')
    Invoke-SetupGit $rootN19 @('commit', '-qm', 'state baseline')
    $savedN19 = [IO.File]::ReadAllText((Join-Path $rootN19 'docs/STATE.md'))
    $stateN19 = [System.Text.StringBuilder]::new()
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $rootN19 'docs/STATE.md'))) {
        [void]$stateN19.Append($line).Append("`n")
        if ($line -like '- **Engine Version**') { for ($i = 1; $i -le 40; $i++) { [void]$stateN19.Append("- narrative filler line $i`n") } }
    }
    [IO.File]::WriteAllText((Join-Path $rootN19 'docs/STATE.md'), $stateN19.ToString(), $utf8)
    Invoke-Doctor -Root $rootN19
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
    [IO.File]::WriteAllText((Join-Path $rootN19 'docs/STATE.md'), $savedN19, $utf8)
    Invoke-Doctor -Root $rootN19
    Want-Status 0
    Want-Contains "state-freshness`tOK"
    Report-Scenario 'N19 post-compaction STATE.md -> state-freshness OK'

    # S16: docs/STATE.md over the size guard -> STALE(bloat: irreducible), exit 1 (#791).
    Begin-Scenario
    $rootS16 = New-HealthyKit 's16' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootS16 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
    $filler = [System.Text.StringBuilder]::new()
    for ($i = 1; $i -le 15; $i++) { [void]$filler.Append("- filler row $i`n") }
    [IO.File]::AppendAllText((Join-Path $rootS16 'docs/STATE.md'), $filler.ToString(), $utf8)
    Invoke-Doctor -Root $rootS16
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
    Want-Contains 'Section 1 compaction'
    Report-Scenario 'S16 STATE.md over the size guard -> STALE(bloat: irreducible), exit 1'

    # S17: docs/STATE.md trailing HEAD past the commits guard -> STALE(+n), exit 1.
    Begin-Scenario
    $rootS17 = New-HealthyKit 's17' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootS17 'PROMPTKIT.md'), "state-guard: lines=500 tokens=6000 commits=2`n", $utf8)
    Invoke-SetupGit $rootS17 @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $rootS17 @('config', 'user.email', 'fixture@example.invalid')
    Invoke-SetupGit $rootS17 @('add', 'PROMPTKIT.md', 'docs')
    Invoke-SetupGit $rootS17 @('commit', '-qm', 'state baseline')
    for ($i = 1; $i -le 3; $i++) {
        [IO.File]::AppendAllText((Join-Path $rootS17 'notes.txt'), "note $i`n", $utf8)
        Invoke-SetupGit $rootS17 @('add', 'notes.txt')
        Invoke-SetupGit $rootS17 @('commit', '-qm', "note $i")
    }
    Invoke-Doctor -Root $rootS17
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(+3)"
    Report-Scenario 'S17 STATE.md stale against HEAD -> STALE(+3), exit 1'

    # S18: a fresh committed STATE.md inside the guard -> state-freshness OK, exit 0.
    Begin-Scenario
    $rootS18 = New-HealthyKit 's18' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootS18 'PROMPTKIT.md'), "state-guard: lines=500 tokens=6000 commits=25`n", $utf8)
    Invoke-SetupGit $rootS18 @('config', 'user.name', 'Fixture')
    Invoke-SetupGit $rootS18 @('config', 'user.email', 'fixture@example.invalid')
    Invoke-SetupGit $rootS18 @('add', 'PROMPTKIT.md', 'docs')
    Invoke-SetupGit $rootS18 @('commit', '-qm', 'healthy baseline')
    Invoke-Doctor -Root $rootS18
    Want-Status 0
    Want-Contains "state-freshness`tOK"
    Report-Scenario 'S18 fresh committed STATE.md -> state-freshness OK, exit 0'

    # S19: state-guard: off disables the row -> SKIP(guard off), exit 0.
    Begin-Scenario
    $rootS19 = New-HealthyKit 's19' 'balanced'
    [IO.File]::AppendAllText((Join-Path $rootS19 'PROMPTKIT.md'), "state-guard: off`n", $utf8)
    Invoke-Doctor -Root $rootS19
    Want-Status 0
    Want-Contains "state-freshness`tSKIP(guard off)"
    Report-Scenario 'S19 state-guard: off -> SKIP(guard off), exit 0'

    # W1 (#902): 5,399/6,000 tokens (89%) stays below the WARN band -> OK.
    Begin-Scenario
    $rootW1 = New-HealthyKit 'w1' 'balanced'
    Add-StateGuard $rootW1 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW1 'docs/STATE.md') 5399
    Invoke-CommitFixture $rootW1 'w1 baseline'
    Invoke-Doctor -Root $rootW1
    Want-Status 0
    Want-Contains "state-freshness`tOK"
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W1 5,399/6,000 tokens (89%) -> OK, exit 0'

    # W2 (#902): 5,400/6,000 tokens (90%) enters WARN with exact triplets.
    Begin-Scenario
    $rootW2 = New-HealthyKit 'w2' 'balanced'
    Add-StateGuard $rootW2 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW2 'docs/STATE.md') 5400
    Invoke-CommitFixture $rootW2 'w2 baseline'
    Invoke-Doctor -Root $rootW2
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    Want-Contains 'tokens=5400 guard=6000 headroom=600'
    Want-Contains 'pk:checkpoint'
    Want-Contains 'advisory; only STALE on this row blocks release closeout'
    Report-Scenario 'W2 5,400/6,000 tokens (90%) -> WARN with exact triplets'

    # W3 (#902): 5,940/6,000 tokens (99%) -> WARN, exit 0.
    Begin-Scenario
    $rootW3 = New-HealthyKit 'w3' 'balanced'
    Add-StateGuard $rootW3 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW3 'docs/STATE.md') 5940
    Invoke-CommitFixture $rootW3 'w3 baseline'
    Invoke-Doctor -Root $rootW3
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    Want-Contains 'tokens=5940 guard=6000 headroom=60'
    Report-Scenario 'W3 5,940/6,000 tokens (99%) -> WARN(near guard)'

    # W4 (#902): exactly 6,000/6,000 tokens is WARN, never STALE; -Json
    # carries the exact status string.
    Begin-Scenario
    $rootW4 = New-HealthyKit 'w4' 'balanced'
    Add-StateGuard $rootW4 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW4 'docs/STATE.md') 6000
    Invoke-CommitFixture $rootW4 'w4 baseline'
    Invoke-Doctor -Root $rootW4
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    Want-Contains 'tokens=6000 guard=6000 headroom=0'
    Want-NotContains 'STALE(bloat'
    Invoke-Doctor -Root $rootW4 -ExtraArgs @('-Json')
    Want-Status 0
    $parsedW4 = $null
    try { $parsedW4 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedW4 = $null }
    $rowW4 = if ($null -ne $parsedW4) { @($parsedW4.checks | Where-Object { $_.scope -eq 'state-freshness' }) } else { @() }
    Assert-Scenario ($rowW4.Count -eq 1 -and $rowW4[0].status -eq 'WARN(near guard)') '--json did not carry exact state-freshness status WARN(near guard)'
    Report-Scenario 'W4 6,000/6,000 tokens (100%) -> WARN, headroom 0, not STALE'

    # W5 (#902): 6,001/6,000 tokens preserves the blocking STALE verdict.
    Begin-Scenario
    $rootW5 = New-HealthyKit 'w5' 'balanced'
    Add-StateGuard $rootW5 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW5 'docs/STATE.md') 6001
    Invoke-CommitFixture $rootW5 'w5 baseline'
    Invoke-Doctor -Root $rootW5
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
    Want-Contains 'tokens 6001 > 6000'
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W5 6,001/6,000 tokens (101%) -> STALE(bloat: irreducible)'

    # W6 (#902): 449/500 lines (89%) stays below the WARN band -> OK.
    Begin-Scenario
    $rootW6 = New-HealthyKit 'w6' 'balanced'
    Pad-StateToLines (Join-Path $rootW6 'docs/STATE.md') 449
    Invoke-CommitFixture $rootW6 'w6 baseline'
    Invoke-Doctor -Root $rootW6
    Want-Status 0
    Want-Contains "state-freshness`tOK"
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W6 449/500 lines (89%) -> OK, exit 0'

    # W7 (#902): 450/500 lines (90%) -> WARN with exact line triplets.
    Begin-Scenario
    $rootW7 = New-HealthyKit 'w7' 'balanced'
    Pad-StateToLines (Join-Path $rootW7 'docs/STATE.md') 450
    Invoke-CommitFixture $rootW7 'w7 baseline'
    Invoke-Doctor -Root $rootW7
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    Want-Contains 'lines=450 guard=500 headroom=50'
    Report-Scenario 'W7 450/500 lines (90%) -> WARN with exact triplets'

    # W8 (#902): exactly 500/500 lines is WARN, never STALE.
    Begin-Scenario
    $rootW8 = New-HealthyKit 'w8' 'balanced'
    Pad-StateToLines (Join-Path $rootW8 'docs/STATE.md') 500
    Invoke-CommitFixture $rootW8 'w8 baseline'
    Invoke-Doctor -Root $rootW8
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    Want-Contains 'lines=500 guard=500 headroom=0'
    Want-NotContains 'STALE(bloat'
    Report-Scenario 'W8 500/500 lines (100%) -> WARN, headroom 0, not STALE'

    # W9 (#902): 501/500 lines preserves the blocking STALE verdict.
    Begin-Scenario
    $rootW9 = New-HealthyKit 'w9' 'balanced'
    Pad-StateToLines (Join-Path $rootW9 'docs/STATE.md') 501
    Invoke-CommitFixture $rootW9 'w9 baseline'
    Invoke-Doctor -Root $rootW9
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
    Want-Contains 'lines 501 > 500'
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W9 501/500 lines (101%) -> STALE(bloat: irreducible)'

    # W10 (#902): 90%-100% with no commit history still WARNs and says so.
    Begin-Scenario
    $rootW10 = New-HealthyKit 'w10' 'balanced'
    Add-StateGuard $rootW10 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW10 'docs/STATE.md') 5400
    Invoke-Doctor -Root $rootW10
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    Want-Contains 'commit staleness unverified (git history unavailable)'
    Report-Scenario 'W10 near guard without git history -> WARN, exit 0'

    # W11 (#902): below 90% with no history keeps the existing SKIP.
    Begin-Scenario
    $rootW11 = New-HealthyKit 'w11' 'balanced'
    Add-StateGuard $rootW11 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW11 'docs/STATE.md') 5399
    Invoke-Doctor -Root $rootW11
    Want-Status 0
    Want-Contains "state-freshness`tSKIP(staleness unverified)"
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W11 below 90% without history -> SKIP(staleness unverified)'

    # W12 (#902): commit staleness outranks the near-band WARN -> STALE(+n).
    Begin-Scenario
    $rootW12 = New-HealthyKit 'w12' 'balanced'
    Add-StateGuard $rootW12 'state-guard: lines=500 tokens=6000 commits=2'
    Pad-StateToTokens (Join-Path $rootW12 'docs/STATE.md') 5400
    Invoke-CommitFixture $rootW12 'w12 baseline'
    for ($i = 1; $i -le 3; $i++) {
        [IO.File]::AppendAllText((Join-Path $rootW12 'notes.txt'), "note $i`n", $utf8)
        Invoke-SetupGit $rootW12 @('add', 'notes.txt')
        Invoke-SetupGit $rootW12 @('commit', '-qm', "note $i")
    }
    Invoke-Doctor -Root $rootW12
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(+3)"
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W12 near band + commit staleness -> STALE(+3)'

    # W13 (#902): over-100% plus commit staleness keeps the bloat+count verdict.
    Begin-Scenario
    $rootW13 = New-HealthyKit 'w13' 'balanced'
    Add-StateGuard $rootW13 'state-guard: lines=100 tokens=100000 commits=2'
    Pad-StateToLines (Join-Path $rootW13 'docs/STATE.md') 101
    Invoke-CommitFixture $rootW13 'w13 baseline'
    for ($i = 1; $i -le 3; $i++) {
        [IO.File]::AppendAllText((Join-Path $rootW13 'notes.txt'), "note $i`n", $utf8)
        Invoke-SetupGit $rootW13 @('add', 'notes.txt')
        Invoke-SetupGit $rootW13 @('commit', '-qm', "note $i")
    }
    Invoke-Doctor -Root $rootW13
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible+3)"
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W13 over guard + commit staleness -> STALE(bloat: irreducible+3)'

    # W15 (#902): both disablement spellings suppress the warning.
    Begin-Scenario
    $rootW15 = New-HealthyKit 'w15' 'balanced'
    Add-StateGuard $rootW15 'state-guard: off'
    Pad-StateToLines (Join-Path $rootW15 'docs/STATE.md') 450
    Invoke-Doctor -Root $rootW15
    Want-Status 0
    Want-Contains "state-freshness`tSKIP(guard off)"
    Want-NotContains 'WARN(near guard)'
    $profileW15 = Join-Path $rootW15 'PROMPTKIT.md'
    $profileTextW15 = [IO.File]::ReadAllText($profileW15)
    [IO.File]::WriteAllText($profileW15, $profileTextW15.Replace('state-guard: off', 'state-guard: disabled'), $utf8)
    Invoke-Doctor -Root $rootW15
    Want-Status 0
    Want-Contains "state-freshness`tSKIP(guard off)"
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W15 state-guard off and disabled -> SKIP(guard off), no warning'

    # W16 (#902): near one guard but over the other is STALE, never WARN.
    Begin-Scenario
    $rootW16 = New-HealthyKit 'w16' 'balanced'
    Add-StateGuard $rootW16 'state-guard: lines=500 tokens=6000 commits=25'
    Pad-StateToTokens (Join-Path $rootW16 'docs/STATE.md') 6001
    Pad-StateToLines (Join-Path $rootW16 'docs/STATE.md') 450
    Invoke-CommitFixture $rootW16 'w16 baseline'
    Invoke-Doctor -Root $rootW16
    Want-Status 1
    Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
    Want-Contains '> 6000'
    Want-NotContains 'WARN(near guard)'
    Report-Scenario 'W16 450/500 lines + over-token guard -> STALE(bloat), no WARN'

    # N22: every installed host directive is audited, not just the first match.
    Begin-Scenario
    $rootN22 = New-HealthyKit 'n22' 'balanced'
    $engineN22 = Join-Path $rootN22 '.promptkit'
    $oldN22 = Get-ShortSha $engineN22
    [IO.File]::AppendAllText((Join-Path $engineN22 'ENGINE.md'), "engine refresh`n", $utf8)
    Invoke-SetupGit $engineN22 @('add', 'ENGINE.md')
    Invoke-SetupGit $engineN22 @('commit', '-qm', 'engine refresh')
    $newN22 = Get-ShortSha $engineN22
    Write-Hosts $rootN22 $newN22
    Write-HostFile $rootN22 'GEMINI.md' $newN22
    Write-HostFile $rootN22 'CLAUDE.md' $oldN22
    Write-HostFile $rootN22 '.cursorrules' 'deadbeef'
    Write-State $rootN22 $newN22
    Invoke-Doctor -Root $rootN22
    Want-Status 1
    Want-Contains "host:CLAUDE.md`tSTALE"
    Want-Contains "host:.cursorrules`tDIVERGED"
    Want-Contains "host:GEMINI.md`tOK"
    Report-Scenario 'N22 all host stamps audited: stale and diverged secondary hosts'

    # N23: an explicit split declaration makes a GEMINI-only install valid while
    # AGENTS.md intentionally carries no managed block.
    Begin-Scenario
    $rootN23 = New-HealthyKit 'n23' 'balanced'
    $shaN23 = Get-ShortSha (Join-Path $rootN23 '.promptkit')
    Write-HostFile $rootN23 'GEMINI.md' $shaN23
    [IO.File]::AppendAllText((Join-Path $rootN23 'PROMPTKIT.md'), ('  gemini-directive: `GEMINI.md`' + "`n"), $utf8)
    [IO.File]::WriteAllText((Join-Path $rootN23 'AGENTS.md'), "# Agent notes without a managed block`n", $utf8)
    Invoke-Doctor -Root $rootN23
    Want-Status 0
    Want-Contains "host:AGENTS.md`tSKIP(intentional host split)"
    Want-Contains "host:GEMINI.md`tOK"
    Report-Scenario 'N23 declared split GEMINI.md -> AGENTS SKIP, GEMINI OK'

    # N24: a declared split does not excuse a stale GEMINI.md stamp.
    Begin-Scenario
    $rootN24 = New-HealthyKit 'n24' 'balanced'
    $engineN24 = Join-Path $rootN24 '.promptkit'
    $oldN24 = Get-ShortSha $engineN24
    [IO.File]::AppendAllText((Join-Path $engineN24 'ENGINE.md'), "engine refresh`n", $utf8)
    Invoke-SetupGit $engineN24 @('add', 'ENGINE.md')
    Invoke-SetupGit $engineN24 @('commit', '-qm', 'engine refresh')
    $newN24 = Get-ShortSha $engineN24
    Write-Hosts $rootN24 $newN24
    [IO.File]::AppendAllText((Join-Path $rootN24 'PROMPTKIT.md'), "gemini-directive: GEMINI.md`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $rootN24 'AGENTS.md'), "# Agent notes without a managed block`n", $utf8)
    Write-HostFile $rootN24 'GEMINI.md' $oldN24
    Write-State $rootN24 $newN24
    Invoke-Doctor -Root $rootN24
    Want-Status 1
    Want-Contains "host:GEMINI.md`tSTALE"
    Want-Contains "host:AGENTS.md`tSKIP(intentional host split)"
    Report-Scenario 'N24 declared split with stale GEMINI stamp -> STALE, exit 1'

    # N25: the documented 24,000-byte host cap is a second valid split signal.
    Begin-Scenario
    $rootN25 = New-HealthyKit 'n25' 'balanced'
    $shaN25 = Get-ShortSha (Join-Path $rootN25 '.promptkit')
    Write-HostFile $rootN25 'GEMINI.md' $shaN25
    $padN25 = [string]::new('x', 23990) + "`n"
    [IO.File]::WriteAllText((Join-Path $rootN25 'AGENTS.md'), $padN25, $utf8)
    Invoke-Doctor -Root $rootN25
    Want-Status 0
    Want-Contains "host:AGENTS.md`tSKIP(intentional host split)"
    Want-Contains "host:GEMINI.md`tOK"
    Report-Scenario 'N25 24,000-byte host-cap split -> AGENTS SKIP, GEMINI OK'

    # N26: a split declaration with both managed blocks is a duplicate install.
    Begin-Scenario
    $rootN26 = New-HealthyKit 'n26' 'balanced'
    $shaN26 = Get-ShortSha (Join-Path $rootN26 '.promptkit')
    Write-HostFile $rootN26 'GEMINI.md' $shaN26
    [IO.File]::AppendAllText((Join-Path $rootN26 'PROMPTKIT.md'), "gemini-directive: GEMINI.md`n", $utf8)
    Invoke-Doctor -Root $rootN26
    Want-Status 1
    Want-Contains "host:AGENTS.md`tDIVERGED"
    Want-Contains "host:GEMINI.md`tOK"
    Report-Scenario 'N26 declared split with duplicate blocks -> DIVERGED'

    # N27: a managed block without an Engine stamp is INCOMPLETE.
    Begin-Scenario
    $rootN27 = New-HealthyKit 'n27' 'balanced'
    $blockN27 = "<!-- PROMPTKIT_START -->`n## PromptKit OS`nNo Engine stamp here`n<!-- PROMPTKIT_END -->`n"
    [IO.File]::WriteAllText((Join-Path $rootN27 'CLAUDE.md'), $blockN27, $utf8)
    Invoke-Doctor -Root $rootN27
    Want-Status 1
    Want-Contains "host:CLAUDE.md`tINCOMPLETE"
    Report-Scenario 'N27 host block without Engine stamp -> INCOMPLETE'

    # N28: the #764 default is one block in AGENTS.md; an undeclared GEMINI.md
    # duplicate is double injection and fails even without a split declaration.
    Begin-Scenario
    $rootN28 = New-HealthyKit 'n28' 'balanced'
    $shaN28 = Get-ShortSha (Join-Path $rootN28 '.promptkit')
    Write-HostFile $rootN28 'GEMINI.md' $shaN28
    Invoke-Doctor -Root $rootN28
    Want-Status 1
    Want-Contains "host:AGENTS.md`tDIVERGED"
    Want-Contains "host:GEMINI.md`tOK"
    Report-Scenario 'N28 undeclared duplicate GEMINI.md block -> AGENTS DIVERGED'

    # N29: an empty Engine SHA is not a match and must be INCOMPLETE.
    Begin-Scenario
    $rootN29 = New-HealthyKit 'n29' 'balanced'
    $blockN29 = "<!-- PROMPTKIT_START -->`n## PromptKit OS`nEngine: v1.2.3 () - stamped at install time`nLite - 6 workflows`n<!-- PROMPTKIT_END -->`n"
    [IO.File]::WriteAllText((Join-Path $rootN29 'CLAUDE.md'), $blockN29, $utf8)
    Invoke-Doctor -Root $rootN29
    Want-Status 1
    Want-Contains "host:CLAUDE.md`tINCOMPLETE"
    Report-Scenario 'N29 empty Engine SHA -> INCOMPLETE'

    # N30: a symlinked GEMINI.md never grants AGENTS.md an intentional-split SKIP.
    if ($script:SymlinkCapable) {
        Begin-Scenario
        $rootN30 = New-HealthyKit 'n30' 'balanced'
        $shaN30 = Get-ShortSha (Join-Path $rootN30 '.promptkit')
        Write-HostFile $rootN30 'GEMINI.real.md' $shaN30
        New-Item -ItemType SymbolicLink -Path (Join-Path $rootN30 'GEMINI.md') -Target (Join-Path $rootN30 'GEMINI.real.md') -ErrorAction Stop | Out-Null
        [IO.File]::AppendAllText((Join-Path $rootN30 'PROMPTKIT.md'), "gemini-directive: GEMINI.md`n", $utf8)
        [IO.File]::WriteAllText((Join-Path $rootN30 'AGENTS.md'), "# Agent notes without a managed block`n", $utf8)
        Invoke-Doctor -Root $rootN30
        Want-Status 1
        Want-Contains "host:GEMINI.md`tINCOMPLETE"
        Want-Contains 'host path is or contains a symlink'
        Want-NotContains "host:AGENTS.md`tSKIP(intentional host split)"
        Report-Scenario 'N30 symlinked GEMINI.md -> no intentional-split SKIP'
    } else {
        Skip-Scenario 'N30 symlinked GEMINI.md (symlink creation unavailable on this platform)'
    }

    # N31: -Fix refuses to append a second block when an unqualified GEMINI.md
    # block already exists, and leaves AGENTS.md byte-identical.
    Begin-Scenario
    $rootN31 = New-HealthyKit 'n31' 'balanced'
    $shaN31 = Get-ShortSha (Join-Path $rootN31 '.promptkit')
    Write-HostFile $rootN31 'GEMINI.md' $shaN31
    [IO.File]::WriteAllText((Join-Path $rootN31 'AGENTS.md'), "# Agent notes without a managed block`n", $utf8)
    $beforeN31 = (Get-FileHash -LiteralPath (Join-Path $rootN31 'AGENTS.md') -Algorithm SHA256).Hash
    Invoke-Doctor -Root $rootN31 -ExtraArgs @('-Fix')
    $afterN31 = (Get-FileHash -LiteralPath (Join-Path $rootN31 'AGENTS.md') -Algorithm SHA256).Hash
    Want-Status 1
    Want-Contains "host:AGENTS.md`tDIVERGED"
    Want-Contains 'refusing to append a second block'
    Assert-Scenario ($beforeN31 -eq $afterN31) 'AGENTS.md mutated under -Fix'
    Report-Scenario 'N31 --fix refuses unqualified GEMINI split -> AGENTS unchanged'

    # N32: an Engine line in host prose outside the managed block must not hijack
    # the version row or the host stamp audit.
    Begin-Scenario
    $rootN32 = New-HealthyKit 'n32' 'balanced'
    $shaN32 = Get-ShortSha (Join-Path $rootN32 '.promptkit')
    $blockN32 = "Engine: v9.9.9 (deadbeef)`n# Host prose before the managed block`n<!-- PROMPTKIT_START -->`n## PromptKit OS`nEngine: v1.2.3 ($shaN32) - stamped at install time`n<!-- PROMPTKIT_END -->`n"
    [IO.File]::WriteAllText((Join-Path $rootN32 'AGENTS.md'), $blockN32, $utf8)
    Invoke-Doctor -Root $rootN32
    Want-Status 0
    Want-Contains "host:AGENTS.md`tOK"
    Want-Contains "version`tOK`tengine v1.2.3"
    Want-NotContains 'v9.9.9'
    Report-Scenario 'N32 Engine line outside the managed block is ignored'

    # N33: both Cursor directive files matching the engine are audited as OK.
    Begin-Scenario
    $rootN33 = New-HealthyKit 'n33' 'balanced'
    $shaN33 = Get-ShortSha (Join-Path $rootN33 '.promptkit')
    Write-HostFile $rootN33 '.cursor/rules/promptkit.mdc' $shaN33
    Invoke-Doctor -Root $rootN33
    Want-Status 0
    Want-Contains "host:.cursorrules`tOK"
    Want-Contains "host:.cursor/rules/promptkit.mdc`tOK"
    Report-Scenario 'N33 dual Cursor files both current -> both OK'

    # N34: a stale modern Cursor file is STALE even when .cursorrules is current.
    Begin-Scenario
    $rootN34 = New-HealthyKit 'n34' 'balanced'
    $engineN34 = Join-Path $rootN34 '.promptkit'
    $oldN34 = Get-ShortSha $engineN34
    [IO.File]::AppendAllText((Join-Path $engineN34 'ENGINE.md'), "engine refresh`n", $utf8)
    Invoke-SetupGit $engineN34 @('add', 'ENGINE.md')
    Invoke-SetupGit $engineN34 @('commit', '-qm', 'engine refresh')
    $newN34 = Get-ShortSha $engineN34
    Write-Hosts $rootN34 $newN34
    Write-State $rootN34 $newN34
    Write-HostFile $rootN34 '.cursor/rules/promptkit.mdc' $oldN34
    Invoke-Doctor -Root $rootN34
    Want-Status 1
    Want-Contains "host:.cursorrules`tOK"
    Want-Contains "host:.cursor/rules/promptkit.mdc`tSTALE"
    Report-Scenario 'N34 stale modern Cursor file -> STALE, .cursorrules OK'

    # N35: an unresolvable modern Cursor stamp is DIVERGED, not silently ignored.
    Begin-Scenario
    $rootN35 = New-HealthyKit 'n35' 'balanced'
    Write-HostFile $rootN35 '.cursor/rules/promptkit.mdc' 'deadbeef'
    Invoke-Doctor -Root $rootN35
    Want-Status 1
    Want-Contains "host:.cursorrules`tOK"
    Want-Contains "host:.cursor/rules/promptkit.mdc`tDIVERGED"
    Report-Scenario 'N35 unresolvable modern Cursor stamp -> DIVERGED'
    }

    if ($Shard -eq 0 -or $Shard -eq 4) {
    # --- Issue #886: -Release consistency verdict & -Json evidence ----------
    function Write-ReleaseStatusBlock {
        param([string]$Version, [string]$Tag, [string]$Commit, [string]$Status, [int64]$AssetSize, [string]$AssetSha)
        return "<!-- RELEASE-STATUS:START -->`nversion: $Version`ntag: $Tag`ncommit: $Commit`nstatus: $Status`nasset_size_bytes: $AssetSize`nasset_sha256: $AssetSha`n<!-- RELEASE-STATUS:END -->`n"
    }

    function New-MockGhScript {
        param(
            [string]$Name,
            [string]$Body,
            [int]$ExitCode = 0,
            [string]$StderrMsg = '',
            [string]$RefBody = '',
            [int]$RefExitCode = 0,
            [string]$RefStderr = '',
            [hashtable]$TagObjects = @{},
            [int]$SleepSeconds = 0
        )
        $scriptPath = Join-Path $tmp "$Name.ps1"
        $escapedBody = $Body.Replace("'", "''")
        $escapedErr = $StderrMsg.Replace("'", "''")
        $escapedRefBody = $RefBody.Replace("'", "''")
        $escapedRefErr = $RefStderr.Replace("'", "''")
        $lines = @(
            'param([string]$Verb, [string]$Endpoint)'
        )
        if ($SleepSeconds -gt 0) { $lines += "Start-Sleep -Seconds $SleepSeconds" }
        $lines += 'if (-not [string]::IsNullOrWhiteSpace($env:GH_CALL_LOG)) { Add-Content -LiteralPath $env:GH_CALL_LOG -Value $Endpoint }'
        if ($ExitCode -ne 0) {
            if (-not [string]::IsNullOrEmpty($StderrMsg)) {
                $lines += "[Console]::Error.WriteLine('$escapedErr')"
            }
            if (-not [string]::IsNullOrEmpty($Body)) {
                $lines += "Write-Output '$escapedBody'"
            }
            $lines += "exit $ExitCode"
        } else {
            $lines += 'if ($Endpoint -like ''*/git/ref/tags/*'') {'
            if (-not [string]::IsNullOrEmpty($RefStderr)) {
                $lines += "    [Console]::Error.WriteLine('$escapedRefErr')"
            }
            if (-not [string]::IsNullOrEmpty($RefBody)) {
                $lines += "    Write-Output '$escapedRefBody'"
            }
            $lines += "    exit $RefExitCode"
            $lines += '}'
            if ($TagObjects.Count -gt 0) {
                $lines += 'if ($Endpoint -match ''/git/tags/([0-9a-fA-F]+)$'') {'
                $lines += '    $tagSha = $Matches[1].ToLowerInvariant()'
                foreach ($k in $TagObjects.Keys) {
                    $obj = $TagObjects[$k]
                    $kLower = ([string]$k).ToLowerInvariant()
                    $oBody = if ($obj.ContainsKey('Body')) { ([string]$obj['Body']).Replace("'", "''") } else { '' }
                    $oErr = if ($obj.ContainsKey('Stderr')) { ([string]$obj['Stderr']).Replace("'", "''") } else { '' }
                    $oCode = if ($obj.ContainsKey('ExitCode') -and $null -ne $obj['ExitCode']) { [int]$obj['ExitCode'] } else { 0 }
                    $lines += "    if (`$tagSha -eq '$kLower') {"
                    if (-not [string]::IsNullOrEmpty($oErr)) { $lines += "        [Console]::Error.WriteLine('$oErr')" }
                    if (-not [string]::IsNullOrEmpty($oBody)) { $lines += "        Write-Output '$oBody'" }
                    $lines += "        exit $oCode"
                    $lines += '    }'
                }
                $lines += "    [Console]::Error.WriteLine('gh: Not Found (HTTP 404)')"
                $lines += '    exit 1'
                $lines += '}'
            }
            if (-not [string]::IsNullOrEmpty($StderrMsg)) {
                $lines += "[Console]::Error.WriteLine('$escapedErr')"
            }
            if (-not [string]::IsNullOrEmpty($Body)) {
                $lines += "Write-Output '$escapedBody'"
            }
            $lines += 'exit 0'
        }
        [IO.File]::WriteAllText($scriptPath, ($lines -join "`n") + "`n", $utf8)
        return $scriptPath
    }

    function New-ReleaseKit {
        param([string]$Name, [string]$Version = '1.2.3', [switch]$NoUpstream, [switch]$NoRemoteDefault)
        $r = New-HealthyKit $Name 'balanced'
        Invoke-SetupGit $r @('config', 'user.name', 'Fixture')
        Invoke-SetupGit $r @('config', 'user.email', 'fixture@example.invalid')
        Invoke-SetupGit $r @('branch', '-M', 'main')

        # Create release asset and package.json
        $distDir = Join-Path $r 'dist'
        New-Item -ItemType Directory -Path $distDir -Force | Out-Null
        $assetRel = "dist/fixture-$Version.tar.gz"
        $assetFull = Join-Path $r $assetRel
        [IO.File]::WriteAllText($assetFull, "release-payload-$Version`n", $utf8)
        $assetSha = (Get-FileHash -LiteralPath $assetFull -Algorithm SHA256).Hash.ToLowerInvariant()
        $assetSize = [int64](Get-Item -LiteralPath $assetFull -Force).Length
        [IO.File]::WriteAllText((Join-Path $r 'package.json'), "{`"name`":`"fixture-app`",`"version`":`"$Version`"}`n", $utf8)

        # Initial commit to obtain a real 40-char commit SHA and tag it (stage
        # explicit paths so .promptkit is not indexed as an unmapped gitlink).
        Invoke-SetupGit $r @('add', 'package.json', 'dist', 'docs', 'PROMPTKIT.md')
        Invoke-SetupGit $r @('commit', '-qm', 'base release commit')
        $commitSha = ((& git -C $r rev-parse HEAD | Out-String)).Trim().ToLowerInvariant()
        Invoke-SetupGit $r @('tag', "v$Version", $commitSha)

        # Write #884 manifest and 3 status owners (README.md, docs/STATE.md, docs/releases/v<ver>.md)
        $relDir = Join-Path $r 'docs/releases'
        New-Item -ItemType Directory -Path $relDir -Force | Out-Null
        $block = Write-ReleaseStatusBlock -Version $Version -Tag "v$Version" -Commit $commitSha -Status 'published' -AssetSize $assetSize -AssetSha $assetSha
        [IO.File]::WriteAllText((Join-Path $r 'README.md'), "# Fixture`n`n$block", $utf8)
        [IO.File]::AppendAllText((Join-Path $r 'docs/STATE.md'), "`n$block", $utf8)
        [IO.File]::WriteAllText((Join-Path $relDir "v$Version.md"), "# Release v$Version`n`n$block", $utf8)

        $manifestObj = [ordered]@{
            schema_version   = '1'
            repository       = 'example/fixture'
            version          = $Version
            tag              = "v$Version"
            commit_sha       = $commitSha
            status           = 'published'
            created_at       = '2026-01-01T00:00:00Z'
            approved_at      = '2026-01-01T01:00:00Z'
            tagged_at        = '2026-01-01T02:00:00Z'
            published_at     = '2026-01-01T03:00:00Z'
            approval_ref     = 'PR#1'
            ci_run_url       = 'https://github.com/example/fixture/actions/runs/1'
            source_url       = "https://github.com/example/fixture/releases/tag/v$Version"
            mirror_url       = ''
            asset_path       = $assetRel
            asset_size_bytes = $assetSize
            asset_sha256     = $assetSha
            status_owners    = @('README.md', 'docs/STATE.md', "docs/releases/v$Version.md")
        }
        [IO.File]::WriteAllText((Join-Path $relDir "$Version.json"), ($manifestObj | ConvertTo-Json -Depth 5) + "`n", $utf8)

        Invoke-SetupGit $r @('add', 'README.md', 'docs')
        Invoke-SetupGit $r @('commit', '-qm', 'record release manifest and status owners')
        if (-not $NoRemoteDefault) {
            Invoke-SetupGit $r @('update-ref', 'refs/remotes/origin/main', 'HEAD')
            if (-not $NoUpstream) {
                Invoke-SetupGit $r @('config', 'branch.main.remote', 'origin')
                Invoke-SetupGit $r @('config', 'branch.main.merge', 'refs/heads/main')
            }
        }

        $ghJson = (@{
            tag_name         = "v$Version"
            target_commitish = $commitSha
            assets           = @(@{
                name   = "fixture-$Version.tar.gz"
                digest = "sha256:$assetSha"
                size   = $assetSize
            })
        } | ConvertTo-Json -Depth 5 -Compress)
        $refJson = (@{
            ref    = "refs/tags/v$Version"
            object = @{
                type = 'commit'
                sha  = $commitSha
            }
        } | ConvertTo-Json -Depth 5 -Compress)
        $ghMock = New-MockGhScript -Name "gh-$Name" -Body $ghJson -ExitCode 0 -RefBody $refJson

        return [ordered]@{
            Root      = $r
            CommitSha = $commitSha
            AssetRel  = $assetRel
            AssetSha  = $assetSha
            AssetSize = $assetSize
            GhMock    = $ghMock
        }
    }

    # R1: clean release -> MATCH, exit 0, read-only (tree byte-identical)
    Begin-Scenario
    $fxR1 = New-ReleaseKit 'r1'
    $snapBeforeR1 = Get-TreeSnapshot $fxR1.Root
    Invoke-Doctor -Root $fxR1.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR1.GhMock }
    $snapAfterR1 = Get-TreeSnapshot $fxR1.Root
    Want-Status 0
    Want-Contains "release-consistency`tMATCH`t"
    Want-Contains 'manifest=MATCH package_version=MATCH git_tag=MATCH github_release=MATCH asset_hash=MATCH'
    Assert-Scenario ($snapBeforeR1 -eq $snapAfterR1) '-Release modified files in the project tree'
    Report-Scenario 'R1 clean release -> MATCH, exit 0, read-only'

    # W14 (#902): WARN is advisory in normal, -Strict, and -Release (a healthy
    # release fixture), passes through -Json, and never modifies STATE.md.
    Begin-Scenario
    $fxW14 = New-ReleaseKit 'w14'
    Add-StateGuard $fxW14.Root 'state-guard: lines=500 tokens=6000 commits=25'
    $stateW14 = Join-Path $fxW14.Root 'docs/STATE.md'
    Pad-StateToLines $stateW14 450
    $hashBeforeW14 = (Get-FileHash -LiteralPath $stateW14 -Algorithm SHA256).Hash
    Invoke-Doctor -Root $fxW14.Root
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    $hashAfterW14 = (Get-FileHash -LiteralPath $stateW14 -Algorithm SHA256).Hash
    Assert-Scenario ($hashBeforeW14 -eq $hashAfterW14) 'normal run modified docs/STATE.md'
    Invoke-Doctor -Root $fxW14.Root -ExtraArgs @('-Strict')
    Want-Status 0
    Want-Contains "state-freshness`tWARN(near guard)"
    $hashAfterW14 = (Get-FileHash -LiteralPath $stateW14 -Algorithm SHA256).Hash
    Assert-Scenario ($hashBeforeW14 -eq $hashAfterW14) '-Strict run modified docs/STATE.md'
    Invoke-Doctor -Root $fxW14.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxW14.GhMock }
    Want-Status 0
    Want-Contains "release-consistency`tMATCH`t"
    Want-Contains "state-freshness`tWARN(near guard)"
    $hashAfterW14 = (Get-FileHash -LiteralPath $stateW14 -Algorithm SHA256).Hash
    Assert-Scenario ($hashBeforeW14 -eq $hashAfterW14) '-Release run modified docs/STATE.md'
    Invoke-Doctor -Root $fxW14.Root -ExtraArgs @('-Json')
    Want-Status 0
    $parsedW14 = $null
    try { $parsedW14 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedW14 = $null }
    $rowW14 = if ($null -ne $parsedW14) { @($parsedW14.checks | Where-Object { $_.scope -eq 'state-freshness' }) } else { @() }
    Assert-Scenario ($rowW14.Count -eq 1 -and $rowW14[0].status -eq 'WARN(near guard)') '-Json did not carry exact state-freshness status WARN(near guard)'
    $hashAfterW14 = (Get-FileHash -LiteralPath $stateW14 -Algorithm SHA256).Hash
    Assert-Scenario ($hashBeforeW14 -eq $hashAfterW14) '-Json run modified docs/STATE.md'
    Report-Scenario 'W14 WARN advisory in normal/strict/release/json, read-only SHA-256'

    # R2: clean release with -Release -Json -> valid JSON matching exact schema
    Begin-Scenario
    $fxR2 = New-ReleaseKit 'r2'
    Invoke-Doctor -Root $fxR2.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR2.GhMock }
    Want-Status 0
    $parsedR2 = $null
    try { $parsedR2 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR2 = $null }
    Assert-Scenario ($null -ne $parsedR2) 'stdout is not valid JSON'
    if ($null -ne $parsedR2) {
        Assert-Scenario ($parsedR2.schema_version -eq '1') "expected schema_version=1, got $($parsedR2.schema_version)"
        Assert-Scenario ($parsedR2.mode -eq 'release') "expected mode=release, got $($parsedR2.mode)"
        Assert-Scenario ($parsedR2.exit_code -eq 0) "expected exit_code=0, got $($parsedR2.exit_code)"
        Assert-Scenario ($parsedR2.ok -eq $true) "expected ok=true, got $($parsedR2.ok)"
        Assert-Scenario ($parsedR2.release.verdict -eq 'MATCH') "expected verdict=MATCH, got $($parsedR2.release.verdict)"
        Assert-Scenario ($parsedR2.release.manifest_path -eq 'docs/releases/1.2.3.json') "unexpected manifest_path: $($parsedR2.release.manifest_path)"
        Assert-Scenario ($parsedR2.release.surfaces.manifest.status -eq 'MATCH') 'manifest surface not MATCH'
        Assert-Scenario ($parsedR2.release.surfaces.package_version.status -eq 'MATCH') 'package_version surface not MATCH'
        Assert-Scenario ($parsedR2.release.surfaces.git_tag.status -eq 'MATCH') 'git_tag surface not MATCH'
        Assert-Scenario ($parsedR2.release.surfaces.github_release.status -eq 'MATCH') 'github_release surface not MATCH'
        Assert-Scenario ($parsedR2.release.surfaces.asset_hash.status -eq 'MATCH') 'asset_hash surface not MATCH'
        $r2SurfaceNames = @($parsedR2.release.surfaces.PSObject.Properties.Name)
        Assert-Scenario (-not ($r2SurfaceNames -contains 'waivers')) 'no-waiver manifest must keep the five-surface JSON shape'
        Assert-Scenario ($parsedR2.release.edge_cases.branch_freshness -eq 'OK') "expected branch_freshness=OK, got $($parsedR2.release.edge_cases.branch_freshness)"
        Assert-Scenario ($parsedR2.release.edge_cases.courier_install -eq $false) 'expected courier_install=false'
    }
    Report-Scenario 'R2 clean release -Release -Json -> valid schema, MATCH'

    # R3: stale README / STATE.md / release note status owners -> STALE, exit 1
    Begin-Scenario
    $fxR3 = New-ReleaseKit 'r3'
    $readmePathR3 = Join-Path $fxR3.Root 'README.md'
    $readmeOrigR3 = Get-Content -LiteralPath $readmePathR3 -Raw
    [IO.File]::WriteAllText($readmePathR3, $readmeOrigR3.Replace('version: 1.2.3', 'version: 1.2.2'), $utf8)
    Invoke-Doctor -Root $fxR3.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR3.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'manifest=STALE'
    [IO.File]::WriteAllText($readmePathR3, $readmeOrigR3, $utf8)

    $statePathR3 = Join-Path $fxR3.Root 'docs/STATE.md'
    $stateOrigR3 = Get-Content -LiteralPath $statePathR3 -Raw
    [IO.File]::WriteAllText($statePathR3, $stateOrigR3.Replace('status: published', 'status: candidate'), $utf8)
    Invoke-Doctor -Root $fxR3.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR3.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'manifest=STALE'
    [IO.File]::WriteAllText($statePathR3, $stateOrigR3, $utf8)

    $notePathR3 = Join-Path $fxR3.Root 'docs/releases/v1.2.3.md'
    $noteOrigR3 = Get-Content -LiteralPath $notePathR3 -Raw
    [IO.File]::WriteAllText($notePathR3, $noteOrigR3.Replace('tag: v1.2.3', 'tag: v1.2.0'), $utf8)
    Invoke-Doctor -Root $fxR3.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR3.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'manifest=STALE'
    Report-Scenario 'R3 stale README / STATE.md / release note -> STALE, exit 1'

    # R4: package version mismatch -> STALE, exit 1
    Begin-Scenario
    $fxR4 = New-ReleaseKit 'r4'
    [IO.File]::WriteAllText((Join-Path $fxR4.Root 'package.json'), "{`"name`":`"fixture-app`",`"version`":`"1.2.4`"}`n", $utf8)
    Invoke-Doctor -Root $fxR4.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR4.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'package_version=STALE'
    Report-Scenario 'R4 package version mismatch -> STALE, exit 1'

    # R5: latest local git tag mismatch -> STALE, exit 1
    Begin-Scenario
    $fxR5 = New-ReleaseKit 'r5'
    Invoke-SetupGit $fxR5.Root @('tag', 'v1.2.4', 'HEAD')
    Invoke-Doctor -Root $fxR5.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR5.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'git_tag=STALE'
    Report-Scenario 'R5 latest git tag mismatch -> STALE, exit 1'

    # R6: asset hash mismatch -> STALE, exit 1
    Begin-Scenario
    $fxR6 = New-ReleaseKit 'r6'
    $badShaR6 = '0000000000000000000000000000000000000000000000000000000000000000'
    $ghBadHash = New-MockGhScript -Name 'gh-r6-bad' -Body (@{
        tag_name         = 'v1.2.3'
        target_commitish = $fxR6.CommitSha
        assets           = @(@{
            name   = 'fixture-1.2.3.tar.gz'
            digest = "sha256:$badShaR6"
            size   = $fxR6.AssetSize
        })
    } | ConvertTo-Json -Depth 5 -Compress) -ExitCode 0 -RefBody (@{
        ref    = 'refs/tags/v1.2.3'
        object = @{
            type = 'commit'
            sha  = $fxR6.CommitSha
        }
    } | ConvertTo-Json -Depth 5 -Compress)
    Invoke-Doctor -Root $fxR6.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghBadHash }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'asset_hash=STALE'
    Report-Scenario 'R6 asset hash mismatch -> STALE, exit 1'

    # R7: offline / unavailable gh -> exit 1 (never green). PK_DOCTOR_OFFLINE=1
    # now reports the GitHub surface as SKIP(network) and forces INCOMPLETE.
    Begin-Scenario
    $fxR7 = New-ReleaseKit 'r7'
    Invoke-Doctor -Root $fxR7.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_OFFLINE = '1'; PK_DOCTOR_GH_CMD = $fxR7.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tINCOMPLETE`t"
    Want-Contains 'github_release=SKIP(network)'
    Want-Contains 'offline=1'

    $ghFailR7 = New-MockGhScript -Name 'gh-r7-fail' -Body '' -ExitCode 1 -StderrMsg 'error connecting to api.github.com: network unreachable'
    Invoke-Doctor -Root $fxR7.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghFailR7 }
    Want-Status 1
    $parsedR7 = $null
    try { $parsedR7 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR7 = $null }
    Assert-Scenario ($null -ne $parsedR7 -and $parsedR7.release.verdict -eq 'UNAVAILABLE' -and $parsedR7.ok -eq $false) 'failing gh did not emit JSON verdict UNAVAILABLE'
    Report-Scenario 'R7 offline / unavailable gh -> UNAVAILABLE, exit 1'

    # R8: no configured upstream with remote default branch -> fallback OK / STALE
    Begin-Scenario
    $fxR8 = New-ReleaseKit 'r8' -NoUpstream
    Invoke-Doctor -Root $fxR8.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR8.GhMock }
    Want-Status 0
    Want-Contains "branch-freshness`tOK`t"
    Want-Contains 'remote default fallback'

    # Now advance origin/main by 1 commit so branch is behind remote default
    Invoke-SetupGit $fxR8.Root @('checkout', '-qb', 'remote-adv')
    [IO.File]::WriteAllText((Join-Path $fxR8.Root 'REMOTE.md'), "ahead on remote`n", $utf8)
    Invoke-SetupGit $fxR8.Root @('add', 'REMOTE.md')
    Invoke-SetupGit $fxR8.Root @('commit', '-qm', 'remote advance')
    $advShaR8 = ((& git -C $fxR8.Root rev-parse HEAD | Out-String)).Trim()
    Invoke-SetupGit $fxR8.Root @('checkout', '-q', 'main')
    Invoke-SetupGit $fxR8.Root @('update-ref', 'refs/remotes/origin/main', $advShaR8)
    Invoke-Doctor -Root $fxR8.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR8.GhMock }
    Want-Status 1
    Want-Contains "branch-freshness`tSTALE(+1)`t"
    Want-Contains 'remote default fallback'
    Report-Scenario 'R8 no-upstream remote default fallback -> OK when level, STALE(+1) when behind'

    # R9: no configured upstream AND no remote default branch -> INCOMPLETE(no-upstream), exit 1
    Begin-Scenario
    $fxR9 = New-ReleaseKit 'r9' -NoUpstream -NoRemoteDefault
    Invoke-Doctor -Root $fxR9.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR9.GhMock }
    Want-Status 1
    Want-Contains "branch-freshness`tINCOMPLETE(no-upstream)`t"
    Want-Contains 'git branch --set-upstream-to='
    Report-Scenario 'R9 no-upstream and no remote default -> INCOMPLETE(no-upstream), exit 1'

    # R10: courier install (not-a-git-install) under -Release
    Begin-Scenario
    $fxR10 = New-ReleaseKit 'r10'
    Remove-Item -LiteralPath (Join-Path $fxR10.Root '.promptkit/.git') -Recurse -Force
    # #901: a courier install carries engine.json; write the valid record so
    # the engine-identity row does not fail this manifest-hash scenario closed.
    $recR10 = "{`n  `"version`": `"1.2.3`",`n  `"channel`": `"courier`",`n  `"release_tag`": `"v1.2.3`",`n  `"tarball_sha256`": `"$('a' * 64)`",`n  `"installed_at`": `"2026-12-10T00:00:00.000Z`"`n}`n"
    [IO.File]::WriteAllText((Join-Path $fxR10.Root '.promptkit/engine.json'), $recR10, $utf8)
    Invoke-Doctor -Root $fxR10.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR10.GhMock }
    Want-Status 0
    Want-Contains "version`tSKIP(not-a-git-install: manifest-hash-verified)`t"

    # Remove local asset so courier install cannot verify manifest hash -> PARTIAL(not-a-git-install), exit 1
    Remove-Item -LiteralPath (Join-Path $fxR10.Root $fxR10.AssetRel) -Force
    Invoke-Doctor -Root $fxR10.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR10.GhMock }
    Want-Status 1
    Want-Contains "version`tPARTIAL(not-a-git-install)`t"
    Report-Scenario 'R10 courier install under -Release -> manifest-hash-verified or PARTIAL fail-closed'

    # R11: missing manifest & missing JSON parser -> INCOMPLETE, exit 1
    Begin-Scenario
    $fxR11 = New-ReleaseKit 'r11'
    Remove-Item -LiteralPath (Join-Path $fxR11.Root 'docs/releases/1.2.3.json') -Force
    Invoke-Doctor -Root $fxR11.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR11.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tINCOMPLETE`t"
    Want-Contains 'manifest=INCOMPLETE'

    $fxR11b = New-ReleaseKit 'r11b'
    Invoke-Doctor -Root $fxR11b.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR11b.GhMock; PK_DOCTOR_JSON_PARSER = 'none' }
    Want-Status 1
    Want-Contains "release-consistency`tINCOMPLETE`t"
    Want-Contains 'JSON parser unavailable'
    Report-Scenario 'R11 missing manifest & missing JSON parser -> INCOMPLETE, exit 1'

    # R12: #885 fail-closed PARTIAL on docs-drift preserved under -Release
    Begin-Scenario
    $fxR12 = New-ReleaseKit 'r12'
    $statePathR12 = Join-Path $fxR12.Root 'docs/STATE.md'
    $stateTextR12 = (Get-Content -LiteralPath $statePathR12 -Raw).Replace('- **Start Time**: `2026-01-01T00:00:00Z`', '- **Start Time**: `[TBD]`')
    [IO.File]::WriteAllText($statePathR12, $stateTextR12, $utf8)
    Invoke-Doctor -Root $fxR12.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR12.GhMock }
    Want-Status 1
    Want-Contains "docs-drift`tPARTIAL(9/10)`t"
    Want-Contains "release-consistency`tMATCH`t"
    Report-Scenario 'R12 #885 PARTIAL on docs-drift still fails closed under -Release'

    # R13: -Fix combined with -Release -> exit 2 (TSV and -Json)
    Begin-Scenario
    $fxR13 = New-ReleaseKit 'r13'
    Invoke-Doctor -Root $fxR13.Root -ExtraArgs @('-Fix', '-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR13.GhMock }
    Want-Status 2
    Want-Contains "prereq`tINCOMPLETE`t--fix cannot be combined with --release"
    Invoke-Doctor -Root $fxR13.Root -ExtraArgs @('-Fix', '-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR13.GhMock }
    Want-Status 2
    $parsedR13 = $null
    try { $parsedR13 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR13 = $null }
    Assert-Scenario ($null -ne $parsedR13 -and $parsedR13.exit_code -eq 2 -and $parsedR13.ok -eq $false) '-Fix -Release -Json did not emit exit_code=2'
    Report-Scenario 'R13 -Fix combined with -Release -> exit 2'

    # R14: annotated GitHub tag dereference (git/ref/tags/<tag> -> git/tags/<sha> -> commit) -> MATCH, exit 0; >5 hops -> INCOMPLETE
    Begin-Scenario
    $fxR14 = New-ReleaseKit 'r14'
    $tagSha1R14 = '1111111111111111111111111111111111111111'
    $tagSha2R14 = '2222222222222222222222222222222222222222'
    $ghRelR14 = (@{
        tag_name         = 'v1.2.3'
        target_commitish = 'main'
        assets           = @(@{
            name   = 'fixture-1.2.3.tar.gz'
            digest = "sha256:$($fxR14.AssetSha)"
            size   = $fxR14.AssetSize
        })
    } | ConvertTo-Json -Depth 5 -Compress)
    $ghRefR14 = (@{
        ref    = 'refs/tags/v1.2.3'
        object = @{ type = 'tag'; sha = $tagSha1R14 }
    } | ConvertTo-Json -Depth 5 -Compress)
    $ghAnnotatedMockR14 = New-MockGhScript -Name 'gh-r14-annot' -Body $ghRelR14 -RefBody $ghRefR14 -TagObjects @{
        $tagSha1R14 = @{ Body = (@{ object = @{ type = 'tag'; sha = $tagSha2R14 } } | ConvertTo-Json -Depth 4 -Compress); ExitCode = 0 }
        $tagSha2R14 = @{ Body = (@{ object = @{ type = 'commit'; sha = $fxR14.CommitSha } } | ConvertTo-Json -Depth 4 -Compress); ExitCode = 0 }
    }
    Invoke-Doctor -Root $fxR14.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghAnnotatedMockR14 }
    Want-Status 0
    $parsedR14 = $null
    try { $parsedR14 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR14 = $null }
    Assert-Scenario ($null -ne $parsedR14 -and $parsedR14.release.verdict -eq 'MATCH' -and $parsedR14.release.surfaces.github_release.status -eq 'MATCH' -and $parsedR14.release.surfaces.github_release.actual -eq "v1.2.3@$($fxR14.CommitSha)") 'annotated tag dereference did not resolve to MATCH'

    # Bounded dereference (>5 hops) -> INCOMPLETE, exit 1
    $tagLoopObjsR14 = @{}
    for ($i = 1; $i -le 6; $i++) {
        $curSha = ("$i" * 40)
        $nextSha = ("$($i + 1)" * 40)
        $tagLoopObjsR14[$curSha] = @{ Body = (@{ object = @{ type = 'tag'; sha = $nextSha } } | ConvertTo-Json -Depth 4 -Compress); ExitCode = 0 }
    }
    $ghLoopMockR14 = New-MockGhScript -Name 'gh-r14-loop' -Body $ghRelR14 -RefBody $ghRefR14 -TagObjects $tagLoopObjsR14
    Invoke-Doctor -Root $fxR14.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghLoopMockR14 }
    Want-Status 1
    Want-Contains 'github_release=INCOMPLETE'
    Report-Scenario 'R14 annotated tag dereference -> MATCH, >5 hops -> INCOMPLETE'

    # R15: remote tag ref commit mismatch (local tag + releases/latest tag_name match, target_commitish="main", remote tag points elsewhere) -> STALE, exit 1
    Begin-Scenario
    $fxR15 = New-ReleaseKit 'r15'
    $wrongCommitR15 = 'abcdef0123456789abcdef0123456789abcdef01'
    $ghRelR15 = (@{
        tag_name         = 'v1.2.3'
        target_commitish = 'main'
        assets           = @(@{
            name   = 'fixture-1.2.3.tar.gz'
            digest = "sha256:$($fxR15.AssetSha)"
            size   = $fxR15.AssetSize
        })
    } | ConvertTo-Json -Depth 5 -Compress)
    $ghWrongRefR15 = (@{
        ref    = 'refs/tags/v1.2.3'
        object = @{ type = 'commit'; sha = $wrongCommitR15 }
    } | ConvertTo-Json -Depth 5 -Compress)
    $ghStaleMockR15 = New-MockGhScript -Name 'gh-r15-stale' -Body $ghRelR15 -RefBody $ghWrongRefR15
    Invoke-Doctor -Root $fxR15.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghStaleMockR15 }
    Want-Status 1
    $parsedR15 = $null
    try { $parsedR15 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR15 = $null }
    Assert-Scenario ($null -ne $parsedR15 -and $parsedR15.release.verdict -eq 'STALE' -and $parsedR15.release.surfaces.github_release.status -eq 'STALE' -and $parsedR15.release.surfaces.github_release.expected -eq "v1.2.3@$($fxR15.CommitSha)" -and $parsedR15.release.surfaces.github_release.actual -eq "v1.2.3@$wrongCommitR15") 'remote tag commit mismatch did not emit STALE with expected/actual SHAs'

    # Tag ref 404 -> INCOMPLETE; tag ref network error -> UNAVAILABLE
    $ghRef404R15 = New-MockGhScript -Name 'gh-r15-404' -Body $ghRelR15 -RefExitCode 1 -RefStderr 'gh: Not Found (HTTP 404)'
    Invoke-Doctor -Root $fxR15.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghRef404R15 }
    Want-Status 1
    Want-Contains 'github_release=INCOMPLETE'

    $ghRefNetR15 = New-MockGhScript -Name 'gh-r15-net' -Body $ghRelR15 -RefExitCode 1 -RefStderr 'error connecting to api.github.com: network unreachable'
    Invoke-Doctor -Root $fxR15.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $ghRefNetR15 }
    Want-Status 1
    Want-Contains 'github_release=UNAVAILABLE'
    Report-Scenario 'R15 remote tag commit mismatch -> STALE; 404 -> INCOMPLETE; network err -> UNAVAILABLE'

    # R16: courier install with NO Engine stamp in -Release -Json -> courier_install: true, fail-closed exit 1
    Begin-Scenario
    $fxR16 = New-ReleaseKit 'r16'
    Remove-Item -LiteralPath (Join-Path $fxR16.Root '.promptkit/.git') -Recurse -Force
    foreach ($rel in $hostRels) {
        $hp = Join-Path $fxR16.Root $rel
        if (Test-Path -LiteralPath $hp -PathType Leaf) {
            [IO.File]::WriteAllText($hp, "<!-- PROMPTKIT_START -->`n## PromptKit OS`nLite - 6 workflows`n<!-- PROMPTKIT_END -->`n", $utf8)
        }
    }
    Invoke-Doctor -Root $fxR16.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR16.GhMock }
    Want-Status 1
    $parsedR16 = $null
    try { $parsedR16 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR16 = $null }
    Assert-Scenario ($null -ne $parsedR16) 'R16 output is not valid JSON'
    if ($null -ne $parsedR16) {
        Assert-Scenario ($parsedR16.ok -eq $false -and $parsedR16.exit_code -eq 1) 'R16 expected ok=false, exit_code=1'
        Assert-Scenario ($parsedR16.release.edge_cases.courier_install -eq $true) 'R16 expected courier_install=true when Engine stamp is missing'
        $verRowR16 = @($parsedR16.checks | Where-Object { $_.scope -eq 'version' }) | Select-Object -First 1
        Assert-Scenario ($null -ne $verRowR16 -and $verRowR16.status -eq 'PARTIAL(not-a-git-install)') "R16 expected version PARTIAL(not-a-git-install), got $($verRowR16.status)"
    }
    Invoke-Doctor -Root $fxR16.Root
    Want-Status 1
    Want-Contains "version`tSKIP(no engine stamp)`t"
    Report-Scenario 'R16 courier install with missing Engine stamp -> courier_install: true, fail-closed exit 1 in -Release'

    # R17: VERSION file leading-v normalization (v1.2.3 -> MATCH, v9.9.9 -> STALE)
    Begin-Scenario
    $fxR17 = New-ReleaseKit 'r17'
    Remove-Item -LiteralPath (Join-Path $fxR17.Root 'package.json') -Force
    [IO.File]::WriteAllText((Join-Path $fxR17.Root 'VERSION'), "v1.2.3`n", $utf8)
    Invoke-Doctor -Root $fxR17.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR17.GhMock }
    Want-Status 0
    $parsedR17a = $null
    try { $parsedR17a = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR17a = $null }
    Assert-Scenario ($null -ne $parsedR17a -and $parsedR17a.release.surfaces.package_version.status -eq 'MATCH' -and $parsedR17a.release.surfaces.package_version.actual -eq '1.2.3') 'VERSION v1.2.3 did not normalize to 1.2.3 MATCH'

    [IO.File]::WriteAllText((Join-Path $fxR17.Root 'VERSION'), "v9.9.9`n", $utf8)
    Invoke-Doctor -Root $fxR17.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR17.GhMock }
    Want-Status 1
    $parsedR17b = $null
    try { $parsedR17b = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR17b = $null }
    Assert-Scenario ($null -ne $parsedR17b -and $parsedR17b.release.surfaces.package_version.status -eq 'STALE' -and $parsedR17b.release.surfaces.package_version.actual -eq '9.9.9') 'VERSION v9.9.9 did not report STALE 9.9.9'
    Report-Scenario 'R17 VERSION leading-v normalization -> v1.2.3 MATCH, v9.9.9 STALE'

    # R18 (#897): stale visible README Shipped line behind a fresh block -> STALE naming README + old value.
    Begin-Scenario
    $fxR18 = New-ReleaseKit 'r18'
    [IO.File]::AppendAllText((Join-Path $fxR18.Root 'README.md'), "`nShipped: 1.2.2`n", $utf8)
    Invoke-Doctor -Root $fxR18.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR18.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'manifest=STALE'
    Want-Contains 'README.md'
    Want-Contains '1.2.2'
    Report-Scenario 'R18 stale visible README Shipped line behind a fresh block -> STALE naming README + old value'

    # R19 (#897): mandatory README.md omitted from status_owners -> STALE with OWNER_MISSING.
    Begin-Scenario
    $fxR19 = New-ReleaseKit 'r19'
    $manifestR19 = Join-Path $fxR19.Root 'docs/releases/1.2.3.json'
    $manifestTextR19 = [System.IO.File]::ReadAllText($manifestR19)
    $manifestTextR19 = [regex]::Replace($manifestTextR19, '(?m)^\s*"README\.md",\r?$', '')
    [IO.File]::WriteAllText($manifestR19, $manifestTextR19, $utf8)
    Invoke-Doctor -Root $fxR19.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR19.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'OWNER_MISSING|README.md'
    Report-Scenario 'R19 mandatory README omitted from status_owners -> STALE with OWNER_MISSING'

    # R21 (#898): a waived gate is a distinct WAIVED signal, never a pass.
    Begin-Scenario
    $fxR20 = New-ReleaseKit 'r20'
    $manifestR20 = Join-Path $fxR20.Root 'docs/releases/1.2.3.json'
    $manifestObjR20 = [ordered]@{
        schema_version        = '2'
        repository            = 'example/fixture'
        version               = '1.2.3'
        tag                   = 'v1.2.3'
        commit_sha            = $fxR20.CommitSha
        status                = 'published'
        created_at            = '2026-01-01T00:00:00Z'
        approved_at           = '2026-01-01T01:00:00Z'
        approval_recorded_at  = '2026-01-01T01:00:00Z'
        tagged_at             = '2026-01-01T02:00:00Z'
        source_published_at   = '2026-01-01T03:00:00Z'
        published_at          = '2026-01-01T03:00:00Z'
        approval_ref          = '#100'
        ci_run_url            = 'https://github.com/example/fixture/actions/runs/1'
        source_url            = 'https://github.com/example/fixture/releases/tag/v1.2.3'
        mirror_url            = ''
        asset_path            = $fxR20.AssetRel
        asset_size_bytes      = $fxR20.AssetSize
        asset_sha256          = $fxR20.AssetSha
        waivers               = @([ordered]@{
                gate         = 'W1'
                status       = 'waived'
                reason       = 'signed-in Firefox benchmark blocked at sign-in'
                approved_by  = 'owner'
                approved_at  = '2026-01-01T01:00:00Z'
                defer_to     = '1.2.4'
                evidence_ref = 'docs/releases/1.2.3-publication-plan.md#gate-1'
            })
        status_owners         = @('README.md', 'docs/STATE.md', 'docs/releases/v1.2.3.md')
    }
    [IO.File]::WriteAllText($manifestR20, (($manifestObjR20 | ConvertTo-Json -Depth 8) + "`n"), $utf8)
    Invoke-Doctor -Root $fxR20.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR20.GhMock }
    Want-Status 0
    Want-Contains "release-consistency`tMATCH`t"
    Want-Contains "release-waivers`tWAIVED`t"
    Want-Contains 'waived=1'
    Assert-Scenario (-not ($script:OUT -match '(?i)all gates passed')) 'doctor claimed all gates passed despite a waiver'

    Invoke-Doctor -Root $fxR20.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR20.GhMock }
    Want-Status 0
    $parsedR20 = $null
    try { $parsedR20 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR20 = $null }
    Assert-Scenario ($null -ne $parsedR20) 'R20 stdout is not valid JSON'
    if ($null -ne $parsedR20) {
        Assert-Scenario ($parsedR20.release.verdict -eq 'MATCH') "expected verdict=MATCH, got $($parsedR20.release.verdict)"
        Assert-Scenario ($parsedR20.release.surfaces.waivers.status -eq 'WAIVED') "expected waivers=WAIVED, got $($parsedR20.release.surfaces.waivers.status)"
        Assert-Scenario ($parsedR20.release.surfaces.waivers.expected -eq 'W1') "expected waived gate W1, got $($parsedR20.release.surfaces.waivers.expected)"
        Assert-Scenario ($parsedR20.release.surfaces.waivers.detail -match 'waived=1') 'waiver detail missing waived=1'
        Assert-Scenario (-not (($script:OUT) -match '(?i)all gates passed')) 'JSON claimed all gates passed despite a waiver'
    }
    # R21b: a non-waived entry is invalid evidence and must not be advertised
    # as WAIVED by the doctor.
    $manifestObjR20['waivers'][0]['status'] = 'passed'
    [IO.File]::WriteAllText($manifestR20, (($manifestObjR20 | ConvertTo-Json -Depth 8) + "`n"), $utf8)
    Invoke-Doctor -Root $fxR20.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR20.GhMock }
    Want-Status 1
    Want-NotContains "release-waivers`tWAIVED`t"
    Report-Scenario 'R21 waived gate -> distinct WAIVED row, never a pass'

    # R20 (#897): registered CHECKLIST with stale visible line -> STALE; historical note + STATE-ARCHIVE stay MATCH.
    Begin-Scenario
    $fxR20 = New-ReleaseKit 'r20'
    $blockR20 = Write-ReleaseStatusBlock -Version '1.2.3' -Tag 'v1.2.3' -Commit $fxR20.CommitSha -Status 'published' -AssetSize $fxR20.AssetSize -AssetSha $fxR20.AssetSha
    [IO.File]::WriteAllText((Join-Path $fxR20.Root 'CHECKLIST.md'), "# Checklist`n`n$blockR20`nStatus: SHIPPED 1.2.2`n", $utf8)
    $manifestR20 = Join-Path $fxR20.Root 'docs/releases/1.2.3.json'
    $parsedManifestR20 = [System.IO.File]::ReadAllText($manifestR20) | ConvertFrom-Json
    $parsedManifestR20.status_owners += @('CHECKLIST.md')
    [IO.File]::WriteAllText($manifestR20, ($parsedManifestR20 | ConvertTo-Json -Depth 5) + "`n", $utf8)
    Invoke-Doctor -Root $fxR20.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR20.GhMock }
    Want-Status 1
    Want-Contains "release-consistency`tSTALE`t"
    Want-Contains 'CHECKLIST.md'
    Report-Scenario 'R20 stale CHECKLIST visible line -> STALE naming CHECKLIST'

    Begin-Scenario
    $fxR20b = New-ReleaseKit 'r20b'
    [IO.File]::WriteAllText((Join-Path $fxR20b.Root 'docs/releases/1.2.2.md'), "# Release 1.2.2`n`nCurrent release: 1.2.2`nShipped: 1.2.2`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fxR20b.Root 'docs/STATE-ARCHIVE.md'), "# Archive`n`nStatus: PUBLISHED 1.2.2`n", $utf8)
    Invoke-Doctor -Root $fxR20b.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR20b.GhMock }
    Want-Status 0
    Want-Contains "release-consistency`tMATCH`t"
    Report-Scenario 'R20b historical note + STATE-ARCHIVE with old text stay MATCH'

    # R22 (#899): -Release -Offline runs local surfaces without gh, reports
    # github_release SKIP(network), and exits 1; the env switch is equivalent.
    function Invoke-DoctorBothStreams {
        param([string]$Root, [string[]]$ExtraArgs = @(), [hashtable]$EnvOverrides = @{})
        $Checker = Join-Path $Root '.promptkit/scripts/check-doctor.ps1'
        if (-not (Test-Path -LiteralPath $Checker -PathType Leaf)) { $Checker = $script:SrcChecker }
        $saved = @{}
        foreach ($key in $EnvOverrides.Keys) {
            $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
            [Environment]::SetEnvironmentVariable($key, [string]$EnvOverrides[$key], 'Process')
        }
        try {
            $raw = @(& $pwshExe -NoProfile -File $Checker -KitRoot $Root @ExtraArgs 2>&1)
            $script:STATUS = $LASTEXITCODE
            $script:OUT = (($raw | ForEach-Object { $_.ToString() }) -join "`n")
        } finally {
            foreach ($key in $saved.Keys) {
                [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process')
            }
        }
    }

    Begin-Scenario
    $fxR22 = New-ReleaseKit 'r22'
    $logR22 = Join-Path $tmp 'r22-gh.log'
    [IO.File]::WriteAllText($logR22, '', $utf8)
    Invoke-DoctorBothStreams -Root $fxR22.Root -ExtraArgs @('-Release', '-Offline') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR22.GhMock; GH_CALL_LOG = $logR22 }
    Want-Status 1
    Want-Contains "release-consistency`tINCOMPLETE`t"
    Want-Contains 'github_release=SKIP(network)'
    Want-Contains 'offline=1'
    Assert-Scenario ($script:OUT -match 'stage release-local: match \([0-9]+ms\)') 'offline release-local stage line missing'
    Assert-Scenario ($script:OUT -match 'stage release-tag: match \([0-9]+ms\)') 'offline release-tag stage line missing'
    Assert-Scenario ($script:OUT -match 'stage release-github: skipped \([0-9]+ms\)') 'offline release-github stage line missing'
    Assert-Scenario ($script:OUT -match 'stage release-assets: match \([0-9]+ms\)') 'offline release-assets stage line missing'
    Assert-Scenario ((Get-Item -LiteralPath $logR22).Length -eq 0) '-Release -Offline invoked gh'

    Invoke-Doctor -Root $fxR22.Root -ExtraArgs @('-Release', '-Offline', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR22.GhMock }
    Want-Status 1
    $parsedR22 = $null
    try { $parsedR22 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR22 = $null }
    Assert-Scenario ($null -ne $parsedR22) 'offline -Json stdout is not valid JSON'
    if ($null -ne $parsedR22) {
        Assert-Scenario ($parsedR22.exit_code -eq 1 -and $parsedR22.ok -eq $false) 'offline -Json must be ok=false, exit_code=1'
        Assert-Scenario ($parsedR22.release.offline -eq $true) "offline JSON missing offline=true: $($parsedR22.release | ConvertTo-Json -Depth 4 -Compress)"
        Assert-Scenario ($parsedR22.release.verdict -eq 'INCOMPLETE') "offline verdict must be INCOMPLETE, got $($parsedR22.release.verdict)"
        Assert-Scenario ($parsedR22.release.gh.status -eq 'SKIP(network)') 'offline JSON gh.status must be SKIP(network)'
        Assert-Scenario ($parsedR22.release.gh.calls -eq 0) 'offline JSON gh.calls must be 0'
        Assert-Scenario (@($parsedR22.release.stages).Count -eq 4) 'offline JSON must carry four stages'
        $offlineStages = @($parsedR22.release.stages | ForEach-Object { $_.status })
        Assert-Scenario (($offlineStages -join ',') -eq 'match,match,skipped,match') "unexpected offline stage statuses: $($offlineStages -join ',')"
    }

    [IO.File]::WriteAllText($logR22, '', $utf8)
    Invoke-Doctor -Root $fxR22.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_OFFLINE = '1'; PK_DOCTOR_GH_CMD = $fxR22.GhMock; GH_CALL_LOG = $logR22 }
    Want-Status 1
    Want-Contains 'github_release=SKIP(network)'
    Want-Contains 'offline=1'
    Assert-Scenario ((Get-Item -LiteralPath $logR22).Length -eq 0) 'PK_DOCTOR_OFFLINE=1 invoked gh'

    # Alone, the env switch must leave normal health mode (and -Fix) intact.
    $fxR22c = New-HealthyKit 'r22-healthy' 'balanced'
    Invoke-Doctor -Root $fxR22c -ExtraArgs @() -EnvOverrides @{ PK_DOCTOR_OFFLINE = '1' }
    Want-Status 0
    Want-NotContains 'release-consistency'
    Invoke-Doctor -Root $fxR22c -ExtraArgs @('-Fix') -EnvOverrides @{ PK_DOCTOR_OFFLINE = '1' }
    Want-Status 0
    Want-NotContains "prereq`tINCOMPLETE"

    # Offline with no manifest must still name the network surface as skipped,
    # never as INCOMPLETE, so gh.status and the release-github stage agree.
    $fxR22b = New-Kit 'r22-nomanifest'
    Invoke-Doctor -Root $fxR22b -ExtraArgs @('-Offline', '-Json')
    Want-Status 1
    $parsedR22b = $null
    try { $parsedR22b = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR22b = $null }
    Assert-Scenario ($null -ne $parsedR22b) 'offline missing-manifest stdout is not valid JSON'
    if ($null -ne $parsedR22b) {
        Assert-Scenario ($parsedR22b.release.gh.status -eq 'SKIP(network)') "offline missing-manifest gh.status must be SKIP(network), got $($parsedR22b.release.gh.status)"
        Assert-Scenario (@($parsedR22b.release.stages)[2].status -eq 'skipped') 'offline missing-manifest release-github stage must be skipped'
        Assert-Scenario ($parsedR22b.release.offline -eq $true) 'offline missing-manifest JSON must carry offline=true'
    }
    Report-Scenario 'R22 -Release -Offline and env with -Release skip gh; env alone stays normal'

    # R23 (#899): human stage lines with elapsed ms precede the verdict; -Json
    # carries the same stages plus gh status and the call count; no duplicates.
    Begin-Scenario
    $fxR23 = New-ReleaseKit 'r23'
    $logR23 = Join-Path $tmp 'r23-gh.log'
    [IO.File]::WriteAllText($logR23, '', $utf8)
    Invoke-DoctorBothStreams -Root $fxR23.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR23.GhMock; GH_CALL_LOG = $logR23 }
    Want-Status 0
    foreach ($stageNameR23 in @('release-local', 'release-tag', 'release-github', 'release-assets')) {
        Assert-Scenario ($script:OUT -match "stage ${stageNameR23}: (match|stale|incomplete|unavailable|skipped) \([0-9]+ms\)") "missing or malformed stage line for $stageNameR23"
    }
    $linesR23 = @($script:OUT -split "`n")
    $lastStageR23 = -1
    $rowR23 = -1
    for ($i = 0; $i -lt $linesR23.Count; $i++) {
        if ($linesR23[$i] -match '^stage ') { $lastStageR23 = $i }
        if ($rowR23 -lt 0 -and $linesR23[$i] -match '^release-consistency') { $rowR23 = $i }
    }
    Assert-Scenario ($lastStageR23 -ge 0 -and $rowR23 -gt $lastStageR23) 'stage lines did not precede the release verdict'
    $callLinesR23 = @(Get-Content -LiteralPath $logR23 | Where-Object { $_ -ne '' })
    $dupesR23 = @($callLinesR23 | Group-Object | Where-Object { $_.Count -gt 1 })
    Assert-Scenario ($callLinesR23.Count -eq 2) "expected 2 gh calls, got $($callLinesR23.Count)"
    Assert-Scenario ($dupesR23.Count -eq 0) "duplicate gh endpoints fetched: $((@($dupesR23 | ForEach-Object { $_.Name })) -join ',')"

    Invoke-Doctor -Root $fxR23.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR23.GhMock }
    Want-Status 0
    $parsedR23 = $null
    try { $parsedR23 = $script:OUT | ConvertFrom-Json -ErrorAction Stop } catch { $parsedR23 = $null }
    Assert-Scenario ($null -ne $parsedR23) '-Release -Json stdout is not valid JSON'
    if ($null -ne $parsedR23) {
        Assert-Scenario ($parsedR23.release.offline -eq $false) 'online JSON must carry offline=false'
        Assert-Scenario ($parsedR23.release.gh.status -eq 'MATCH') 'online JSON gh.status must be MATCH'
        Assert-Scenario ($parsedR23.release.gh.calls -eq 2) "online JSON gh.calls must be 2, got $($parsedR23.release.gh.calls)"
        Assert-Scenario ($parsedR23.release.gh.timeout_seconds -ge 1) 'online JSON must carry a positive timeout_seconds'
        $stageNamesR23 = @($parsedR23.release.stages | ForEach-Object { $_.name })
        Assert-Scenario (($stageNamesR23 -join ',') -eq 'release-local,release-tag,release-github,release-assets') "unexpected stage names: $($stageNamesR23 -join ',')"
        $stageMsR23 = @($parsedR23.release.stages | ForEach-Object { $_.elapsed_ms })
        Assert-Scenario (@($stageMsR23 | Where-Object { $_ -lt 0 }).Count -eq 0) 'stage elapsed_ms must be non-negative'
    }
    Report-Scenario 'R23 stage lines, elapsed ms, gh status, and no duplicate gh calls'

    # R24 (#899): a gh call past PK_DOCTOR_GH_TIMEOUT is killed and fails closed
    # as a stage-specific UNAVAILABLE instead of hanging.
    Begin-Scenario
    $fxR24 = New-ReleaseKit 'r24'
    $slowGhR24 = New-MockGhScript -Name 'gh-r24-slow' -Body '{}' -SleepSeconds 10
    $swR24 = [Diagnostics.Stopwatch]::StartNew()
    Invoke-DoctorBothStreams -Root $fxR24.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $slowGhR24; PK_DOCTOR_GH_TIMEOUT = '1' }
    $swR24.Stop()
    Want-Status 1
    Want-Contains "release-consistency`tUNAVAILABLE`t"
    Want-Contains 'github_release=UNAVAILABLE'
    Want-Contains 'timed out after 1s'
    Want-Contains 'stage=release-github'
    Want-Contains 'stage release-github: unavailable'
    Assert-Scenario ($swR24.Elapsed.TotalSeconds -le 15) "bounded gh timeout took $($swR24.Elapsed.TotalSeconds)s (expected <= 15s)"
    Report-Scenario 'R24 slow gh killed at PK_DOCTOR_GH_TIMEOUT -> stage-specific UNAVAILABLE'

    # R25 (#899): malformed gh JSON fails closed as a stage-specific UNAVAILABLE.
    Begin-Scenario
    $fxR25 = New-ReleaseKit 'r25'
    $badGhR25 = New-MockGhScript -Name 'gh-r25-bad' -Body '{"tag_name": broken'
    Invoke-DoctorBothStreams -Root $fxR25.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $badGhR25 }
    Want-Status 1
    Want-Contains "release-consistency`tUNAVAILABLE`t"
    Want-Contains 'unparseable JSON'
    Want-Contains 'stage=release-github'
    Want-Contains 'stage release-github: unavailable'
    Report-Scenario 'R25 malformed gh JSON -> stage-specific UNAVAILABLE'
    }

    # R26 (#901): courier engine identity record (.promptkit/engine.json).
    # Option A contract: archive provenance only; extracted-file drift is
    # unmeasured; manifest-hash-verified stays a consumer-asset signal.
    if ($Shard -eq 0 -or $Shard -eq 4) {
    Begin-Scenario
    $fxR26 = New-ReleaseKit 'r26'

    # (a0) a git install emits no engine-identity row: the new row is scoped to
    # courier installs and must not change git-install output.
    Invoke-Doctor -Root $fxR26.Root
    Want-NotContains "engine-identity`t"

    Remove-Item -LiteralPath (Join-Path $fxR26.Root '.promptkit/.git') -Recurse -Force
    $goodShaR26 = 'a' * 64
    $recPathR26 = Join-Path $fxR26.Root '.promptkit/engine.json'
    $recJsonR26 = "{`n  `"version`": `"1.2.3`",`n  `"channel`": `"courier`",`n  `"release_tag`": `"v1.2.3`",`n  `"tarball_sha256`": `"$goodShaR26`",`n  `"installed_at`": `"2026-12-10T00:00:00.000Z`"`n}`n"

    # (a) valid identity in normal mode: OK naming exact version and hash.
    [IO.File]::WriteAllText($recPathR26, $recJsonR26, $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 0
    Want-Contains "engine-identity`tOK`t"
    Want-Contains 'version 1.2.3'
    Want-Contains "tarball_sha256 $goodShaR26"
    Want-Contains 'a tarball cannot carry its own hash'
    Want-Contains 'PK_DOCTOR_ENGINE_ID_EXPECTED_SHA'
    Want-Contains 'extracted-file drift inside .promptkit is unmeasured'
    Want-Contains "version`tSKIP(not-a-git-install)`t"

    # (b) valid identity under -Release with the consumer asset present:
    # manifest-hash-verified stays distinct from engine provenance.
    Invoke-Doctor -Root $fxR26.Root -ExtraArgs @('-Release') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR26.GhMock }
    Want-Status 0
    Want-Contains "engine-identity`tOK`t"
    Want-Contains "version`tSKIP(not-a-git-install: manifest-hash-verified)`t"
    Want-Contains 'engine archive provenance is reported separately in the engine-identity row'

    # (c) valid identity under -Json: the row detail carries the exact hash.
    Invoke-Doctor -Root $fxR26.Root -ExtraArgs @('-Release', '-Json') -EnvOverrides @{ PK_DOCTOR_GH_CMD = $fxR26.GhMock }
    Want-Status 0
    Want-Contains '"scope":"engine-identity"'
    Want-Contains $goodShaR26

    # (d) missing identity: MISSING, fail-closed exit 1.
    Remove-Item -LiteralPath $recPathR26 -Force
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tMISSING`t"
    Want-Contains 'archive provenance unmeasured'

    # (e) malformed identity (non-JSON): INCOMPLETE.
    [IO.File]::WriteAllText($recPathR26, "not json at all`n", $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tINCOMPLETE`t"
    Want-Contains 'archive provenance unverified'

    # (e2) malformed syntax with all five fields present: field extraction
    # alone cannot see a missing closing brace, so ConvertFrom-Json must still
    # make the row INCOMPLETE (the bash twin's awk gate does the same).
    [IO.File]::WriteAllText($recPathR26, $recJsonR26.TrimEnd().TrimEnd('}'), $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tINCOMPLETE`t"
    Want-Contains "tarball_sha256 '$goodShaR26'"

    # (e3) trailing garbage after a complete object: also INCOMPLETE, never OK.
    [IO.File]::WriteAllText($recPathR26, ($recJsonR26 + "garbage`n"), $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tINCOMPLETE`t"

    # (e4) trailing comma: ConvertFrom-Json alone would accept it; the strict
    # System.Text.Json parse and the bash awk gate both reject it.
    $recTrailingR26 = $recJsonR26.TrimEnd()
    [IO.File]::WriteAllText($recPathR26, ($recTrailingR26.Substring(0, $recTrailingR26.Length - 1) + ",`n}`n"), $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tINCOMPLETE`t"

    # (e5) a leading UTF-8 BOM is invalid in both twins.
    [IO.File]::WriteAllText($recPathR26, ("`u{FEFF}" + $recJsonR26), $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tINCOMPLETE`t"

    # (f) malformed identity (short digest): INCOMPLETE naming the bad digest.
    $recBadR26 = $recJsonR26.Replace($goodShaR26, 'abc123')
    [IO.File]::WriteAllText($recPathR26, $recBadR26, $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tINCOMPLETE`t"
    Want-Contains "tarball_sha256 'abc123'"

    # (g) tampered identity: record version disagrees with the host Engine
    # stamp (v1.2.3) -> DIVERGED naming actual record values.
    $recTamperR26 = $recJsonR26.Replace('"1.2.3"', '"9.9.9"').Replace('"v1.2.3"', '"v9.9.9"')
    [IO.File]::WriteAllText($recPathR26, $recTamperR26, $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tDIVERGED`t"
    Want-Contains 'version 9.9.9'
    Want-Contains "tarball_sha256 $goodShaR26"

    # (h) the reserved expected-sha pin disagrees with a valid record:
    # DIVERGED, so the documented cross-check path can never report OK.
    [IO.File]::WriteAllText($recPathR26, $recJsonR26, $utf8)
    Invoke-Doctor -Root $fxR26.Root -EnvOverrides @{ PK_DOCTOR_ENGINE_ID_EXPECTED_SHA = ('b' * 64) }
    Want-Status 1
    Want-Contains "engine-identity`tDIVERGED`t"

    # (i) engine VERSION cross-check: when .promptkit/VERSION exists, its
    # first token (optional leading v, optional trailing short sha) must agree
    # with engine.json.version, so a stale or hand-edited record cannot say OK.
    [IO.File]::WriteAllText($recPathR26, $recJsonR26, $utf8)
    $verFileR26 = Join-Path $fxR26.Root '.promptkit/VERSION'
    [IO.File]::WriteAllText($verFileR26, "v1.2.3 (deadbee)`n", $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 0
    Want-Contains "engine-identity`tOK`t"
    [IO.File]::WriteAllText($verFileR26, "v9.9.9 (deadbee)`n", $utf8)
    Invoke-Doctor -Root $fxR26.Root
    Want-Status 1
    Want-Contains "engine-identity`tDIVERGED`t"
    Remove-Item -LiteralPath $verFileR26 -Force
    Report-Scenario 'R26 courier engine.json identity -> OK valid (normal/release/json), MISSING, INCOMPLETE malformed, DIVERGED tampered/VERSION; provenance-only wording'
    }

    if ($Shard -eq 0 -or $Shard -eq 3) {
        Begin-Scenario
        $rootK1 = New-HealthyKit 'k1' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK1 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $txtK1 = @(
            '# Project State', '## 1. Executive Summary',
            '- filler 1', '- filler 2', '- filler 3', '- filler 4', '- filler 5', '- filler 6',
            '## 2. Milestone & Task Progress',
            '- [x] TASK-1 done',
            '- [ ] TASK-2 open',
            '- [/] TASK-3 in progress',
            '- [!] TASK-4 blocked',
            '- [X] TASK-5 done uppercase',
            '<!-- - [x] TASK-6 commented -->',
            '```markdown',
            '- [x] TASK-7 fenced',
            '```'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK1 'docs/STATE.md'), $txtK1 + "`n", $utf8)
        Invoke-Doctor -Root $rootK1
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 2 contiguous block(s)'
        Report-Scenario 'K1 #926 Section 2 checked vs unchecked, comments, and code fences'

        Begin-Scenario
        $rootK2 = New-HealthyKit 'k2' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK2 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $txtK2 = @(
            '# Project State', '## 1. Executive Summary', '- filler 1', '- filler 2', '- filler 3', '- filler 4',
            '## 5. Known Blockers, Risks & Open Questions',
            '- [ ] Open blocker not resolved yet',
            '- **Blockers**: Auth timeout to be resolved in next sprint',
            '- **Risks**: Partially resolved cache issue; unresolved migration',
            '- Legacy prose: fixed and resolved 2026-01-01 without checkbox',
            '<!-- - [x] Commented resolved blocker -->',
            '```text',
            '- [x] Fenced resolved blocker',
            '```'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK2 'docs/STATE.md'), $txtK2 + "`n", $utf8)
        Invoke-Doctor -Root $rootK2
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        $addK2 = "`n- [x] Blocker A resolved explicitly`n- [ ] Blocker B still open`n- [X] Blocker C resolved uppercase`n"
        [IO.File]::AppendAllText((Join-Path $rootK2 'docs/STATE.md'), $addK2, $utf8)
        Invoke-Doctor -Root $rootK2
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 2 contiguous block(s)'
        Report-Scenario 'K2 #926 Section 5 canonical - [x]/- [X] vs legacy/not-resolved prose and comments/fences'

        Begin-Scenario
        $rootK3 = New-HealthyKit 'k3' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK3 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $sbK3 = [System.Text.StringBuilder]::new()
        [void]$sbK3.Append("# Project State`n## 1. Executive Summary`n- filler 1`n- filler 2`n## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n")
        for ($i = 1; $i -le 9; $i++) { [void]$sbK3.Append("| 2026-01-{0:D2} | Fixture | s$i | work |`n" -f $i) }
        [IO.File]::WriteAllText((Join-Path $rootK3 'docs/STATE.md'), $sbK3.ToString(), $utf8)
        Invoke-Doctor -Root $rootK3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        $badK3 = @(
            '| 2024-02-29 | Fixture | leap-valid | work |',
            '| not tracked | Fixture | placeholder | work |',
            '| 2026-02-30 | Fixture | bad-feb30 | work |',
            '| 2026-02-29 | Fixture | bad-nonleap | work |',
            '| 1900-02-29 | Fixture | bad-century | work |',
            '| 2026-04-31 | Fixture | bad-apr31 | work |',
            '| 2026-00-01 | Fixture | bad-month0 | work |',
            '| 0000-01-01 | Fixture | bad-year0 | work |',
            '| 2026- 12-14 | Fixture | bad-internal-ws | work |'
        ) -join "`n"
        [IO.File]::AppendAllText((Join-Path $rootK3 'docs/STATE.md'), $badK3 + "`n", $utf8)
        Invoke-Doctor -Root $rootK3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        [IO.File]::AppendAllText((Join-Path $rootK3 'docs/STATE.md'), "| 2000-02-29 | Fixture | valid-century-leap | work |`n", $utf8)
        Invoke-Doctor -Root $rootK3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'
        Report-Scenario 'K3 #926 Section 8 9/10/11 boundary + invalid Gregorian dates and internal whitespace'

        Begin-Scenario
        $rootK4 = New-HealthyKit 'k4' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK4 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $hdrK4 = "# Project State`n## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n"
        $rowsK4 = (1..12 | ForEach-Object { "| 2026-06-01 | Fixture | row-$_ | work |" }) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK4 'docs/STATE.md'), $hdrK4 + $rowsK4 + "`n", $utf8)
        Invoke-Doctor -Root $rootK4
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 1 contiguous block(s)'

        $rowsK4a = @('| 2026-06-01 | Fixture | [ACTIVE] row-1 | work |') + (2..12 | ForEach-Object { "| 2026-06-01 | Fixture | row-$_ | work |" })
        [IO.File]::WriteAllText((Join-Path $rootK4 'docs/STATE.md'), $hdrK4 + ($rowsK4a -join "`n") + "`n", $utf8)
        Invoke-Doctor -Root $rootK4
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        $rowsK4b = (1..11 | ForEach-Object { "| 2026-06-01 | Fixture | row-$_ | work |" }) + @('| 2026-06-01 | Fixture | [ACTIVE] row-12 | work |')
        [IO.File]::WriteAllText((Join-Path $rootK4 'docs/STATE.md'), $hdrK4 + ($rowsK4b -join "`n") + "`n", $utf8)
        Invoke-Doctor -Root $rootK4
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 1 contiguous block(s)'
        Report-Scenario 'K4 #926 Section 8 same-date tie-breaking proven via [ACTIVE] placement'

        Begin-Scenario
        $rootK5 = New-HealthyKit 'k5' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK5 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $txtK5 = @(
            '# Project State', '## 8. Session Continuity Log',
            '| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |',
            '| --- | --- | --- | --- |',
            '| 2026-12-05 | Fixture | r1 | work |',
            '| 2025-01-01 | Fixture | old-1 | work |',
            '| 2026-12-14 | Fixture | r2 | work |',
            '| 2025-01-02 | Fixture | old-2 | work |',
            '| 2026-12-01 | Fixture | r3 | work |',
            '| 2026-12-08 | Fixture | r4 | work |',
            '| 2026-12-02 | Fixture | r5 | work |',
            '| 2026-12-09 | Fixture | r6 | work |',
            '| 2026-12-03 | Fixture | r7 | work |',
            '| 2026-12-10 | Fixture | r8 | work |',
            '| 2026-12-04 | Fixture | r9 | work |',
            '| 2026-12-11 | Fixture | r10 | work |'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK5 'docs/STATE.md'), $txtK5 + "`n", $utf8)
        Invoke-Doctor -Root $rootK5
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 2 contiguous block(s)'
        Report-Scenario 'K5 #926 Section 8 unsorted dates + interspersed eligible -> separate contiguous blocks'

        Begin-Scenario
        $rootK6 = New-HealthyKit 'k6' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK6 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $hdrK6 = "# Project State`n## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n"
        $rowsK6 = @('| 2024-01-01 | Fixture | [ACTIVE] stale-1 | work |', '| 2024-01-02 | Fixture | [active] stale-2 | work |') + (1..10 | ForEach-Object { "| 2026-12-{0:D2} | Fixture | recent-$_ | work |" -f $_ })
        $txtK6 = $hdrK6 + ($rowsK6 -join "`n") + "`n"
        [IO.File]::WriteAllText((Join-Path $rootK6 'docs/STATE.md'), $txtK6, $utf8)
        Invoke-Doctor -Root $rootK6
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        $txtK6 = $txtK6.Replace('[ACTIVE] ', '')
        [IO.File]::WriteAllText((Join-Path $rootK6 'docs/STATE.md'), $txtK6, $utf8)
        Invoke-Doctor -Root $rootK6
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        $txtK6 = $txtK6.Replace('[active]', 'refactored active dir')
        [IO.File]::WriteAllText((Join-Path $rootK6 'docs/STATE.md'), $txtK6, $utf8)
        Invoke-Doctor -Root $rootK6
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 1 contiguous block(s)'
        Report-Scenario 'K6 #926 Section 8 [ACTIVE] lifecycle: multiple active, stale preservation, close removal, loose prose'

        Begin-Scenario
        $rootK7 = New-HealthyKit 'k7' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK7 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $txtK7a = @(
            '# Project State', '## 1. Executive Summary', '- filler 1', '- filler 2', '- filler 3', '- filler 4',
            '## 9. Session Spend Ledger',
            '| Session | Turns | Measured in/out | Estimated context payload | Note |',
            '| --- | --- | --- | --- | --- |',
            '| 2026-03-01 (exactly-30d) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-03-31 (newest) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-99-99 (bad-month) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-02-30 (bad-day) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-12-14foo | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026- 12-14 (bad-ws) | 5 | host telemetry unavailable | not measured | ok |'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK7 'docs/STATE.md'), $txtK7a + "`n", $utf8)
        Invoke-Doctor -Root $rootK7
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        [IO.File]::AppendAllText((Join-Path $rootK7 'docs/STATE.md'), "| 2026-02-28 (31d-old) | 5 | host telemetry unavailable | not measured | ok |`n", $utf8)
        Invoke-Doctor -Root $rootK7
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        $txtK7b = @(
            '# Project State', '## 1. Executive Summary', '- filler 1', '- filler 2', '- filler 3', '- filler 4', '- filler 5', '- filler 6',
            '## 9. Session Spend Ledger',
            '| Session | Turns | Measured in/out | Estimated context payload | Note |',
            '| --- | --- | --- | --- | --- |',
            '| 2024-02-29 | 5 | host telemetry unavailable | not measured | ok |',
            '| 2024-03-30 (leap-anchor) | 5 | host telemetry unavailable | not measured | ok |'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK7 'docs/STATE.md'), $txtK7b + "`n", $utf8)
        Invoke-Doctor -Root $rootK7
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        [IO.File]::AppendAllText((Join-Path $rootK7 'docs/STATE.md'), "| 2024-02-28 (leap-31d) | 5 | host telemetry unavailable | not measured | ok |`n", $utf8)
        Invoke-Doctor -Root $rootK7
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        $txtK7c = @(
            '# Project State', '## 1. Executive Summary', '- filler 1', '- filler 2', '- filler 3', '- filler 4', '- filler 5', '- filler 6',
            '## 9. Session Spend Ledger',
            '| Session | Turns | Measured in/out | Estimated context payload | Note |',
            '| --- | --- | --- | --- | --- |',
            '| 0001-01-01 (min-date) | 5 | host telemetry unavailable | not measured | ok |',
            '| 0001-01-15 (within-30d) | 5 | host telemetry unavailable | not measured | ok |'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK7 'docs/STATE.md'), $txtK7c + "`n", $utf8)
        Invoke-Doctor -Root $rootK7
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        [IO.File]::AppendAllText((Join-Path $rootK7 'docs/STATE.md'), "| 0001-02-02 (32d-after-min) | 5 | host telemetry unavailable | not measured | ok |`n", $utf8)
        Invoke-Doctor -Root $rootK7
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'
        Report-Scenario 'K7 #926 Section 9 exact 30d/31d boundary, leap years, year 0001 min-date, suffix/malformed parity'

        Begin-Scenario
        $rootK8 = New-HealthyKit 'k8' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK8 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $txtK8 = @(
            '# Project State', '## 1. Executive Summary', '- filler 1', '- filler 2', '- filler 3', '- filler 4',
            '## 8. Session Continuity Log',
            '| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |',
            '| --- | --- | --- | --- |',
            '| 2026-12-14 | Fixture | latest-s8 | work |',
            '## 9. Session Spend Ledger',
            '| Session | Turns | Measured in/out | Estimated context payload | Note |',
            '| --- | --- | --- | --- | --- |',
            '| 2026-01-01 (s9-old) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-01-15 (s9-newest) | 5 | host telemetry unavailable | not measured | ok |'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK8 'docs/STATE.md'), $txtK8 + "`n", $utf8)
        Invoke-Doctor -Root $rootK8
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'
        Report-Scenario 'K8 #926 Section 9 independent date anchor from Section 8'

        Begin-Scenario
        $rootK9 = New-HealthyKit 'k9' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK9 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $sbK9 = [System.Text.StringBuilder]::new()
        [void]$sbK9.Append("# Project State`n## 2. Milestone & Task Progress`n- [x] Done task`n- [ ] Open task`n")
        [void]$sbK9.Append("## 5. Known Blockers, Risks & Open Questions`n- [x] Resolved blocker`n- [ ] Not resolved blocker`n")
        [void]$sbK9.Append("## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n")
        for ($i = 1; $i -le 11; $i++) { [void]$sbK9.Append("| 2026-05-{0:D2} | Fixture | s$i | work |`n" -f $i) }
        [void]$sbK9.Append("## 9. Session Spend Ledger`n| Session | Turns | Measured in/out | Estimated context payload | Note |`n| --- | --- | --- | --- | --- |`n")
        [void]$sbK9.Append("| 2026-01-01 (old) | 5 | host telemetry unavailable | not measured | ok |`n")
        [void]$sbK9.Append("| 2026-03-15 (new) | 5 | host telemetry unavailable | not measured | ok |`n")
        [IO.File]::WriteAllText((Join-Path $rootK9 'docs/STATE.md'), $sbK9.ToString(), $utf8)
        Invoke-Doctor -Root $rootK9
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '4 archivable entry(ies) in 4 contiguous block(s)'
        Report-Scenario 'K9 #926 Mixed eligible and ineligible across Sections 2, 5, 8, and 9'

        Begin-Scenario
        $rootK10 = New-HealthyKit 'k10' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK10 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $sbK10 = [System.Text.StringBuilder]::new()
        [void]$sbK10.Append("# Project State`n## 1. Executive Summary`n")
        for ($i = 1; $i -le 15; $i++) { [void]$sbK10.Append("- oversized narrative line $i`n") }
        $baseK10 = $sbK10.ToString() + "## 2. Milestone & Task Progress`n"
        [IO.File]::WriteAllText((Join-Path $rootK10 'docs/STATE.md'), $baseK10 + "- [x] Single archivable task`n", $utf8)
        Invoke-Doctor -Root $rootK10
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'
        Want-Contains 're-measure afterward'

        [IO.File]::WriteAllText((Join-Path $rootK10 'docs/STATE.md'), $baseK10, $utf8)
        Invoke-Doctor -Root $rootK10
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'
        Want-NotContains "state-freshness`tOK"
        Report-Scenario 'K10 #926/#835 Archival eligibility insufficient to restore guard -> eligible then irreducible'

        Begin-Scenario
        $rootK11 = New-HealthyKit 'k11' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK11 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $hdrK11 = "# Project State`n## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n"
        $rowsK11a = (1..10 | ForEach-Object { "| 2026-01-{0:D2} | Ag | F | S |" -f $_ }) + @(
            '| 2026-12-14 |',
            '| 2026-12-15 | Ag | F',
            '| 2026-12-16 | Ag | Fix <!-- A | B --> | S |'
        )
        [IO.File]::WriteAllText((Join-Path $rootK11 'docs/STATE.md'), $hdrK11 + ($rowsK11a -join "`n") + "`n", $utf8)
        Invoke-Doctor -Root $rootK11
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        $rowsK11b = (1..11 | ForEach-Object { "| 2026-01-{0:D2} | Ag | A \| B | C \\|" -f $_ })
        $txtK11b = $hdrK11 + ($rowsK11b -join "`n") + "`n"
        [IO.File]::WriteAllText((Join-Path $rootK11 'docs/STATE.md'), $txtK11b, $utf8)
        Invoke-Doctor -Root $rootK11
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        [IO.File]::WriteAllText((Join-Path $rootK11 'docs/STATE.md'), $txtK11b.Replace('| 2026-01-01 | Ag | A \| B |', '| 2026-01-01 | Ag | [ACTIVE] A \| B |'), $utf8)
        Invoke-Doctor -Root $rootK11
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        $txtK11c = @(
            '# Project State', '## 1. Executive Summary', '- filler 1', '- filler 2', '- filler 3', '- filler 4',
            '## 9. Session Spend Ledger',
            '| Session | Turns | Measured in/out | Estimated context payload | Note |',
            '| --- | --- | --- | --- | --- |',
            '| 2026-01-01 (a) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-01-15 (b) | 5 | host telemetry unavailable | not measured | ok |',
            '| 2026-12-14 |',
            '| 2026-12-15 | 5 | x | y'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK11 'docs/STATE.md'), $txtK11c + "`n", $utf8)
        Invoke-Doctor -Root $rootK11
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        [IO.File]::AppendAllText((Join-Path $rootK11 'docs/STATE.md'), "| 2026-03-01 (c) | 5 | in \| out | not measured | ok |`n", $utf8)
        Invoke-Doctor -Root $rootK11
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 1 contiguous block(s)'
        Report-Scenario 'K11 #926 Structural table-row validation, escaped-pipe parity, and comment-contained pipes'

        Begin-Scenario
        $rootK12 = New-HealthyKit 'k12' 'balanced'
        [IO.File]::AppendAllText((Join-Path $rootK12 'PROMPTKIT.md'), "state-guard: lines=10 tokens=100 commits=25`n", $utf8)
        $linesK12a = @(
            '# Project State', '## 1. Executive Summary', '- f1', '- f2',
            '<!--', '## 2. Milestone & Task Progress', '-->', '- [x] Outside section',
            '## 2. Milestone & Task Progress',
            '- [<!-- instructional -->x] Split task',
            '- [x] Opens multiline <!-- start', 'continues -->',
            '<!-- open', 'close --> - [x] Trailing after close',
            '- [x] Multi <!-- a --> <!-- b --> <!-- unclosed', 'close2 -->',
            '## 5. Known Blockers, Risks & Open Questions',
            '- [<!-- instructional -->x] Split blocker',
            '## 8. Session Continuity Log',
            '| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |',
            '| --- | --- | --- | --- |'
        ) + (1..10 | ForEach-Object { "| 2026-01-{0:D2} | Ag | F | S |" -f $_ }) + @('| 2026-<!-- note -->12-14 | Ag | F | S |')
        [IO.File]::WriteAllText((Join-Path $rootK12 'docs/STATE.md'), ($linesK12a -join "`n") + "`n", $utf8)
        Invoke-Doctor -Root $rootK12
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s)'

        $hdrK12 = "# Project State`n## 8. Session Continuity Log`n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |`n| --- | --- | --- | --- |`n"
        $rowsK12b = @('| 2025-01-01 | Ag | <!-- [ACTIVE] --> old | S |') + (1..10 | ForEach-Object { "| 2026-01-{0:D2} | Ag | F | S |" -f $_ })
        $txtK12b = $hdrK12 + ($rowsK12b -join "`n") + "`n"
        [IO.File]::WriteAllText((Join-Path $rootK12 'docs/STATE.md'), $txtK12b, $utf8)
        Invoke-Doctor -Root $rootK12
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        [IO.File]::WriteAllText((Join-Path $rootK12 'docs/STATE.md'), $txtK12b.Replace('<!-- [ACTIVE] -->', '[<!-- x -->ACTIVE]'), $utf8)
        Invoke-Doctor -Root $rootK12
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '1 archivable entry(ies) in 1 contiguous block(s)'

        $txtK12c = @(
            '# Project State', '## 1. Executive Summary', '- f1', '- f2', '- f3', '- f4',
            '## 2. Milestone & Task Progress',
            '```text',
            '<!-- unclosed comment inside fence',
            '```',
            '- [x] Task after fence <!-- harmless trailing note -->',
            '<!-- multiline',
            'closing cleanly -->',
            '- [x] Task after multiline close'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootK12 'docs/STATE.md'), $txtK12c + "`n", $utf8)
        Invoke-Doctor -Root $rootK12
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains '2 archivable entry(ies) in 2 contiguous block(s)'
        Report-Scenario 'K12 #926 Comment state machine, non-manufacturing markers/dates/[ACTIVE], and fence isolation'

        # D1 (#935): exact 90% near-guard (90/100 tokens) with custom headings,
        # 0 archivable entries, verified Git history, and fence/comment isolation.
        Begin-Scenario
        $rootD1 = New-HealthyKit 'd1' 'balanced'
        Add-StateGuard $rootD1 'state-guard: lines=500 tokens=100 commits=25'
        $txtD1 = @(
            '# Project State & Living Execution Tracker',
            '',
            '## 1. Executive Summary & Current Position',
            '- Note: prose in section 1 aaaa cccc',
            '```markdown',
            '## 99. Fake Fenced Heading',
            '```',
            '<!--',
            '## 98. Fake Multiline Comment',
            '-->',
            '- More prose in section 1 bbbb',
            '',
            '## 3. Active Working Set',
            '- Files in flight: src/app.ts src/lib.ts',
            '## 8. Session Continuity Log',
            '| 2026-12-18 | E | F | G |'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootD1 'docs/STATE.md'), $txtD1 + "`n", $utf8)
        Invoke-CommitFixture $rootD1 'd1 baseline'
        Invoke-Doctor -Root $rootD1
        Want-Status 0
        Want-Contains "state-freshness`tWARN(near guard)`tnear guard: tokens=90 guard=100 headroom=10; lines=16 guard=500 headroom=484; 0 commits since docs/STATE.md last changed; 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Executive Summary & Current Position: 49 tok (53.9%, 10 lines), 3. Active Working Set: 17 tok (18.3%, 2 lines), 8. Session Continuity Log: 14 tok (15.6%, 2 lines); run pk:checkpoint before the guard is exceeded`tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)"
        Want-NotContains '99. Fake Fenced Heading'
        Want-NotContains '98. Fake Multiline Comment'
        Want-NotContains 'STALE(bloat'
        Report-Scenario 'D1 #935 Exact 90% near-guard custom headings, 0 archivable, verified Git history, fence/comment isolation'

        # D2 (#935): exact 100% boundary with archivable entry (>0), CRLF + UTF-8
        # multibyte bytes, -Strict mode, and -Json schema compatibility.
        Begin-Scenario
        $rootD2 = New-HealthyKit 'd2' 'balanced'
        Add-StateGuard $rootD2 'state-guard: lines=500 tokens=100 commits=25'
        $baseD2 = @(
            '# Tracker', '',
            '## 1. Executive Summary & Current — Position',
            '- Note: §1 holds prose and check ✅ aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            '## 2. Milestone & Task Progress',
            '- [x] Done task one bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
            '## 3. Active Working Set',
            '- Workspace: cccccccccccccccccccccccccccccccccccccccc'
        ) -join "`r`n"
        $baseD2 += "`r`n"
        $curBytesD2 = [System.Text.Encoding]::UTF8.GetByteCount($baseD2)
        $padD2 = 398 - $curBytesD2
        if ($padD2 -lt 2) { throw "Unexpected D2 base size $curBytesD2" }
        $fullD2 = $baseD2 + ([string]::new('x', $padD2 - 2)) + "`r`n"
        [IO.File]::WriteAllText((Join-Path $rootD2 'docs/STATE.md'), $fullD2, $utf8)
        Invoke-CommitFixture $rootD2 'd2 exact 100'

        Invoke-Doctor -Root $rootD2 -ExtraArgs @('-Strict')
        Want-Status 0
        $d2ExactDetail = "near guard: tokens=100 guard=100 headroom=0; lines=9 guard=500 headroom=491; 0 commits since docs/STATE.md last changed; 1 archivable entry(ies) in 1 contiguous block(s); top section(s): 1. Executive Summary & Current $([char]0x2014) Position: 36 tok (36.2%, 2 lines), 3. Active Working Set: 33 tok (32.9%, 3 lines), 2. Milestone & Task Progress: 28 tok (27.6%, 2 lines); run pk:checkpoint before the guard is exceeded"
        $d2ExactRem = 'Run pk:checkpoint to archive eligible entries to docs/STATE-ARCHIVE.md (advisory; only STALE on this row blocks release closeout)'
        Want-Contains "state-freshness`tWARN(near guard)`t$d2ExactDetail`t$d2ExactRem"
        Want-NotContains 'STALE(bloat'

        Invoke-Doctor -Root $rootD2 -ExtraArgs @('-Json')
        Want-Status 0
        $pD2 = $script:OUT | ConvertFrom-Json -ErrorAction Stop
        $rD2 = @($pD2.checks | Where-Object { $_.scope -eq 'state-freshness' })
        Assert-Scenario ($pD2.schema_version -eq '1' -and $pD2.exit_code -eq 0 -and $pD2.ok -eq $true) 'D2 JSON top-level fields mismatch'
        Assert-Scenario ($rD2.Count -eq 1 -and $rD2[0].status -eq 'WARN(near guard)') 'D2 JSON status mismatch'
        Assert-Scenario ($rD2[0].detail -ceq $d2ExactDetail) "D2 JSON exact detail mismatch: $($rD2[0].detail)"
        Assert-Scenario ($rD2[0].remediation -ceq $d2ExactRem) "D2 JSON exact remediation mismatch: $($rD2[0].remediation)"
        Report-Scenario 'D2 #935 Exact 100% CRLF + UTF-8 multibyte, >0 archivable, -Strict and -Json compatibility'

        # D3 (#935): >100% token irreducible bloat and line eligible bloat + -Json.
        Begin-Scenario
        $rootD3 = New-HealthyKit 'd3' 'balanced'
        Add-StateGuard $rootD3 'state-guard: lines=12 tokens=100 commits=25'
        $txtD3a = @(
            '# Project State', '',
            '## 1. Release Bloat Section',
            '- line 1 over 100 tok aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            '- line 2 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            '- line 3 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            '- line 4 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            '## 3. Active Working Set',
            '- short'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootD3 'docs/STATE.md'), $txtD3a + "`n", $utf8)
        Invoke-CommitFixture $rootD3 'd3 over irreducible'
        Invoke-Doctor -Root $rootD3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)"
        Want-Contains 'docs/STATE.md is over the guard: tokens '
        Want-Contains '0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): 1. Release Bloat Section:'
        Want-NotContains 'WARN(near guard)'

        Invoke-Doctor -Root $rootD3 -ExtraArgs @('-Json')
        Want-Status 1
        $pD3 = $script:OUT | ConvertFrom-Json -ErrorAction Stop
        $rD3 = @($pD3.checks | Where-Object { $_.scope -eq 'state-freshness' })
        Assert-Scenario ($pD3.schema_version -eq '1' -and $pD3.exit_code -eq 1 -and $pD3.ok -eq $false) 'D3 JSON top-level fields mismatch'
        Assert-Scenario ($rD3.Count -eq 1 -and $rD3[0].status -eq 'STALE(bloat: irreducible)' -and $rD3[0].detail.StartsWith('docs/STATE.md is over the guard:') -and $rD3[0].detail -match 'top section\(s\): 1\. Release Bloat Section:') 'D3 JSON STALE contract mismatch'

        # Combined commit staleness (+25) + irreducible bloat -> STALE(bloat: irreducible+25).
        for ($i = 1; $i -le 25; $i++) {
            [IO.File]::AppendAllText((Join-Path $rootD3 'notes.txt'), "n$i`n", $utf8)
            Invoke-SetupGit $rootD3 @('add', 'notes.txt')
            Invoke-SetupGit $rootD3 @('commit', '-qm', "d3 stale $i")
        }
        Invoke-Doctor -Root $rootD3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible+25)`tdocs/STATE.md: 9 lines (guard 12), 115 tok (guard 100), 25 commits since its last update (guard 25) - over: tokens 115 > 100; 0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): 1. Release Bloat Section: 102 tok (89.1%, 5 lines), 3. Active Working Set: 8 tok (7.2%, 2 lines), (preamble): 4 tok (3.7%, 2 lines)`tRefresh docs/STATE.md with pk:checkpoint. No archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval"

        $txtD3b = (@('# Project State', '## 2. Milestone & Task Progress') + (1..11 | ForEach-Object { "- [x] t$_" })) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootD3 'docs/STATE.md'), $txtD3b + "`n", $utf8)
        Invoke-CommitFixture $rootD3 'd3 line bloat eligible'
        Invoke-Doctor -Root $rootD3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible)"
        Want-Contains 'lines 13 > 12'
        Want-Contains '11 archivable entry(ies) in 1 contiguous block(s) under the checkpoint rollover contract; top section(s): 2. Milestone & Task Progress: 33 tok (89.3%, 12 lines), (preamble): 4 tok (10.7%, 1 line)'

        for ($i = 1; $i -le 25; $i++) {
            [IO.File]::AppendAllText((Join-Path $rootD3 'notes.txt'), "e$i`n", $utf8)
            Invoke-SetupGit $rootD3 @('add', 'notes.txt')
            Invoke-SetupGit $rootD3 @('commit', '-qm', "d3 eligible stale $i")
        }
        Invoke-Doctor -Root $rootD3
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: eligible+25)`tdocs/STATE.md: 13 lines (guard 12), 37 tok (guard 100), 25 commits since its last update (guard 25) - over: lines 13 > 12; 11 archivable entry(ies) in 1 contiguous block(s) under the checkpoint rollover contract; top section(s): 2. Milestone & Task Progress: 33 tok (89.3%, 12 lines), (preamble): 4 tok (10.7%, 1 line)`tRefresh docs/STATE.md with pk:checkpoint. Archive eligible entries to docs/STATE-ARCHIVE.md (pk:checkpoint archival flow; re-measure afterward - if still over guard with 0 eligible, use bounded Section 1 compaction)"
        Report-Scenario 'D3 #935 >100% irreducible token and eligible line bloat with +25 staleness and -Json parity'

        # D4 (#935): unavailable Git history across <90%, 90%, 100%, and >100%.
        Begin-Scenario
        $rootD4 = New-HealthyKit 'd4' 'balanced'
        Add-StateGuard $rootD4 'state-guard: lines=500 tokens=100 commits=25'
        [IO.File]::WriteAllText((Join-Path $rootD4 'docs/STATE.md'), "# Tracker`n## 1. Summary Section`n- short`n", $utf8)
        Pad-StateToTokens (Join-Path $rootD4 'docs/STATE.md') 89
        Invoke-Doctor -Root $rootD4
        Want-Status 0
        Want-Contains "state-freshness`tSKIP(staleness unverified)`twithin the size guard (4 lines, 89 tok); docs/STATE.md has no readable commit history`tCommit docs/STATE.md or run pk:doctor inside a git repository with history"
        Want-NotContains 'top section(s):'

        [IO.File]::WriteAllText((Join-Path $rootD4 'docs/STATE.md'), "# Tracker`n## 1. Summary Section`n- short`n", $utf8)
        Pad-StateToTokens (Join-Path $rootD4 'docs/STATE.md') 90
        Invoke-Doctor -Root $rootD4
        Want-Status 0
        Want-Contains "state-freshness`tWARN(near guard)`tnear guard: tokens=90 guard=100 headroom=10; lines=4 guard=500 headroom=496; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Summary Section: 87 tok (97.2%, 3 lines), (preamble): 3 tok (2.8%, 1 line); run pk:checkpoint before the guard is exceeded`tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)"

        [IO.File]::WriteAllText((Join-Path $rootD4 'docs/STATE.md'), "# Tracker`n## 1. Summary Section`n- short`n", $utf8)
        Pad-StateToTokens (Join-Path $rootD4 'docs/STATE.md') 100
        Invoke-Doctor -Root $rootD4
        Want-Status 0
        Want-Contains "state-freshness`tWARN(near guard)`tnear guard: tokens=100 guard=100 headroom=0; lines=4 guard=500 headroom=496; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Summary Section: 97 tok (97.5%, 3 lines), (preamble): 3 tok (2.5%, 1 line); run pk:checkpoint before the guard is exceeded`tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)"

        [IO.File]::WriteAllText((Join-Path $rootD4 'docs/STATE.md'), "# Tracker`n## 1. Summary Section`n- short`n", $utf8)
        Pad-StateToTokens (Join-Path $rootD4 'docs/STATE.md') 105
        Invoke-Doctor -Root $rootD4
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)`tdocs/STATE.md is over the guard: tokens 105 > 100; 0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): 1. Summary Section: 102 tok (97.6%, 3 lines), (preamble): 3 tok (2.4%, 1 line); commit history was unavailable for the staleness half`tNo archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval"
        Report-Scenario 'D4 #935 Unavailable Git history across <90%, 90%, 100%, and >100%'

        # D5 (#935): special/control chars U+000C & U+001B in headings, inline comments,
        # unterminated EOF, preamble-only STATE.md, TSV+JSON escaping, and absent STATE.md.
        Begin-Scenario
        $rootD5 = New-HealthyKit 'd5' 'balanced'
        Add-StateGuard $rootD5 'state-guard: lines=500 tokens=100 commits=25'
        $stateD5Hdr = "## 1. Heading `"Quoted`" & Back\Slash`tTab`fForm$([char]0x1b)Esc <!-- ignore me -->`n"
        $stateD5Pad = 366 - [System.Text.Encoding]::UTF8.GetByteCount($stateD5Hdr)
        $stateD5 = $stateD5Hdr + ([string]::new('a', $stateD5Pad))
        [IO.File]::WriteAllText((Join-Path $rootD5 'docs/STATE.md'), $stateD5, $utf8)

        Invoke-Doctor -Root $rootD5
        Want-Status 0
        Want-Contains "state-freshness`tWARN(near guard)`tnear guard: tokens=92 guard=100 headroom=8; lines=2 guard=500 headroom=498; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Heading `"Quoted`" & Back\Slash Tab Form Esc: 92 tok (100.0%, 2 lines); run pk:checkpoint before the guard is exceeded`tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)"
        Want-NotContains "`f"
        Want-NotContains ([string][char]0x1b)
        Want-NotContains 'ignore me'

        Invoke-Doctor -Root $rootD5 -ExtraArgs @('-Json')
        Want-Status 0
        $pD5 = $script:OUT | ConvertFrom-Json -ErrorAction Stop
        $rD5 = @($pD5.checks | Where-Object { $_.scope -eq 'state-freshness' })
        Assert-Scenario ($rD5.Count -eq 1 -and $rD5[0].status -eq 'WARN(near guard)') 'D5 JSON status mismatch'
        Assert-Scenario ($rD5[0].detail.Contains('1. Heading "Quoted" & Back\Slash Tab Form Esc: 92 tok (100.0%, 2 lines)') -and (-not $rD5[0].detail.Contains('ignore me')) -and (-not $rD5[0].detail.Contains("`f")) -and (-not $rD5[0].detail.Contains([string][char]0x1b))) 'D5 JSON special heading assertion mismatch'

        # Embedded NUL byte in heading matches Bash U+0000 normalization, JSON validity,
        # raw-byte accounting, and preserved UTF-8 characters.
        $stateD5NulHdr = "## 1. Null$([char]0)Split $([char]0x2014) UTF8`n"
        $stateD5NulPad = 366 - [System.Text.Encoding]::UTF8.GetByteCount($stateD5NulHdr)
        $stateD5Nul = $stateD5NulHdr + ([string]::new('a', $stateD5NulPad))
        [IO.File]::WriteAllText((Join-Path $rootD5 'docs/STATE.md'), $stateD5Nul, $utf8)

        Invoke-Doctor -Root $rootD5
        Want-Status 0
        Want-Contains "state-freshness`tWARN(near guard)`tnear guard: tokens=92 guard=100 headroom=8; lines=2 guard=500 headroom=498; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Null Split $([char]0x2014) UTF8: 92 tok (100.0%, 2 lines); run pk:checkpoint before the guard is exceeded`tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)"
        Want-NotContains ([string][char]0)

        Invoke-Doctor -Root $rootD5 -ExtraArgs @('-Json')
        Want-Status 0
        $pD5Nul = $script:OUT | ConvertFrom-Json -ErrorAction Stop
        $rD5Nul = @($pD5Nul.checks | Where-Object { $_.scope -eq 'state-freshness' })
        Assert-Scenario ($rD5Nul.Count -eq 1 -and $rD5Nul[0].status -eq 'WARN(near guard)' -and $rD5Nul[0].detail.Contains("top section(s): 1. Null Split $([char]0x2014) UTF8: 92 tok (100.0%, 2 lines)") -and (-not $rD5Nul[0].detail.Contains([string][char]0))) 'D5 JSON embedded NUL heading assertion mismatch'

        [IO.File]::WriteAllText((Join-Path $rootD5 'docs/STATE.md'), "Unsectioned narrative text`n", $utf8)
        Pad-StateToTokens (Join-Path $rootD5 'docs/STATE.md') 95
        Invoke-Doctor -Root $rootD5
        Want-Status 0
        Want-Contains 'top section(s): (preamble): 95 tok (100.0%,'

        Remove-Item -LiteralPath (Join-Path $rootD5 'docs/STATE.md') -Force
        Invoke-Doctor -Root $rootD5
        Want-Status 0
        Want-Contains "state-freshness`tSKIP(no STATE.md)"
        Report-Scenario 'D5 #935 Special-character headings, unterminated EOF, preamble-only, JSON escaping, and absent STATE.md'

        # D6 (#935): read-only non-mutation across normal and -Json runs.
        Begin-Scenario
        $rootD6 = New-HealthyKit 'd6' 'balanced'
        Add-StateGuard $rootD6 'state-guard: lines=500 tokens=100 commits=25'
        [IO.File]::WriteAllText((Join-Path $rootD6 'docs/STATE.md'), "## 1. Summary`n", $utf8)
        Pad-StateToTokens (Join-Path $rootD6 'docs/STATE.md') 95
        Invoke-CommitFixture $rootD6 'd6 baseline'
        $bStateD6 = (Get-FileHash -LiteralPath (Join-Path $rootD6 'docs/STATE.md') -Algorithm SHA256).Hash
        $bProfD6  = (Get-FileHash -LiteralPath (Join-Path $rootD6 'PROMPTKIT.md') -Algorithm SHA256).Hash
        Invoke-Doctor -Root $rootD6
        Want-Status 0
        Want-Contains 'WARN(near guard)'
        Invoke-Doctor -Root $rootD6 -ExtraArgs @('-Json')
        Want-Status 0
        $aStateD6 = (Get-FileHash -LiteralPath (Join-Path $rootD6 'docs/STATE.md') -Algorithm SHA256).Hash
        $aProfD6  = (Get-FileHash -LiteralPath (Join-Path $rootD6 'PROMPTKIT.md') -Algorithm SHA256).Hash
        Assert-Scenario ($bStateD6 -eq $aStateD6 -and $bProfD6 -eq $aProfD6) 'D6 modified docs/STATE.md or PROMPTKIT.md'
        Report-Scenario 'D6 #935 Read-only non-mutation across normal and -Json runs'

        # D7 (#935): duplicate headings, deterministic tie-breaking (bytes DESC -> lines DESC
        # -> appearance ASC), raw-byte reconciliation across >3 sections, and exact parity.
        Begin-Scenario
        $rootD7 = New-HealthyKit 'd7' 'balanced'
        Add-StateGuard $rootD7 'state-guard: lines=500 tokens=100 commits=25'
        $txtD7 = @(
            '# Tracker',
            '## 1. Duplicate Section',
            '- l1 aaa',
            '- l2 bbb',
            '- pad ccccccccccccccccccccccccccccccccccccccccccccccc',
            '## 1. Duplicate Section',
            '- second duplicate line dddddddddddddddddddddddddd',
            '- third eeeeeeeeeeee',
            '## 2. Tie Alpha',
            '- equal bytes test line 1111111111111111111111111111111111111111111',
            '## 3. Tie Beta!',
            '- equal bytes test line 2222222222222222222222222222222222222222222'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootD7 'docs/STATE.md'), $txtD7 + "`n", $utf8)
        $bytesD7 = [int64](Get-Item -LiteralPath (Join-Path $rootD7 'docs/STATE.md')).Length
        Assert-Scenario ($bytesD7 -eq 370) "D7 fixture bytes=$bytesD7, expected 370 (10+96+96+84+84)"
        Invoke-CommitFixture $rootD7 'd7 ties and duplicates'
        Invoke-Doctor -Root $rootD7
        Want-Status 0
        Want-Contains "state-freshness`tWARN(near guard)`tnear guard: tokens=93 guard=100 headroom=7; lines=12 guard=500 headroom=488; 0 commits since docs/STATE.md last changed; 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Duplicate Section: 24 tok (25.9%, 4 lines), 1. Duplicate Section: 24 tok (25.9%, 3 lines), 2. Tie Alpha: 21 tok (22.7%, 2 lines); run pk:checkpoint before the guard is exceeded`tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)"
        Want-NotContains '3. Tie Beta!'
        Report-Scenario 'D7 #935 Duplicate headings, deterministic tie-breaking, raw-byte reconciliation, and exact parity'

        # D8 (#935): CommonMark 0-3 space fence indentation vs 4-space/tab indented code,
        # and comment-only headings masking hidden comments as (untitled).
        Begin-Scenario
        $rootD8 = New-HealthyKit 'd8' 'balanced'
        Add-StateGuard $rootD8 'state-guard: lines=500 tokens=100 commits=25'
        $txtD8 = @(
            '# Tracker',
            '## A - Indented Code',
            '    ~~~',
            "`t``````",
            '## B - After Indented Code',
            '- bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
            '- b2',
            '## C - Real 3-Space Fence',
            '   ~~~',
            '## 97. Fake Three Space Fenced',
            '    ~~~',
            '## 96. Fake Still Inside Fence',
            '   ~~~',
            '## <!-- hidden secret -->',
            '- cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
            '- cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
        ) -join "`n"
        [IO.File]::WriteAllText((Join-Path $rootD8 'docs/STATE.md'), $txtD8 + "`n", $utf8)
        $bytesD8 = [int64](Get-Item -LiteralPath (Join-Path $rootD8 'docs/STATE.md')).Length
        Assert-Scenario ($bytesD8 -eq 447) "D8 fixture bytes=$bytesD8, expected 447"
        Invoke-CommitFixture $rootD8 'd8 fence indent and comment heading'

        Invoke-Doctor -Root $rootD8
        Want-Status 1
        Want-Contains "state-freshness`tSTALE(bloat: irreducible)`tdocs/STATE.md is over the guard: tokens 112 > 100 (16 lines / 112 tok; 0 commits since its last update; 0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): (untitled): 52 tok (46.5%, 3 lines), C - Real 3-Space Fence: 28 tok (24.6%, 6 lines), B - After Indented Code: 21 tok (19.0%, 3 lines))`tNo archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval"
        Want-NotContains '97. Fake Three Space Fenced'
        Want-NotContains '96. Fake Still Inside Fence'
        Want-NotContains 'hidden'
        Want-NotContains 'secret'

        Invoke-Doctor -Root $rootD8 -ExtraArgs @('-Json')
        Want-Status 1
        $pD8 = $script:OUT | ConvertFrom-Json -ErrorAction Stop
        $rD8 = @($pD8.checks | Where-Object { $_.scope -eq 'state-freshness' })
        Assert-Scenario ($rD8.Count -eq 1 -and $rD8[0].status -eq 'STALE(bloat: irreducible)' -and $rD8[0].detail.Contains('top section(s): (untitled): 52 tok (46.5%, 3 lines), C - Real 3-Space Fence: 28 tok (24.6%, 6 lines), B - After Indented Code: 21 tok (19.0%, 3 lines)') -and (-not $rD8[0].detail.Contains('hidden')) -and (-not $rD8[0].detail.Contains('secret'))) 'D8 JSON assertion mismatch'
        Report-Scenario 'D8 #935 Fence indentation boundaries (0-3 spaces vs 4-space/tab) and comment-only headings (untitled)'
    }

} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output "Passed: $($script:PASS) | Failed: $($script:FAIL) | Skipped: $($script:SKIPPED)"
if ($script:FAIL -ne 0) { exit 1 }
exit 0
