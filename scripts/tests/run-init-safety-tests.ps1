# Regression tests for non-destructive init.ps1 directive updates (PowerShell).
# Run from repository root: pwsh -NoProfile -File .\scripts\tests\run-init-safety-tests.ps1

[CmdletBinding()]
param(
    [int]$Shard = 0,
    [switch]$SingleProcess
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
# ProviderPath strips the 'Microsoft.PowerShell.Core\FileSystem::' prefix that
# Resolve-Path adds for UNC script locations (e.g. \\wsl.localhost\...); a
# child 'pwsh -File' refuses the provider-qualified form as a script path.
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "../..")).ProviderPath

$pwshExe = '/usr/bin/pwsh'
if (-not (Test-Path -LiteralPath $pwshExe)) { $pwshExe = 'pwsh' }

if ($Shard -eq 0 -and -not $SingleProcess -and $env:PROMPTKIT_INIT_JOBS -ne '1') {
    $selfPath = $MyInvocation.MyCommand.Path
    $coordTmp = Join-Path ([IO.Path]::GetTempPath()) ('pk-init-coord-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $coordTmp -Force | Out-Null
    try {
        $procs = @()
        foreach ($s in 1..3) {
            $outFile = Join-Path $coordTmp "shard-$s.out"
            $errFile = Join-Path $coordTmp "shard-$s.err"
            $argList = @('-NoProfile', '-File', ('"' + $selfPath + '"'), '-Shard', "$s")
            $p = Start-Process -FilePath $pwshExe -ArgumentList $argList -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -PassThru
            $procs += [pscustomobject]@{ Shard = $s; Proc = $p; Out = $outFile; Err = $errFile }
        }
        $anyBad = $false
        $summaryLine = $null
        foreach ($item in $procs) {
            $item.Proc.WaitForExit()
            if (Test-Path -LiteralPath $item.Out) {
                foreach ($line in [IO.File]::ReadAllLines($item.Out)) {
                    if ($line -match '^init\.ps1 non-destructive update.*passed\.$') {
                        $summaryLine = $line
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
        if ($anyBad) { exit 1 }
        if ($null -ne $summaryLine) {
            Write-Host $summaryLine -ForegroundColor Green
        }
        exit 0
    } finally {
        Remove-Item -LiteralPath $coordTmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Invoke-InitInProcess {
    param(
        [string]$ScriptPath,
        [string[]]$ArgTokens = @()
    )
    $ps = [PowerShell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault())
    try {
        $argParts = [System.Collections.Generic.List[string]]::new()
        $remParts = [System.Collections.Generic.List[string]]::new()
        foreach ($a in $ArgTokens) {
            if ($a.StartsWith('--')) {
                $remParts.Add("'" + $a.Replace("'", "''") + "'")
            } elseif ($a -match '^-[A-Za-z][A-Za-z0-9]*$') {
                $argParts.Add($a)
            } else {
                $argParts.Add("'" + $a.Replace("'", "''") + "'")
            }
        }
        $argText = if ($argParts.Count -gt 0) { ' ' + ($argParts -join ' ') } else { '' }
        if ($remParts.Count -gt 0) {
            $argText += ' -Remaining @(' + ($remParts -join ', ') + ')'
        }
        $escScript = $ScriptPath.Replace("'", "''")
        $scriptBody = "`$global:LASTEXITCODE = 0`ntry { & '$escScript'$argText *>&1 } catch { Write-Output `$_.ToString(); if (`$global:LASTEXITCODE -eq 0) { `$global:LASTEXITCODE = 1 } }"
        $null = $ps.AddScript($scriptBody)
        $raw = @($ps.Invoke())
        $exitVar = $ps.Runspace.SessionStateProxy.GetVariable('LASTEXITCODE')
        $rc = if ($null -ne $exitVar) { [int]$exitVar } elseif ($ps.HadErrors) { 1 } else { 0 }
        $outText = ($raw | ForEach-Object { if ($null -ne $_) { $_.ToString() } }) -join "`n"
        if ($outText.Length -gt 0 -and -not $outText.EndsWith("`n")) { $outText += "`n" }
        return [pscustomobject]@{ ExitCode = $rc; Output = $outText }
    } finally {
        $ps.Dispose()
    }
}

# Create a temporary working directory
$TestDirItem = New-Item -ItemType Directory -Path (Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())) -Force
$TestRoot = $TestDirItem.FullName

try {
    if ($Shard -eq 0 -or $Shard -eq 1) {
    $CrlfRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "crlf") -Force).FullName
    $LfRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "lf") -Force).FullName
    $DupStartRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "dupstart") -Force).FullName
    $DupEndRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "dupend") -Force).FullName
    $ReversedRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "reversed") -Force).FullName
    $MalformedRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "malformed") -Force).FullName
    $Utf8Root = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "utf8") -Force).FullName

    $initScriptPath = Join-Path $RepoRoot "init.ps1"

    # Test 1 & 3 & 8 & 10: Successful replacement in a CRLF file, user content before/after survives, literal $, idempotency
    $crlfAgentsPath = Join-Path $CrlfRoot "AGENTS.md"
    $crlfInitialContent = "Header with `$1 literal dollar reference`r`n`r`nKeep content before.`r`n`r`n<!-- PROMPTKIT_START -->`r`nold directive`r`n<!-- PROMPTKIT_END -->`r`n`r`nKeep content after."
    [System.IO.File]::WriteAllText($crlfAgentsPath, $crlfInitialContent, $utf8NoBom)

    # -Tracking github keeps the .github PR/issue template scaffolding
    # assertions below meaningful: those templates are gated on GitHub tracking
    # (Test 34 covers the local-tracking SKIP path).
    & pwsh -NoProfile -File $initScriptPath -ProjectRoot $CrlfRoot -Tracking github | Out-Null
    $crlfUpdated = [System.IO.File]::ReadAllText($crlfAgentsPath, [System.Text.Encoding]::UTF8)

    if (-not $crlfUpdated.Contains('Header with $1 literal dollar reference')) {
        throw "Failed Test 1 (CRLF): User header with literal $ was lost or corrupted."
    }
    if (-not $crlfUpdated.Contains('Keep content before.')) {
        throw "Failed Test 1 (CRLF): User content before directive was lost."
    }
    if (-not $crlfUpdated.Contains('Keep content after.')) {
        throw "Failed Test 1 (CRLF): User content after directive was lost."
    }
    if (-not $crlfUpdated.Contains('## PromptKit OS: Engineering Operating System')) {
        throw "Failed Test 1 (CRLF): New directive content was not injected."
    }

    $crlfLines = $crlfUpdated -split "\r?\n"
    $crlfStartCount = @($crlfLines | Where-Object { $_ -eq '<!-- PROMPTKIT_START -->' }).Count
    $crlfEndCount = @($crlfLines | Where-Object { $_ -eq '<!-- PROMPTKIT_END -->' }).Count
    if ($crlfStartCount -ne 1 -or $crlfEndCount -ne 1) {
        throw "Failed Test 1 (CRLF): Expected 1 START and 1 END marker, found start=$crlfStartCount, end=$crlfEndCount."
    }

    # CRLF EOL purity (issue #666): every line ending must remain CRLF after the
    # update — no lone LF may be spliced into a CRLF host file. count(LF) == count(CR).
    $crlfLfCount = ([regex]::Matches($crlfUpdated, "`n")).Count
    $crlfCrCount = ([regex]::Matches($crlfUpdated, "`r")).Count
    if ($crlfLfCount -ne $crlfCrCount) {
        throw "Failed Test 1 (CRLF): mixed line endings after update (LF=$crlfLfCount, CR=$crlfCrCount)."
    }

    $crlfPrTemplate = Join-Path $CrlfRoot ".github/pull_request_template.md"
    if (-not (Test-Path $crlfPrTemplate)) {
        throw "Failed Test 1 (CRLF): .github/pull_request_template.md was not scaffolded."
    }
    $prTemplateContent = [System.IO.File]::ReadAllText($crlfPrTemplate, [System.Text.Encoding]::UTF8)
    if (-not $prTemplateContent.Contains('## Acceptance Criteria Checklist')) {
        throw "Failed Test 1 (CRLF): .github/pull_request_template.md does not contain expected template content."
    }

    $crlfIssueTemplate = Join-Path $CrlfRoot ".github/ISSUE_TEMPLATE/task.md"
    if (-not (Test-Path $crlfIssueTemplate)) {
        throw "Failed Test 1 (CRLF): .github/ISSUE_TEMPLATE/task.md was not scaffolded."
    }
    $issueTemplateContent = [System.IO.File]::ReadAllText($crlfIssueTemplate, [System.Text.Encoding]::UTF8)
    if (-not $issueTemplateContent.Contains('name: Task Specification')) {
        throw "Failed Test 1 (CRLF): .github/ISSUE_TEMPLATE/task.md does not contain expected template frontmatter."
    }

    # Test 10: Idempotency re-run on CRLF file (same GitHub tracking as Test 1,
    # so the already-scaffolded .github templates take the already-exist path).
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $CrlfRoot, '-Tracking', 'github')
    $reRunContent = [System.IO.File]::ReadAllText($crlfAgentsPath, [System.Text.Encoding]::UTF8)
    $reRunLines = $reRunContent -split "\r?\n"
    $reRunStartCount = @($reRunLines | Where-Object { $_ -eq '<!-- PROMPTKIT_START -->' }).Count
    if ($reRunStartCount -ne 1) {
        throw "Failed Test 10 (Idempotency): Expected 1 PROMPTKIT_START after re-run, found ${reRunStartCount}."
    }

    # Test: CRLF inject (issue #666) — a CRLF host file WITHOUT a directive block
    # must receive the directive in CRLF as well, matching init.ps1's inject semantics.
    $CrlfInjectRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "crlf_inject") -Force).FullName
    $crlfInjectPath = Join-Path $CrlfInjectRoot "AGENTS.md"
    [System.IO.File]::WriteAllText($crlfInjectPath, "CRLF host file without a directive block.`r`nSecond line.`r`n", $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $CrlfInjectRoot)
    $crlfInjectUpdated = [System.IO.File]::ReadAllText($crlfInjectPath, [System.Text.Encoding]::UTF8)
    if (-not $crlfInjectUpdated.Contains('## PromptKit OS: Engineering Operating System')) {
        throw "Failed Test (CRLF inject): directive was not injected."
    }
    $injectLfCount = ([regex]::Matches($crlfInjectUpdated, "`n")).Count
    $injectCrCount = ([regex]::Matches($crlfInjectUpdated, "`r")).Count
    if ($injectLfCount -ne $injectCrCount) {
        throw "Failed Test (CRLF inject): mixed line endings after inject (LF=$injectLfCount, CR=$injectCrCount)."
    }

    # Test: CRLF inject rerun must be byte-stable — the update path on a file
    # whose END marker sits at EOF must not append a dangling CR.
    $injectLen = (Get-Item -LiteralPath $crlfInjectPath).Length
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $CrlfInjectRoot)
    $crlfRerun = [System.IO.File]::ReadAllText($crlfInjectPath, [System.Text.Encoding]::UTF8)
    $rerunLen = (Get-Item -LiteralPath $crlfInjectPath).Length
    $rerunCr = ([regex]::Matches($crlfRerun, "`r")).Count
    $rerunLf = ([regex]::Matches($crlfRerun, "`n")).Count
    if ($rerunLen -ne $injectLen -or $rerunCr -ne $injectCrCount -or $rerunLf -ne $injectLfCount) {
        throw "Failed Test (CRLF inject rerun): not byte-stable (inject len=$injectLen CR=$injectCrCount LF=$injectLfCount; rerun len=$rerunLen CR=$rerunCr LF=$rerunLf)."
    }
    if ($crlfRerun.EndsWith("`r")) {
        throw "Failed Test (CRLF inject rerun): dangling CR at EOF."
    }

    # Test: destination symlink escaping the project root (sibling prefix) must
    # be refused and the external target must not be touched.
    $SiblingRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "sibling") -Force).FullName
    $SiblingEvil = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "sibling-evil") -Force).FullName
    $victimPath = Join-Path $SiblingEvil "victim.md"
    [System.IO.File]::WriteAllText($victimPath, "PRECIOUS SIBLING FILE", $utf8NoBom)
    $siblingLinkCreated = $false
    try {
        New-Item -ItemType SymbolicLink -Path (Join-Path $SiblingRoot "AGENTS.md") -Target $victimPath -ErrorAction Stop | Out-Null
        $siblingLinkCreated = $true
    } catch {
        Write-Output "  SKIP: symbolic link creation unsupported on this host"
    }
    if ($siblingLinkCreated) {
        $sibRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $SiblingRoot)
        if ($sibRes.ExitCode -eq 0) {
            throw "Failed Test (sibling containment): installer did not refuse an external destination symlink."
        }
        if (-not ([System.IO.File]::ReadAllText($victimPath)).Contains('PRECIOUS SIBLING FILE')) {
            throw "Failed Test (sibling containment): external symlink target was modified."
        }
    }

    # Test 2: Successful replacement in an LF file
    $lfAgentsPath = Join-Path $LfRoot "AGENTS.md"
    $lfInitialContent = "Header LF`n`nKeep content before.`n`n<!-- PROMPTKIT_START -->`nold directive`n<!-- PROMPTKIT_END -->`n`nKeep content after."
    [System.IO.File]::WriteAllText($lfAgentsPath, $lfInitialContent, $utf8NoBom)

    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $LfRoot)
    $lfUpdated = [System.IO.File]::ReadAllText($lfAgentsPath, [System.Text.Encoding]::UTF8)

    if (-not $lfUpdated.Contains('## PromptKit OS: Engineering Operating System')) {
        throw "Failed Test 2 (LF): New directive content was not injected."
    }
    $lfLines = $lfUpdated -split "\r?\n"
    $lfStartCount = @($lfLines | Where-Object { $_ -eq '<!-- PROMPTKIT_START -->' }).Count
    if ($lfStartCount -ne 1) {
        throw "Failed Test 2 (LF): Expected 1 PROMPTKIT_START marker, found ${lfStartCount}."
    }

    # Test 4: Duplicate START markers fail and preserve file
    $dupStartPath = Join-Path $DupStartRoot "AGENTS.md"
    $dupStartContent = "Header`r`n<!-- PROMPTKIT_START -->`r`nBlock 1`r`n<!-- PROMPTKIT_START -->`r`nBlock 2`r`n<!-- PROMPTKIT_END -->"
    [System.IO.File]::WriteAllText($dupStartPath, $dupStartContent, $utf8NoBom)
    $dupStartHashBefore = (Get-FileHash -Path $dupStartPath -Algorithm SHA256).Hash

    $failedDupStart = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $DupStartRoot)
        if ($p.ExitCode -ne 0) { $failedDupStart = $true }
    } catch {
        $failedDupStart = $true
    }
    if (-not $failedDupStart) {
        throw "Failed Test 4: Expected duplicate START markers to fail loudly."
    }
    $dupStartHashAfter = (Get-FileHash -Path $dupStartPath -Algorithm SHA256).Hash
    if ($dupStartHashBefore -ne $dupStartHashAfter) {
        throw "Failed Test 4: File was modified despite duplicate START failure."
    }

    # Test 5: Duplicate END markers fail and preserve file
    $dupEndPath = Join-Path $DupEndRoot "AGENTS.md"
    $dupEndContent = "Header`r`n<!-- PROMPTKIT_START -->`r`nBlock 1`r`n<!-- PROMPTKIT_END -->`r`n<!-- PROMPTKIT_END -->"
    [System.IO.File]::WriteAllText($dupEndPath, $dupEndContent, $utf8NoBom)
    $dupEndHashBefore = (Get-FileHash -Path $dupEndPath -Algorithm SHA256).Hash

    $failedDupEnd = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $DupEndRoot)
        if ($p.ExitCode -ne 0) { $failedDupEnd = $true }
    } catch {
        $failedDupEnd = $true
    }
    if (-not $failedDupEnd) {
        throw "Failed Test 5: Expected duplicate END markers to fail loudly."
    }
    $dupEndHashAfter = (Get-FileHash -Path $dupEndPath -Algorithm SHA256).Hash
    if ($dupEndHashBefore -ne $dupEndHashAfter) {
        throw "Failed Test 5: File was modified despite duplicate END failure."
    }

    # Test 6: Reversed END-before-START markers fail and preserve file
    $reversedPath = Join-Path $ReversedRoot "AGENTS.md"
    $reversedContent = "Header`r`n<!-- PROMPTKIT_END -->`r`nReversed body`r`n<!-- PROMPTKIT_START -->`r`nFooter"
    [System.IO.File]::WriteAllText($reversedPath, $reversedContent, $utf8NoBom)
    $reversedHashBefore = (Get-FileHash -Path $reversedPath -Algorithm SHA256).Hash

    $failedReversed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $ReversedRoot)
        if ($p.ExitCode -ne 0) { $failedReversed = $true }
    } catch {
        $failedReversed = $true
    }
    if (-not $failedReversed) {
        throw "Failed Test 6: Expected reversed END-before-START markers to fail loudly."
    }
    $reversedHashAfter = (Get-FileHash -Path $reversedPath -Algorithm SHA256).Hash
    if ($reversedHashBefore -ne $reversedHashAfter) {
        throw "Failed Test 6: File was modified despite reversed markers failure."
    }

    # Test 7: Incomplete marker blocks fail and preserve file
    $malformedPath = Join-Path $MalformedRoot "AGENTS.md"
    $malformedContent = "Header`r`n<!-- PROMPTKIT_START -->`r`nincomplete directive without end marker"
    [System.IO.File]::WriteAllText($malformedPath, $malformedContent, $utf8NoBom)
    $malformedHashBefore = (Get-FileHash -Path $malformedPath -Algorithm SHA256).Hash

    $failedMalformed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $MalformedRoot)
        if ($p.ExitCode -ne 0) { $failedMalformed = $true }
    } catch {
        $failedMalformed = $true
    }
    if (-not $failedMalformed) {
        throw "Failed Test 7: Expected incomplete marker block to fail loudly."
    }
    $malformedHashAfter = (Get-FileHash -Path $malformedPath -Algorithm SHA256).Hash
    if ($malformedHashBefore -ne $malformedHashAfter) {
        throw "Failed Test 7: File was modified despite incomplete marker failure."
    }

    # Test 9: UTF-8 content containing emoji and CJK characters survives update
    $utf8Path = Join-Path $Utf8Root "AGENTS.md"
    $utf8Content = "Header 🚀 🧪 漢字 テスト`r`n`r`n<!-- PROMPTKIT_START -->`r`nold directive`r`n<!-- PROMPTKIT_END -->`r`n`r`nFooter ✨ 祝日"
    [System.IO.File]::WriteAllText($utf8Path, $utf8Content, $utf8NoBom)

    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $Utf8Root)
    $utf8Updated = [System.IO.File]::ReadAllText($utf8Path, [System.Text.Encoding]::UTF8)

    if (-not $utf8Updated.Contains('🚀 🧪 漢字 テスト')) {
        throw "Failed Test 9: Emoji and CJK characters in header were corrupted or lost."
    }
    if (-not $utf8Updated.Contains('✨ 祝日')) {
        throw "Failed Test 9: Emoji and CJK characters in footer were corrupted or lost."
    }

    # Test 11: Directory-based target (.clinerules/ directory layout) creates/updates .clinerules/promptkit.md
    $DirLayoutRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "dirlayout") -Force).FullName
    $ClineDir = New-Item -ItemType Directory -Path (Join-Path $DirLayoutRoot ".clinerules") -Force
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $DirLayoutRoot)
    $clineTarget = Join-Path $ClineDir.FullName "promptkit.md"
    if (-not (Test-Path $clineTarget)) {
        throw "Failed Test 11: .clinerules/promptkit.md was not created when .clinerules is a directory."
    }
    $clineContent = [System.IO.File]::ReadAllText($clineTarget, [System.Text.Encoding]::UTF8)
    if (-not $clineContent.Contains('## PromptKit OS: Engineering Operating System')) {
        throw "Failed Test 11: .clinerules/promptkit.md does not contain expected directive."
    }

    # Test 12: Byte-for-byte idempotency on repeated initialization
    $IdempotentRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "idempotent") -Force).FullName
    $idempotentAgent = Join-Path $IdempotentRoot "AGENTS.md"
    [System.IO.File]::WriteAllText($idempotentAgent, "# User instructions`n`nKeep me.`n", $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $IdempotentRoot)
    $firstPassHash = (Get-FileHash -Path $idempotentAgent -Algorithm SHA256).Hash
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $IdempotentRoot)
    $secondPassHash = (Get-FileHash -Path $idempotentAgent -Algorithm SHA256).Hash
    if ($firstPassHash -ne $secondPassHash) {
        throw "Failed Test 12: Repeated initialization was not byte-idempotent (hash mismatch)."
    }

    # Test 13: --host=opencode on empty dir creates host file, keeps AGENTS.md, skips CLAUDE.md
    # (Probing is environment-dependent, so flag-driven paths are asserted here;
    # the single-hit probe rule is covered by the Bash twin with a hermetic PATH.)
    $HostSelRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "hostsel") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $HostSelRoot, '--host=opencode', '--balanced')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $opencodeRules = Join-Path $HostSelRoot ".opencode/rules.md"
    if (-not (Test-Path $opencodeRules)) {
        throw "Failed Test 13: .opencode/rules.md was not created for --host=opencode."
    }
    if (-not (Test-Path (Join-Path $HostSelRoot "AGENTS.md"))) {
        throw "Failed Test 13: AGENTS.md universal fallback was not created."
    }
    if (Test-Path (Join-Path $HostSelRoot "CLAUDE.md")) {
        throw "Failed Test 13: CLAUDE.md should not exist for an opencode-only selection."
    }
    $rulesContent = [System.IO.File]::ReadAllText($opencodeRules, [System.Text.Encoding]::UTF8)
    if (-not $rulesContent.Contains('## PromptKit OS: Engineering Operating System')) {
        throw "Failed Test 13: .opencode/rules.md does not contain the injected directive."
    }

    # Test 13b: --host=cursor writes the managed block into .cursorrules (Scenario 4)
    $CursorRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "cursorhost") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $CursorRoot, '--host=cursor', '--balanced')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $cursorRules = Join-Path $CursorRoot ".cursorrules"
    if (-not (Test-Path $cursorRules)) {
        throw "Failed Test 13b: .cursorrules was not created for --host=cursor."
    }
    $cursorContent = [System.IO.File]::ReadAllText($cursorRules, [System.Text.Encoding]::UTF8)
    if (-not $cursorContent.Contains('<!-- PROMPTKIT_START -->')) {
        throw "Failed Test 13b: .cursorrules does not contain the managed block."
    }

    # Test 13c: a multi-host install carries the managed block in every host file (Scenario 3)
    $MultiHostRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "multihost") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $MultiHostRoot, '--host=claude,cursor,opencode,gemini,windsurf,copilot,cline,trae,aider', '--balanced')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $multiHostFiles = @(
        "CLAUDE.md", ".cursorrules", ".opencode/rules.md", ".windsurfrules",
        ".github/copilot-instructions.md", ".clinerules/promptkit.md", ".traerules", "CONVENTIONS.md"
    )
    foreach ($rel in $multiHostFiles) {
        $path = Join-Path $MultiHostRoot $rel
        if (-not (Test-Path $path)) {
            throw "Failed Test 13c: multi-host install missing $rel."
        }
        $content = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
        if (($content.Split('<!-- PROMPTKIT_START -->').Count - 1) -ne 1) {
            throw "Failed Test 13c: managed block missing or duplicated in $rel."
        }
    }
    # Issue #764: the gemini host resolves to AGENTS.md, so a multi-host install must
    # not also write GEMINI.md — agy would inject the same directive twice.
    if (Test-Path (Join-Path $MultiHostRoot "GEMINI.md")) {
        throw "Failed Test 13c: multi-host install wrote GEMINI.md; the gemini host must resolve to AGENTS.md."
    }
    $agentsContent = [System.IO.File]::ReadAllText((Join-Path $MultiHostRoot "AGENTS.md"), [System.Text.Encoding]::UTF8)
    if (($agentsContent.Split('<!-- PROMPTKIT_START -->').Count - 1) -ne 1) {
        throw "Failed Test 13c: managed block missing or duplicated in AGENTS.md."
    }

    # Test 13d: --host=gemini alone resolves to AGENTS.md and writes no GEMINI.md (Issue #764)
    # The multi-host case above would still pass if a single-host install regressed, because the
    # gemini entry is one of nine; this asserts the direct case the bug actually shipped in.
    $GeminiHostRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "geminihost") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $GeminiHostRoot, '--host=gemini', '--balanced')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $geminiAgents = Join-Path $GeminiHostRoot "AGENTS.md"
    if (-not (Test-Path $geminiAgents)) {
        throw "Failed Test 13d: --host=gemini did not write AGENTS.md."
    }
    $geminiAgentsContent = [System.IO.File]::ReadAllText($geminiAgents, [System.Text.Encoding]::UTF8)
    if (($geminiAgentsContent.Split('<!-- PROMPTKIT_START -->').Count - 1) -ne 1) {
        throw "Failed Test 13d: --host=gemini wrote a missing or duplicated managed block in AGENTS.md."
    }
    if (Test-Path (Join-Path $GeminiHostRoot "GEMINI.md")) {
        throw "Failed Test 13d: --host=gemini wrote GEMINI.md; the gemini host must resolve to AGENTS.md."
    }

    # Test 13e: a PRE-EXISTING GEMINI.md must not be picked up as an injection target
    # (Issue #764 review). The scan used to list GEMINI.md among the candidate agent
    # files, so any project that already had one got the directive written into it on
    # every install — including an unmanaged file the user wrote themselves, which the
    # installer then described as "a managed block from an earlier install".
    $SeededRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "seededgemini") -Force).FullName
    $seededPath = Join-Path $SeededRoot "GEMINI.md"
    [System.IO.File]::WriteAllText($seededPath, "# My own gemini notes`n`nhand-written, never managed by PromptKit`n", $utf8NoBom)
    $seededBefore = (Get-FileHash -Path $seededPath -Algorithm SHA256).Hash
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $SeededRoot, '--host=gemini', '--balanced')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    if ((Get-FileHash -Path $seededPath -Algorithm SHA256).Hash -ne $seededBefore) {
        throw "Failed Test 13e: an unmanaged pre-existing GEMINI.md was modified by --host=gemini."
    }
    $seededContent = [System.IO.File]::ReadAllText($seededPath, [System.Text.Encoding]::UTF8)
    if ($seededContent.Contains('PROMPTKIT_START')) {
        throw "Failed Test 13e: an unmanaged pre-existing GEMINI.md received a managed block."
    }
    $seededAgents = [System.IO.File]::ReadAllText((Join-Path $SeededRoot "AGENTS.md"), [System.Text.Encoding]::UTF8)
    if (($seededAgents.Split('<!-- PROMPTKIT_START -->').Count - 1) -ne 1) {
        throw "Failed Test 13e: --host=gemini with a pre-existing GEMINI.md did not write exactly one block to AGENTS.md."
    }

    # Test 13f: a managed GEMINI.md from an earlier install is left alone too — it is
    # stale, not refreshed, so its old block must survive byte-for-byte.
    $LegacyRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "legacygemini") -Force).FullName
    $legacyPath = Join-Path $LegacyRoot "GEMINI.md"
    [System.IO.File]::WriteAllText($legacyPath, "<!-- PROMPTKIT_START -->`n## PromptKit OS`nstale directive from an earlier install`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    $legacyBefore = (Get-FileHash -Path $legacyPath -Algorithm SHA256).Hash
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $LegacyRoot, '--host=claude', '--balanced')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    if ((Get-FileHash -Path $legacyPath -Algorithm SHA256).Hash -ne $legacyBefore) {
        throw "Failed Test 13f: a legacy managed GEMINI.md was refreshed even though it is not a host target."
    }
    if (-not [System.IO.File]::ReadAllText($legacyPath, [System.Text.Encoding]::UTF8).Contains('stale directive from an earlier install')) {
        throw "Failed Test 13f: a legacy managed GEMINI.md lost its original block."
    }

    # Test 13g: the explicit --target escape hatch still reaches GEMINI.md.
    $TargetedRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "targetedgemini") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TargetedRoot, '--host=claude', '--balanced', '--target=GEMINI.md')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $targetedContent = [System.IO.File]::ReadAllText((Join-Path $TargetedRoot "GEMINI.md"), [System.Text.Encoding]::UTF8)
    if (($targetedContent.Split('<!-- PROMPTKIT_START -->').Count - 1) -ne 1) {
        throw "Failed Test 13g: --target=GEMINI.md no longer writes the managed block."
    }

    # Test 13h: a DIRECTORY named GEMINI.md must not fail the install. The migration
    # notice used Test-Path alone, so ReadAllText threw after every project file had
    # already been written, turning a completed install into exit 1.
    $DirGeminiRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "dirgemini") -Force).FullName
    New-Item -ItemType Directory -Path (Join-Path $DirGeminiRoot "GEMINI.md") -Force | Out-Null
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $dirRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $DirGeminiRoot, '--host=gemini', '--balanced')
        $dirGeminiExit = $dirRes.ExitCode
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    if ($dirGeminiExit -ne 0) {
        throw "Failed Test 13h: a directory named GEMINI.md failed the install (exit $dirGeminiExit)."
    }
    $dirGeminiAgents = [System.IO.File]::ReadAllText((Join-Path $DirGeminiRoot "AGENTS.md"), [System.Text.Encoding]::UTF8)
    if (($dirGeminiAgents.Split('<!-- PROMPTKIT_START -->').Count - 1) -ne 1) {
        throw "Failed Test 13h: a directory named GEMINI.md prevented the AGENTS.md install."
    }

    # Test 14: --add-host injects exactly once; pre-existing content preserved
    $AddHostRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "addhost") -Force).FullName
    [System.IO.File]::WriteAllText((Join-Path $AddHostRoot "AGENTS.md"), "# Mine`n", $utf8NoBom)
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $AddHostRoot, '--balanced')
        $beforeHash = (Get-FileHash -Path (Join-Path $AddHostRoot "AGENTS.md") -Algorithm SHA256).Hash
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $AddHostRoot, '--balanced', '--add-host=claude')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $claudePath = Join-Path $AddHostRoot "CLAUDE.md"
    if (-not (Test-Path $claudePath)) {
        throw "Failed Test 14: CLAUDE.md was not created by --add-host=claude."
    }
    $afterHash = (Get-FileHash -Path (Join-Path $AddHostRoot "AGENTS.md") -Algorithm SHA256).Hash
    if ($beforeHash -ne $afterHash) {
        throw "Failed Test 14: pre-existing AGENTS.md changed during --add-host."
    }
    $claudeBlocks = ([regex]::Matches([System.IO.File]::ReadAllText($claudePath, [System.Text.Encoding]::UTF8), "PROMPTKIT_START")).Count
    if ($claudeBlocks -ne 1) {
        throw "Failed Test 14: CLAUDE.md should contain exactly one directive block."
    }

    # Test 15: --target custom path is idempotent; traversal and unknown hosts rejected
    $TargetRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "customtarget") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TargetRoot, '--balanced', '--target=docs/AI.md')
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TargetRoot, '--balanced', '--target=docs/AI.md')
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    $aiPath = Join-Path $TargetRoot "docs/AI.md"
    if (-not (Test-Path $aiPath)) {
        throw "Failed Test 15: docs/AI.md was not created by --target."
    }
    $aiBlocks = ([regex]::Matches([System.IO.File]::ReadAllText($aiPath, [System.Text.Encoding]::UTF8), "PROMPTKIT_START")).Count
    if ($aiBlocks -ne 1) {
        throw "Failed Test 15: docs/AI.md should contain exactly one directive block after re-runs."
    }
    $evilRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TargetRoot, '--target=../evil')
    if ($evilRes.ExitCode -eq 0) {
        throw "Failed Test 15: traversal --target=../evil was accepted; expected rejection."
    }
    # Test 15b: a file path is rejected as the project root (-PathType Container parity with init.sh -d).
    $plainFile = Join-Path $TestRoot "plainfile.txt"
    [System.IO.File]::WriteAllText($plainFile, "placeholder", $utf8NoBom)
    $fileRootRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $plainFile)
    if ($fileRootRes.ExitCode -eq 0) {
        throw "Failed Test 15b: a file path was accepted as the project root; expected rejection."
    }
    # Test 15c: '..' inside a legitimate filename is accepted (segment matching, not substring).
    $dotdotRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "dotdotname") -Force).FullName
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $dotdotRoot, '--balanced', '--target=docs/v1..v2.md')
    $dotdotPath = Join-Path $dotdotRoot "docs/v1..v2.md"
    if (-not (Test-Path -LiteralPath $dotdotPath)) {
        throw "Failed Test 15c: docs/v1..v2.md was not created by --target (substring '..' rejection is too broad)."
    }
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $dotdotRoot, '--balanced', '--target=docs/v1..v2.md')
    $dotdotBlocks = ([regex]::Matches([System.IO.File]::ReadAllText($dotdotPath, [System.Text.Encoding]::UTF8), "PROMPTKIT_START")).Count
    if ($dotdotBlocks -ne 1) {
        throw "Failed Test 15c: docs/v1..v2.md should contain exactly one directive block after re-runs."
    }
    # Test 15d: trailing '..' segment and -Target parameter binding are both rejected.
    $trailRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TargetRoot, '--target=docs/..')
    if ($trailRes.ExitCode -eq 0) {
        throw "Failed Test 15d: trailing --target=docs/.. was accepted; expected rejection."
    }
    $bindRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TargetRoot, '-Target', '..\outside.md')
    if ($bindRes.ExitCode -eq 0) {
        throw "Failed Test 15d: -Target parameter binding bypassed the '..' check; expected rejection."
    }

    # Test 15f: an unknown flag fails closed before any file is created (AC-1).
    $parserUnknownRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "parser_unknown_flag") -Force).FullName
    $parserUnknownRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('--unknown-flag', '-ProjectRoot', $parserUnknownRoot)
    $parserUnknownOutput = $parserUnknownRes.Output
    if ($parserUnknownRes.ExitCode -ne 1) {
        throw "Failed Test 15f: --unknown-flag should exit 1, got $($parserUnknownRes.ExitCode)."
    }
    if (-not $parserUnknownOutput.Contains('Unknown flag: --unknown-flag')) {
        throw "Failed Test 15f: --unknown-flag did not name the rejected flag."
    }
    if (@(Get-ChildItem -LiteralPath $parserUnknownRoot -Force).Count -ne 0) {
        throw "Failed Test 15f: --unknown-flag created files in the project root."
    }

    # Test 15g: an unknown tracking value fails closed instead of installing (AC-1).
    $parserTrackingRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "parser_unknown_tracking") -Force).FullName
    $parserTrackingRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $parserTrackingRoot, '--tracking=invalid')
    $parserTrackingOutput = $parserTrackingRes.Output
    if ($parserTrackingRes.ExitCode -ne 1) {
        throw "Failed Test 15g: --tracking=invalid should exit 1, got $($parserTrackingRes.ExitCode)."
    }
    if (-not $parserTrackingOutput.Contains('Unknown tracking: invalid (use local|github|jira|linear)')) {
        throw "Failed Test 15g: --tracking=invalid did not report the valid choices."
    }
    if (@(Get-ChildItem -LiteralPath $parserTrackingRoot -Force).Count -ne 0) {
        throw "Failed Test 15g: --tracking=invalid created files in the project root."
    }

    # Test 15h: two positional project roots fail closed instead of installing (AC-1).
    $parserMultiA = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "parser_multi_a") -Force).FullName
    $parserMultiB = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "parser_multi_b") -Force).FullName
    $parserMultiRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @($parserMultiA, $parserMultiB)
    $parserMultiOutput = $parserMultiRes.Output
    if ($parserMultiRes.ExitCode -ne 1) {
        throw "Failed Test 15h: two project roots should exit 1, got $($parserMultiRes.ExitCode)."
    }
    if (-not $parserMultiOutput.Contains('Multiple project roots provided:')) {
        throw "Failed Test 15h: two project roots did not report the conflict."
    }
    if (@(Get-ChildItem -LiteralPath $parserMultiA -Force).Count -ne 0) {
        throw "Failed Test 15h: the first project root was mutated."
    }
    if (@(Get-ChildItem -LiteralPath $parserMultiB -Force).Count -ne 0) {
        throw "Failed Test 15h: the second project root was mutated."
    }

    # Test 15i: -Help and --help are byte-identical and document every option (AC-1).
    $helpLongRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-Help')
    $helpLong = $helpLongRes.Output
    $helpLongExit = $helpLongRes.ExitCode
    $helpDoubleDashRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('--help')
    $helpDoubleDash = $helpDoubleDashRes.Output
    $helpDoubleDashExit = $helpDoubleDashRes.ExitCode
    if ($helpLongExit -ne 0 -or $helpDoubleDashExit -ne 0) {
        throw "Failed Test 15i: help should exit 0, got -Help=$helpLongExit and --help=$helpDoubleDashExit."
    }
    if ($helpLong -ne $helpDoubleDash) {
        throw "Failed Test 15i: -Help and --help output differ."
    }
    foreach ($helpOption in @('--lite', '--balanced', '--turbo', '--experimental', '--tracking=', '--host=', '--add-host=', '--reconfigure', '--target=', '--help')) {
        if (-not $helpLong.Contains($helpOption)) {
            throw "Failed Test 15i: help omits $helpOption."
        }
    }
    if (-not $helpLong.Contains('Usage: .\init.ps1 [options] [project-root]')) {
        throw "Failed Test 15i: help omits the usage line."
    }
    # Test 15e: PROMPTKIT.md is byte-idempotent across re-runs. The profile/tracking/
    # projection split-filter-append passes used to keep the split's trailing empty
    # element and grow one blank line per pass per rerun; smoke.sh §3 compares
    # PROMPTKIT.md byte-for-byte between the courier and canonical doors, so the
    # accumulation broke the windows release leg on the first real tag.
    $profileRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "profileidempotent") -Force).FullName
    $env:PROMPTKIT_NO_INTERACTIVE = "1"
    try {
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $profileRoot, '--balanced')
        $profileFirst = [System.IO.File]::ReadAllBytes((Join-Path $profileRoot "PROMPTKIT.md"))
        $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $profileRoot, '--balanced')
        $profileSecond = [System.IO.File]::ReadAllBytes((Join-Path $profileRoot "PROMPTKIT.md"))
    } finally {
        Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue
    }
    if (-not $profileFirst -or -not $profileSecond) {
        throw "Failed Test 15e: PROMPTKIT.md was not created by init.ps1."
    }
    if ([System.Convert]::ToBase64String($profileFirst) -ne [System.Convert]::ToBase64String($profileSecond)) {
        throw "Failed Test 15e: PROMPTKIT.md changed across re-runs (trailing-newline split accumulation)."
    }
    # Test 16: Inline marker example in preamble survives update without deletion of intervening user prose
    $InlineRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "inlineexample") -Force).FullName
    $inlineAgent = Join-Path $InlineRoot "AGENTS.md"
    $inlineInitial = "# Project Instructions`n`nNote: do not remove <!-- PROMPTKIT_START --> manually.`n`nIntervening critical user prose that must be preserved.`n`n<!-- PROMPTKIT_START -->`nold directive`n<!-- PROMPTKIT_END -->`n`nTrailing footer prose."
    [System.IO.File]::WriteAllText($inlineAgent, $inlineInitial, $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $InlineRoot)
    $inlineUpdated = [System.IO.File]::ReadAllText($inlineAgent, [System.Text.Encoding]::UTF8)
    if (-not $inlineUpdated.Contains("Note: do not remove <!-- PROMPTKIT_START --> manually.")) {
        throw "Failed Test 16: Inline marker example in user preamble was deleted or corrupted."
    }
    if (-not $inlineUpdated.Contains("Intervening critical user prose that must be preserved.")) {
        throw "Failed Test 16: Intervening user prose between inline marker example and managed block was deleted."
    }
    if (-not $inlineUpdated.Contains("Trailing footer prose.")) {
        throw "Failed Test 16: Trailing footer prose was lost."
    }

    # Test 17: Directive block at the very beginning of the file (startIndex == 0)
    $StartZeroRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "startzero") -Force).FullName
    $startZeroAgent = Join-Path $StartZeroRoot "AGENTS.md"
    $startZeroInitial = "<!-- PROMPTKIT_START -->`nold directive`n<!-- PROMPTKIT_END -->`n`nUser postamble content."
    [System.IO.File]::WriteAllText($startZeroAgent, $startZeroInitial, $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $StartZeroRoot)
    $startZeroUpdated = [System.IO.File]::ReadAllText($startZeroAgent, [System.Text.Encoding]::UTF8)
    if (-not $startZeroUpdated.StartsWith("<!-- PROMPTKIT_START -->")) {
        throw "Failed Test 17: Block starting at line 0 was not placed at beginning of updated file."
    }
    if (-not $startZeroUpdated.Contains("User postamble content.")) {
        throw "Failed Test 17: Postamble content lost when directive block is at line 0."
    }

    # Test 18: Directive block at the very end of the file with no trailing newline
    $EndNoNlRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "endnonl") -Force).FullName
    $endNoNlAgent = Join-Path $EndNoNlRoot "AGENTS.md"
    $endNoNlInitial = "User preamble content.`n`n<!-- PROMPTKIT_START -->`nold directive`n<!-- PROMPTKIT_END -->"
    [System.IO.File]::WriteAllText($endNoNlAgent, $endNoNlInitial, $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $EndNoNlRoot)
    $endNoNlUpdated = [System.IO.File]::ReadAllText($endNoNlAgent, [System.Text.Encoding]::UTF8)
    if (-not $endNoNlUpdated.Contains("User preamble content.")) {
        throw "Failed Test 18: Preamble content lost when directive block is at end of file."
    }
    if (-not $endNoNlUpdated.EndsWith("<!-- PROMPTKIT_END -->")) {
        throw "Failed Test 18: File ending without newline gained unintended trailing characters."
    }

    # Test 19: Mixed line endings (CRLF preamble, LF footer) preserve exact original terminator bytes
    $MixedEolRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "mixedeol") -Force).FullName
    $mixedAgent = Join-Path $MixedEolRoot "AGENTS.md"
    $preambleCrlf = "Header CRLF`r`nMore header`r`n"
    $footerLf = "`nFooter with LF separator`n"
    $mixedInitial = $preambleCrlf + "<!-- PROMPTKIT_START -->`r`nold directive`r`n<!-- PROMPTKIT_END -->" + $footerLf
    [System.IO.File]::WriteAllText($mixedAgent, $mixedInitial, $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $MixedEolRoot)
    $mixedUpdated = [System.IO.File]::ReadAllText($mixedAgent, [System.Text.Encoding]::UTF8)
    if (-not $mixedUpdated.StartsWith($preambleCrlf)) {
        throw "Failed Test 19: CRLF preamble was altered during mixed-EOL update."
    }
    if (-not $mixedUpdated.EndsWith($footerLf)) {
        throw "Failed Test 19: LF footer separator was altered (e.g. converted to CRLF) during mixed-EOL update."
    }

    # Test 20: Markers indented with Unicode whitespace (non-breaking space) are updated without creating duplicates
    $NbspRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "nbsp") -Force).FullName
    $nbspAgent = Join-Path $NbspRoot "AGENTS.md"
    $nbsp = [char]0x00A0
    $nbspInitial = "Header`n${nbsp}${nbsp}<!-- PROMPTKIT_START -->`nold directive`n${nbsp}<!-- PROMPTKIT_END -->`nFooter`n"
    [System.IO.File]::WriteAllText($nbspAgent, $nbspInitial, $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $NbspRoot)
    $nbspUpdated = [System.IO.File]::ReadAllText($nbspAgent, [System.Text.Encoding]::UTF8)
    $startCount = ([regex]::Matches($nbspUpdated, "PROMPTKIT_START")).Count
    $endCount = ([regex]::Matches($nbspUpdated, "PROMPTKIT_END")).Count
    if ($startCount -ne 1 -or $endCount -ne 1) {
        throw "Failed Test 20: Unicode whitespace indented markers resulted in duplicate directive blocks (start=$startCount, end=$endCount)."
    }
    if (-not $nbspUpdated.Contains("Header`n") -or -not $nbspUpdated.EndsWith("Footer`n")) {
        throw "Failed Test 20: Header or footer was corrupted during Unicode indented marker update."
    }

    # Test 21: Orphan marker with Unicode whitespace is rejected loudly and preserves file
    $OrphanNbspRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "orphannbsp") -Force).FullName
    $orphanNbspAgent = Join-Path $OrphanNbspRoot "AGENTS.md"
    $orphanInitial = "Header`n${nbsp}<!-- PROMPTKIT_START -->`nOrphan body without end marker`n"
    [System.IO.File]::WriteAllText($orphanNbspAgent, $orphanInitial, $utf8NoBom)
    $orphanHashBefore = (Get-FileHash -Path $orphanNbspAgent -Algorithm SHA256).Hash
    $failedOrphan = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $OrphanNbspRoot)
        if ($p.ExitCode -ne 0) { $failedOrphan = $true }
    } catch {
        $failedOrphan = $true
    }
    if (-not $failedOrphan) {
        throw "Failed Test 21: Expected orphan Unicode-indented marker to be rejected loudly."
    }
    $orphanHashAfter = (Get-FileHash -Path $orphanNbspAgent -Algorithm SHA256).Hash
    if ($orphanHashBefore -ne $orphanHashAfter) {
        throw "Failed Test 21: File was modified despite orphan Unicode-indented marker failure."
    }

    # Test 22: Destination escape containment and relay link resolution (F04 - P2, R3 - P2)
    $EscapeRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "escape_project") -Force).FullName
    $OutsideDir = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "outside") -Force).FullName
    $secretFile = Join-Path $OutsideDir "secret.md"
    [System.IO.File]::WriteAllText($secretFile, "sensitive external content", $utf8NoBom)
    $escapeFailed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-Target', '../outside/secret.md', '-ProjectRoot', $EscapeRoot)
        if ($p.ExitCode -ne 0) { $escapeFailed = $true }
    } catch {
        $escapeFailed = $true
    }
    if (-not $escapeFailed) {
        throw "Failed Test 22: Escaping target was accepted; expected rejection."
    }
    if ([System.IO.File]::ReadAllText($secretFile, [System.Text.Encoding]::UTF8) -ne "sensitive external content") {
        throw "Failed Test 22: External file was modified despite escape rejection."
    }

    # Relay symlink escape (R3 - P2)
    $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
    $relayDir = Join-Path $EscapeRoot "relay"
    New-Item -ItemType $linkType -Path $relayDir -Target $OutsideDir | Out-Null
    $relayFailed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-Target', 'relay/secret.md', '-ProjectRoot', $EscapeRoot)
        if ($p.ExitCode -ne 0) { $relayFailed = $true }
    } catch {
        $relayFailed = $true
    }
    if (-not $relayFailed) {
        throw "Failed Test 22: Relay link destination escaping project was accepted; expected rejection."
    }

    # Test 23: Multiple custom targets with spaces, brackets, literal commas, and rejected overlaps (F06, R6, R7, R8)
    $SpacesRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "spaces_and_globs") -Force).FullName
    New-Item -ItemType Directory -Path (Join-Path $SpacesRoot "docs") -Force | Out-Null
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $SpacesRoot, '--target=docs/path with spaces/custom instructions.md', '--target=docs/[special-rules]/ai.md')
    $spacedTarget = Join-Path $SpacesRoot "docs/path with spaces/custom instructions.md"
    $globTarget = Join-Path $SpacesRoot "docs/[special-rules]/ai.md"
    if (-not (Test-Path -LiteralPath $spacedTarget)) {
        throw "Failed Test 23: Target with spaces was not created."
    }
    if (-not (Test-Path -LiteralPath $globTarget)) {
        throw "Failed Test 23: Target with glob characters [special-rules] was not created."
    }
    $spacedContent = [System.IO.File]::ReadAllText($spacedTarget, [System.Text.Encoding]::UTF8)
    if (-not $spacedContent.Contains("<!-- PROMPTKIT_START -->")) {
        throw "Failed Test 23: Target with spaces missing directive."
    }
    $globContent = [System.IO.File]::ReadAllText($globTarget, [System.Text.Encoding]::UTF8)
    if (-not $globContent.Contains("<!-- PROMPTKIT_START -->")) {
        throw "Failed Test 23: Target with glob characters missing directive."
    }

    # Verify native PowerShell array with spaces, brackets, and literal comma filename (R8 - P2)
    $DirectRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "direct_targets") -Force).FullName
    & $initScriptPath -ProjectRoot $DirectRoot -Target "docs/path with spaces/custom2.md","docs/[bracket-dir]/ai2.md","docs/AI,Rules.md" | Out-Null
    $directSpaced = Join-Path $DirectRoot "docs/path with spaces/custom2.md"
    $directGlob = Join-Path $DirectRoot "docs/[bracket-dir]/ai2.md"
    $directComma = Join-Path $DirectRoot "docs/AI,Rules.md"
    if (-not (Test-Path -LiteralPath $directSpaced)) {
        throw "Failed Test 23: Direct -Target with spaces was not created."
    }
    if (-not (Test-Path -LiteralPath $directGlob)) {
        throw "Failed Test 23: Direct -Target with glob characters was not created."
    }
    if (-not (Test-Path -LiteralPath $directComma)) {
        throw "Failed Test 23: Direct -Target with literal comma was not created."
    }

    # Verify managed target overlap rejection (R6 - P2)
    $managedFailed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-Target', 'PROMPTKIT.md', '-ProjectRoot', $SpacesRoot)
        if ($p.ExitCode -ne 0) { $managedFailed = $true }
    } catch {
        $managedFailed = $true
    }
    if (-not $managedFailed) {
        throw "Failed Test 23: Target overlapping with PROMPTKIT.md was accepted; expected rejection."
    }

    # Verify directory target rejection (R7 - P2)
    $dirFailed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-Target', 'docs', '-ProjectRoot', $SpacesRoot)
        if ($p.ExitCode -ne 0) { $dirFailed = $true }
    } catch {
        $dirFailed = $true
    }
    if (-not $dirFailed) {
        throw "Failed Test 23: Directory target was accepted; expected rejection."
    }

    # Test 24: Cline existing file layout, update, and -AddHost cline rerun (F05 - P2)
    $ClineRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "cline_file_layout") -Force).FullName
    $clineFile = Join-Path $ClineRoot ".clinerules"
    $clineInitial = "# Cline instructions`n<!-- PROMPTKIT_START -->`nold directive`n<!-- PROMPTKIT_END -->`n"
    [System.IO.File]::WriteAllText($clineFile, $clineInitial, $utf8NoBom)
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $ClineRoot, '-AddHost', 'cline')
    if (-not (Test-Path -LiteralPath $clineFile -PathType Leaf)) {
        throw "Failed Test 24: .clinerules should remain a leaf file."
    }
    $clineUpdated = [System.IO.File]::ReadAllText($clineFile, [System.Text.Encoding]::UTF8)
    if (-not $clineUpdated.Contains("# Cline instructions") -or -not $clineUpdated.Contains("## PromptKit OS: Engineering Operating System")) {
        throw "Failed Test 24: .clinerules was not safely updated."
    }

    # Test 25: Transactional atomicity: pre-validation and commit-time rollback (F07 - P2, R5 - P2)
    $TxRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "transactional_preservation") -Force).FullName
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TxRoot, '-Profile', 'lite')
    $txProfile = Join-Path $TxRoot "PROMPTKIT.md"
    $txAgents = Join-Path $TxRoot "AGENTS.md"
    $txClaude = Join-Path $TxRoot "CLAUDE.md"
    $claudeReversed = "# Claude instructions`n<!-- PROMPTKIT_END -->`nreversed body`n<!-- PROMPTKIT_START -->`n"
    [System.IO.File]::WriteAllText($txClaude, $claudeReversed, $utf8NoBom)

    $profileHashBefore = (Get-FileHash -Path $txProfile -Algorithm SHA256).Hash
    $agentsHashBefore = (Get-FileHash -Path $txAgents -Algorithm SHA256).Hash
    $claudeHashBefore = (Get-FileHash -Path $txClaude -Algorithm SHA256).Hash

    $txFailed = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TxRoot, '-Profile', 'balanced')
        if ($p.ExitCode -ne 0) { $txFailed = $true }
    } catch {
        $txFailed = $true
    }
    if (-not $txFailed) {
        throw "Failed Test 25: Expected update with malformed target to fail."
    }

    $profileHashAfter = (Get-FileHash -Path $txProfile -Algorithm SHA256).Hash
    $agentsHashAfter = (Get-FileHash -Path $txAgents -Algorithm SHA256).Hash
    $claudeHashAfter = (Get-FileHash -Path $txClaude -Algorithm SHA256).Hash

    if ($profileHashBefore -ne $profileHashAfter) {
        throw "Failed Test 25: PROMPTKIT.md was modified despite transaction failure."
    }
    if ($agentsHashBefore -ne $agentsHashAfter) {
        throw "Failed Test 25: AGENTS.md was modified despite transaction failure."
    }
    if ($claudeHashBefore -ne $claudeHashAfter) {
        throw "Failed Test 25: CLAUDE.md was modified despite transaction failure."
    }
    $txProfContent = [System.IO.File]::ReadAllText($txProfile, [System.Text.Encoding]::UTF8)
    if (-not $txProfContent.Contains("profile: lite")) {
        throw "Failed Test 25: PROMPTKIT.md profile changed from lite."
    }

    # Part B: Commit-time write failure rollback (R5 - P2)
    Remove-Item -LiteralPath $txClaude -Force
    $readonlyTarget = Join-Path $TxRoot "readonly_target.md"
    [System.IO.File]::WriteAllText($readonlyTarget, "# Readonly target`n", $utf8NoBom)
    (Get-Item -LiteralPath $readonlyTarget).IsReadOnly = $true

    $agentsHashPre = (Get-FileHash -Path $txAgents -Algorithm SHA256).Hash
    $profileHashPre = (Get-FileHash -Path $txProfile -Algorithm SHA256).Hash

    $commitFail = $false
    try {
        $p = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $TxRoot, '-Profile', 'balanced', '-Target', 'readonly_target.md')
        if ($p.ExitCode -ne 0) { $commitFail = $true }
    } catch {
        $commitFail = $true
    }
    (Get-Item -LiteralPath $readonlyTarget).IsReadOnly = $false
    if (-not $commitFail) {
        throw "Failed Test 25: Expected commit-time write failure on readonly target to fail."
    }
    $agentsHashPost = (Get-FileHash -Path $txAgents -Algorithm SHA256).Hash
    $profileHashPost = (Get-FileHash -Path $txProfile -Algorithm SHA256).Hash
    if ($agentsHashPre -ne $agentsHashPost) {
        throw "Failed Test 25: AGENTS.md was modified despite commit-time write failure."
    }
    if ($profileHashPre -ne $profileHashPost) {
        throw "Failed Test 25: PROMPTKIT.md was modified despite commit-time write failure."
    }
    if (-not ([System.IO.File]::ReadAllText($txProfile, [System.Text.Encoding]::UTF8)).Contains("profile: lite")) {
        throw "Failed Test 25: PROMPTKIT.md did not roll back to lite profile."
    }

    # Test 26: Explicit -Profile balanced parameter overrides installed profile: lite in PROMPTKIT.md (F08 - P2)
    $OverrideRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "override_profile") -Force).FullName
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $OverrideRoot, '-Profile', 'lite')
    $overrideProfile = Join-Path $OverrideRoot "PROMPTKIT.md"
    $prof1 = [System.IO.File]::ReadAllText($overrideProfile, [System.Text.Encoding]::UTF8)
    if (-not $prof1.Contains("profile: lite")) {
        throw "Failed Test 26: Initial profile was not lite."
    }
    $null = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $OverrideRoot, '-Profile', 'balanced')
    $prof2 = [System.IO.File]::ReadAllText($overrideProfile, [System.Text.Encoding]::UTF8)
    if (-not $prof2.Contains("profile: balanced")) {
        throw "Failed Test 26: Explicit -Profile balanced failed to override installed profile: lite."
    }
    }

    # Pre-stage the engine kit surface once (~170 files instead of ~3,300 repo
    # files across docs/, benchmarks/, examples/, scripts/tests/) so the 36
    # New-AssertKitCopy calls copy only what the installer and assertions read.
    $script:AssertKitMaster = $null
    function New-AssertKitCopy {
        param([string]$Destination)
        if ($null -eq $script:AssertKitMaster -or -not (Test-Path -LiteralPath $script:AssertKitMaster)) {
            $master = Join-Path $TestRoot '_assert_kit_master'
            New-Item -ItemType Directory -Path $master -Force | Out-Null
            Get-ChildItem -LiteralPath $RepoRoot -File -Force |
                Where-Object { $_.Name -ne '.git' } |
                ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $master $_.Name) -Force }
            Get-ChildItem -LiteralPath $RepoRoot -Directory -Force |
                Where-Object { $_.Name -notin @('.git', '.codegraph', 'docs', 'benchmarks', 'examples', 'scripts') } |
                ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $master -Recurse -Force }
            $scriptsDst = Join-Path $master 'scripts'
            New-Item -ItemType Directory -Path $scriptsDst -Force | Out-Null
            Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'scripts') -Force |
                Where-Object { $_.Name -ne 'tests' } |
                ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $scriptsDst -Recurse -Force }
            Get-ChildItem -LiteralPath $master -Filter '.git' -Force -Recurse -ErrorAction SilentlyContinue |
                Sort-Object -Property { $_.FullName.Length } -Descending |
                ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force }
            $script:AssertKitMaster = $master
        }
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        Copy-Item -Path (Join-Path $script:AssertKitMaster '*') -Destination $Destination -Recurse -Force
    }

    # The installer and the install-door assert both print a recovery command,
    # and these tests EXECUTE it instead of matching it. Six review rounds each
    # found a new defect in a hand-written recovery string that a test only
    # pattern-matched, so the subject here is the command's effect: run the
    # printed line verbatim and assert the resulting submodule state.
    function Get-PrintedRecoveryCommand {
        param([string]$Output)
        foreach ($line in ($Output -split "`n")) {
            $trimmed = $line.TrimEnd("`r")
            if ($trimmed.StartsWith('   Restore it in place: ')) {
                return $trimmed.Substring('   Restore it in place: '.Length).Trim()
            }
        }
        return ''
    }

    # The assert prints its command inside a prose remedy, so pull the command
    # out of the sentence rather than restating it here.
    function Get-PrintedAssertRecoveryCommand {
        param([string]$Output)
        # Double-quoted on purpose: in a single-quoted string `r and `n are
        # literal characters, so the class would exclude the letters r and n and
        # truncate the match at the "r" in ".promptkit".
        $match = [regex]::Match($Output, "git submodule update --init --force [^,`r`n]*")
        if ($match.Success) { return $match.Value.Trim() }
        return ''
    }

    # Run the printed command from the project root. GIT_ALLOW_PROTOCOL=file lets
    # a fixture submodule whose origin is a local path be fetched without
    # weakening the fixture's own configuration.
    function Invoke-RecoveryCommand {
        param([string]$HostPath, [string]$Command)
        # Run the printed line as a real child process with the project root as
        # its working directory. Push-Location is not enough: it moves the
        # PowerShell provider location, while a child process inherits the
        # PROCESS working directory, so a nested invocation would run in the
        # wrong tree and silently restore nothing.
        $words = $Command -split '\s+'
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $words[0]
        $psi.Arguments = ($words[1..($words.Count - 1)] -join ' ')
        $psi.WorkingDirectory = $HostPath
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.EnvironmentVariables['GIT_ALLOW_PROTOCOL'] = 'file'
        $proc = [System.Diagnostics.Process]::Start($psi)
        $null = $proc.StandardOutput.ReadToEnd()
        $null = $proc.StandardError.ReadToEnd()
        $proc.WaitForExit()
        return $proc.ExitCode
    }

    # The first column of "git submodule status": ' ' in sync, '-' not
    # initialized, '+' drifted, 'U' conflicted.
    function Get-SubmodulePrefix {
        param([string]$HostPath)
        $out = & git -C $HostPath submodule status -- .promptkit 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $out) { return '' }
        $first = [string]($out | Select-Object -First 1)
        if ($first.Length -eq 0) { return '' }
        return $first.Substring(0, 1)
    }

    function Invoke-InitAssert {
        param([string]$InitPath, [string]$ProjectPath, [string]$InstallProfile = 'balanced', [string[]]$ExtraArgs = @())
        $toks = @('-Profile', $InstallProfile, '-ProjectRoot', $ProjectPath) + $ExtraArgs
        return (Invoke-InitInProcess -ScriptPath $InitPath -ArgTokens $toks)
    }

    # Stage a COMPLETE kit at <project>/.promptkit: the installer plus every row
    # of scripts/setup-assert-files.txt. That manifest is the single definition
    # of a complete kit - the installer reads it to decide whether a staged copy
    # is usable, and scripts/check-setup-assert.ps1 validates the same rows - so
    # the fixtures derive the staged set from it instead of hard-coding a second
    # list that could drift out of step with the installer.
    function Add-CompleteKitStage {
        param([string]$ProjectPath, [string]$KitPath)
        $stagedRoot = Join-Path $ProjectPath '.promptkit'
        New-Item -ItemType Directory -Path $stagedRoot -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $KitPath 'init.ps1') -Destination (Join-Path $stagedRoot 'init.ps1') -Force
        foreach ($row in [System.IO.File]::ReadAllLines((Join-Path $KitPath 'scripts/setup-assert-files.txt'))) {
            $line = $row.Trim()
            if ($line -eq '' -or $line.StartsWith('#')) { continue }
            $parts = $line.Split('|')
            $rel = $parts[0].Trim()
            $kind = $parts[1].Trim()
            $source = Join-Path $KitPath $rel
            $target = Join-Path $stagedRoot $rel
            if ($kind -eq 'dir') {
                New-Item -ItemType Directory -Path $target -Force | Out-Null
                Copy-Item -Path (Join-Path $source '*') -Destination $target -Recurse -Force
            } else {
                New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
                Copy-Item -LiteralPath $source -Destination $target -Force
            }
        }
    }

    $savedNoInteractive = $env:PROMPTKIT_NO_INTERACTIVE
    $savedNoPreflight = $env:PROMPTKIT_NO_PREFLIGHT
    $env:PROMPTKIT_NO_INTERACTIVE = '1'
    Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
    try {
        if ($Shard -eq 0 -or $Shard -eq 2) {
        # Test 27: Courier door - a complete kit copy with no .git asserts tree OK.
        $courierKit = Join-Path $TestRoot 'assert-courier-kit'
        New-AssertKitCopy $courierKit
        $courierProj = Join-Path $TestRoot 'assert-courier-proj'
        New-Item -ItemType Directory -Path $courierProj -Force | Out-Null
        $courier = Invoke-InitAssert -InitPath (Join-Path $courierKit 'init.ps1') -ProjectPath $courierProj
        if ($courier.ExitCode -ne 0) { throw "Failed Test 27 (courier): expected exit 0, got $($courier.ExitCode)." }
        if (-not $courier.Output.Contains('ASSERT|courier|tree|OK')) { throw "Failed Test 27 (courier): missing ASSERT|courier|tree|OK." }
        if (-not $courier.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 27 (courier): missing success banner." }

        # Test 28: Partial-copy door - missing engine files FAIL, exit 1, no banner, no rollback.
        $partialKit = Join-Path $TestRoot 'assert-partial-kit'
        New-AssertKitCopy $partialKit
        Remove-Item -LiteralPath (Join-Path $partialKit 'workflows/route.md') -Force
        Remove-Item -LiteralPath (Join-Path $partialKit 'templates/project-profile-template.md') -Force
        $partialProj = Join-Path $TestRoot 'assert-partial-proj'
        New-Item -ItemType Directory -Path $partialProj -Force | Out-Null
        $partial = Invoke-InitAssert -InitPath (Join-Path $partialKit 'init.ps1') -ProjectPath $partialProj
        if ($partial.ExitCode -ne 1) { throw "Failed Test 28 (partial-copy): expected exit 1, got $($partial.ExitCode)." }
        if (-not $partial.Output.Contains('ASSERT|partial-copy|missing:workflows/route.md|FAIL')) { throw "Failed Test 28 (partial-copy): missing route.md FAIL line." }
        if (-not $partial.Output.Contains('ASSERT|partial-copy|missing:templates/project-profile-template.md|FAIL')) { throw "Failed Test 28 (partial-copy): missing template FAIL line." }
        if (-not $partial.Output.Contains('ASSERT|partial-copy|remedy|')) { throw "Failed Test 28 (partial-copy): missing remedy line." }
        if ($partial.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 28 (partial-copy): success banner printed on failure." }
        if (-not (Test-Path -LiteralPath (Join-Path $partialProj 'PROMPTKIT.md'))) { throw "Failed Test 28 (partial-copy): install rolled back (PROMPTKIT.md missing)." }

        # Test 29: Direct-clone door - the kit carries its own .git and resolves to itself.
        $directKit = Join-Path $TestRoot 'assert-direct-kit'
        New-AssertKitCopy $directKit
        & git -C $directKit init -q
        $directProj = Join-Path $TestRoot 'assert-direct-proj'
        New-Item -ItemType Directory -Path $directProj -Force | Out-Null
        $direct = Invoke-InitAssert -InitPath (Join-Path $directKit 'init.ps1') -ProjectPath $directProj
        if ($direct.ExitCode -ne 0) { throw "Failed Test 29 (direct-clone): expected exit 0, got $($direct.ExitCode)." }
        if (-not $direct.Output.Contains('ASSERT|direct-clone|repository|OK')) { throw "Failed Test 29 (direct-clone): missing ASSERT line." }
        if (-not $direct.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 29 (direct-clone): missing banner." }

        # Test 30: Submodule door - a real local-git submodule asserts status OK.
        $subKitRepo = Join-Path $TestRoot 'assert-sub-kitrepo'
        New-AssertKitCopy $subKitRepo
        & git -C $subKitRepo init -q
        & git -C $subKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $subKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        if ($LASTEXITCODE -ne 0) { throw "Failed Test 30 (submodule): kit repo commit failed with exit $LASTEXITCODE." }
        $subHost = Join-Path $TestRoot 'assert-sub-host'
        New-Item -ItemType Directory -Path $subHost -Force | Out-Null
        & git -C $subHost init -q
        $subKitUrl = $subKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $subHost submodule add -q $subKitUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw "Failed Test 30 (submodule): 'git submodule add' failed with exit $LASTEXITCODE." }
        $sub = Invoke-InitAssert -InitPath (Join-Path $subHost '.promptkit/init.ps1') -ProjectPath $subHost
        if ($sub.ExitCode -ne 0) { throw "Failed Test 30 (submodule): expected exit 0, got $($sub.ExitCode)." }
        if (-not $sub.Output.Contains('ASSERT|submodule|status|OK')) { throw "Failed Test 30 (submodule): missing ASSERT line." }
        if (-not $sub.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 30 (submodule): missing banner." }
        # The submodule door stages the kit at .promptkit/, so the relative
        # upgrade hint must still be advertised there (dangling-kit coverage
        # lives in Test 36).
        if (-not $sub.Output.Contains('.promptkit/init.ps1')) { throw "Failed Test 30 (submodule): missing relative upgrade hint." }

        # Test 31: Standalone door - the kit directory is the project root.
        $standaloneKit = Join-Path $TestRoot 'standalone_kit'
        New-AssertKitCopy $standaloneKit
        $standalone = Invoke-InitAssert -InitPath (Join-Path $standaloneKit 'init.ps1') -ProjectPath $standaloneKit
        if ($standalone.ExitCode -ne 0) { throw "Failed Test 31 (standalone): expected exit 0, got $($standalone.ExitCode)." }
        if (-not $standalone.Output.Contains('ASSERT|standalone|tree|OK')) { throw "Failed Test 31 (standalone): missing ASSERT line." }
        if (-not $standalone.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 31 (standalone): missing banner." }

        # Test 31a: kit root == project root renders the relative root reference.
        # An absolute value is emitted as './/abs/path', which is not a path.
        $standaloneAgents = [System.IO.File]::ReadAllText((Join-Path $standaloneKit 'AGENTS.md'), [System.Text.Encoding]::UTF8)
        if (-not $standaloneAgents.Contains('(`./.`)')) { throw 'Failed Test 31a (standalone): kit reference is not the relative root.' }
        if ($standaloneAgents.Contains('.//') -or $standaloneAgents.Contains($standaloneKit)) { throw 'Failed Test 31a (standalone): kit reference rendered an absolute path.' }

        # Test 31b: the kit reference is path-bounded: kit '...\kitref_project-kit'
        # merely starts with project root '...\kitref_project', so a bare
        # StartsWith plus Substring emitted a truncated reference ('ject').
        $kitRefProj = Join-Path $TestRoot 'kitref_project'
        $kitRefKit = Join-Path $TestRoot 'kitref_project-kit'
        New-AssertKitCopy $kitRefKit
        New-Item -ItemType Directory -Path $kitRefProj -Force | Out-Null
        $kitRef = Invoke-InitAssert -InitPath (Join-Path $kitRefKit 'init.ps1') -ProjectPath $kitRefProj
        if ($kitRef.ExitCode -ne 0) { throw 'Failed Test 31b (kit reference): expected exit 0.' }
        $kitRefAgents = [System.IO.File]::ReadAllText((Join-Path $kitRefProj 'AGENTS.md'), [System.Text.Encoding]::UTF8)
        if (-not $kitRefAgents.Contains('(`./.promptkit`)')) { throw 'Failed Test 31b (kit reference): sibling kit did not fall back to .promptkit.' }
        if ($kitRefAgents.Contains('.//') -or $kitRefAgents.Contains($kitRefKit)) { throw 'Failed Test 31b (kit reference): sibling kit path leaked into the directive.' }
        if ($kitRef.Output.Contains((Join-Path $kitRefKit 'init.ps1'))) { throw 'Failed Test 31b (kit reference): sibling kit path leaked into the upgrade hint.' }
        # The sibling-kit scenario leaves .promptkit/ unstaged in the project, so
        # the summary warns about the dangling kit reference instead of
        # advertising an upgrade path that does not exist there.
        if (-not $kitRef.Output.Contains('not staged at .promptkit/')) { throw 'Failed Test 31b (kit reference): missing dangling-kit warning.' }

        # Test 32: Opt-out - PROMPTKIT_NO_PREFLIGHT=1 yields SKIP and proceeds.
        $env:PROMPTKIT_NO_PREFLIGHT = '1'
        $optout = Invoke-InitAssert -InitPath (Join-Path $courierKit 'init.ps1') -ProjectPath $courierProj
        Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
        if ($optout.ExitCode -ne 0) { throw "Failed Test 32 (opt-out): expected exit 0, got $($optout.ExitCode)." }
        if (-not $optout.Output.Contains('ASSERT|skipped|USER_OPT_OUT|SKIP')) { throw "Failed Test 32 (opt-out): missing SKIP line." }
        if (-not $optout.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 32 (opt-out): missing banner." }

        # Test 33: Unexpected git status is fail-closed to INCOMPLETE (exit 2, no banner).
        $fakeGitDir = Join-Path $TestRoot 'assert-fakegit'
        New-Item -ItemType Directory -Path $fakeGitDir -Force | Out-Null
        if ($IsWindows) {
            [System.IO.File]::WriteAllText((Join-Path $fakeGitDir 'git.cmd'), "@echo off`r`nexit /b 42`r`n", $utf8NoBom)
        } else {
            $fakeGit = Join-Path $fakeGitDir 'git'
            [System.IO.File]::WriteAllText($fakeGit, "#!/usr/bin/env bash`nexit 42`n", $utf8NoBom)
            & chmod +x $fakeGit
        }
        $gitfailProj = Join-Path $TestRoot 'assert-gitfail-proj'
        New-Item -ItemType Directory -Path $gitfailProj -Force | Out-Null
        $savedPath = $env:PATH
        $env:PATH = $fakeGitDir + [System.IO.Path]::PathSeparator + $savedPath
        try {
            $gitfail = Invoke-InitAssert -InitPath (Join-Path $directKit 'init.ps1') -ProjectPath $gitfailProj
        } finally {
            $env:PATH = $savedPath
        }
        if ($gitfail.ExitCode -ne 2) { throw "Failed Test 33 (unexpected git): expected exit 2, got $($gitfail.ExitCode)." }
        if (-not $gitfail.Output.Contains('ASSERT|unknown|host_git|INCOMPLETE')) { throw "Failed Test 33 (unexpected git): missing INCOMPLETE line." }
        if ($gitfail.Output.Contains('PromptKit OS successfully configured')) { throw "Failed Test 33 (unexpected git): banner printed on INCOMPLETE." }

        # Test 34: GitHub template gate - .github PR/issue templates are created
        # only when tracking is GitHub (or GitHub projection); a local-tracking
        # install skips them instead of adding .github noise to a non-GitHub project.
        $gateProj = Join-Path $TestRoot 'template-gate-proj'
        $gateKit = Join-Path $TestRoot 'template-gate-kit'
        New-AssertKitCopy $gateKit
        New-Item -ItemType Directory -Path $gateProj -Force | Out-Null
        $gate = Invoke-InitAssert -InitPath (Join-Path $gateKit 'init.ps1') -ProjectPath $gateProj
        if ($gate.ExitCode -ne 0) { throw "Failed Test 34 (template gate): expected exit 0, got $($gate.ExitCode)." }
        if (Test-Path -LiteralPath (Join-Path $gateProj '.github')) { throw 'Failed Test 34 (template gate): .github created under local tracking.' }
        if (-not $gate.Output.Contains('Skipped: .github PR/issue templates')) { throw 'Failed Test 34 (template gate): missing SKIP line.' }
        $gateGhProj = Join-Path $TestRoot 'template-gate-github-proj'
        $gateGhKit = Join-Path $TestRoot 'template-gate-github-kit'
        New-AssertKitCopy $gateGhKit
        New-Item -ItemType Directory -Path $gateGhProj -Force | Out-Null
        $gateGh = Invoke-InitAssert -InitPath (Join-Path $gateGhKit 'init.ps1') -ProjectPath $gateGhProj -ExtraArgs @('-Tracking', 'github')
        if ($gateGh.ExitCode -ne 0) { throw "Failed Test 34 (template gate): expected exit 0, got $($gateGh.ExitCode)." }
        if (-not (Test-Path -LiteralPath (Join-Path $gateGhProj '.github/pull_request_template.md'))) { throw 'Failed Test 34 (template gate): PR template not created under GitHub tracking.' }
        if (-not (Test-Path -LiteralPath (Join-Path $gateGhProj '.github/ISSUE_TEMPLATE/task.md'))) { throw 'Failed Test 34 (template gate): issue template not created under GitHub tracking.' }
        if (-not $gateGh.Output.Contains('Created: .github/pull_request_template.md')) { throw 'Failed Test 34 (template gate): missing PR Created line.' }
        if (-not $gateGh.Output.Contains('Created: .github/ISSUE_TEMPLATE/task.md')) { throw 'Failed Test 34 (template gate): missing issue Created line.' }

        # Test 35: freshness-aware hint - a fresh project (no tracked files) is
        # told about pk:onboard repo intake; a project with committed code is not.
        $freshProj = Join-Path $TestRoot 'fresh-hint-proj'
        $freshKit = Join-Path $TestRoot 'fresh-hint-kit'
        New-AssertKitCopy $freshKit
        New-Item -ItemType Directory -Path $freshProj -Force | Out-Null
        & git -C $freshProj init -q
        $fresh = Invoke-InitAssert -InitPath (Join-Path $freshKit 'init.ps1') -ProjectPath $freshProj
        if ($fresh.ExitCode -ne 0) { throw "Failed Test 35 (freshness): expected exit 0, got $($fresh.ExitCode)." }
        if (-not $fresh.Output.Contains('Fresh project (no code yet)?')) { throw 'Failed Test 35 (freshness): missing fresh-project hint.' }
        if (-not $fresh.Output.Contains('pk:onboard')) { throw 'Failed Test 35 (freshness): missing pk:onboard hint.' }
        $busyProj = Join-Path $TestRoot 'busy-hint-proj'
        $busyKit = Join-Path $TestRoot 'busy-hint-kit'
        New-AssertKitCopy $busyKit
        New-Item -ItemType Directory -Path $busyProj -Force | Out-Null
        & git -C $busyProj init -q
        [System.IO.File]::WriteAllText((Join-Path $busyProj 'main.rs'), "fn main() {}`n", $utf8NoBom)
        & git -C $busyProj -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $busyProj -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture code'
        $busy = Invoke-InitAssert -InitPath (Join-Path $busyKit 'init.ps1') -ProjectPath $busyProj
        if ($busy.ExitCode -ne 0) { throw "Failed Test 35 (freshness): expected exit 0, got $($busy.ExitCode)." }
        if ($busy.Output.Contains('Fresh project (no code yet)?')) { throw 'Failed Test 35 (freshness): project with committed code treated as fresh.' }

        # Test 35b: courier door freshness - the courier extracts the kit into
        # .promptkit/ and stages it before running the installer, so the project
        # is empty of project content even though .promptkit/ is tracked. The
        # hint must still fire; counting the installer-owned tree as "code"
        # would hide it in the flow a fresh project actually uses.
        $courierFreshProj = Join-Path $TestRoot 'courier-fresh-proj'
        $courierFreshKit = Join-Path $TestRoot 'courier-fresh-kit'
        New-AssertKitCopy $courierFreshKit
        Add-CompleteKitStage -ProjectPath $courierFreshProj -KitPath $courierFreshKit
        & git -C $courierFreshProj init -q
        & git -C $courierFreshProj -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        $courierFresh = Invoke-InitAssert -InitPath (Join-Path $courierFreshKit 'init.ps1') -ProjectPath $courierFreshProj
        if ($courierFresh.ExitCode -ne 0) { throw "Failed Test 35b (courier freshness): expected exit 0, got $($courierFresh.ExitCode)." }
        if (-not $courierFresh.Output.Contains('Fresh project (no code yet)?')) { throw 'Failed Test 35b (courier freshness): staged kit suppressed the fresh-project hint.' }
        if (-not $courierFresh.Output.Contains('pk:onboard')) { throw 'Failed Test 35b (courier freshness): missing pk:onboard hint.' }

        # Test 35c: submodule door freshness - a submodule install adds a
        # .promptkit gitlink and a .gitmodules entry, which are installer-owned
        # rather than project content. The hint must still fire.
        $subFreshProj = Join-Path $TestRoot 'submodule-fresh-proj'
        $subFreshKit = Join-Path $TestRoot 'submodule-fresh-kit'
        New-AssertKitCopy $subFreshKit
        New-Item -ItemType Directory -Path $subFreshProj -Force | Out-Null
        & git -C $subFreshProj init -q
        & git -C $subFreshProj -c user.name=Fixture -c user.email=fixture@example.invalid commit -q --allow-empty -m 'fixture root'
        $subFreshSha = (& git -C $subFreshProj rev-parse HEAD).Trim()
        [System.IO.File]::WriteAllText((Join-Path $subFreshProj '.gitmodules'), "[submodule `".promptkit`"]`n`tpath = .promptkit`n`turl = https://example.invalid/kit.git`n", $utf8NoBom)
        & git -C $subFreshProj add .gitmodules
        & git -C $subFreshProj update-index --add --cacheinfo "160000,$subFreshSha,.promptkit"
        $subFresh = Invoke-InitAssert -InitPath (Join-Path $subFreshKit 'init.ps1') -ProjectPath $subFreshProj
        if ($subFresh.ExitCode -ne 0) { throw "Failed Test 35c (submodule freshness): expected exit 0, got $($subFresh.ExitCode)." }
        if (-not $subFresh.Output.Contains('Fresh project (no code yet)?')) { throw 'Failed Test 35c (submodule freshness): gitlink suppressed the fresh-project hint.' }
        if (-not $subFresh.Output.Contains('pk:onboard')) { throw 'Failed Test 35c (submodule freshness): missing pk:onboard hint.' }

        # Test 36: dangling-kit warning - when the engine runs from outside the
        # project and nothing staged the kit at .promptkit/, the summary warns
        # and suppresses the upgrade hint that points at the unstaged path.
        $dangleProj = Join-Path $TestRoot 'dangle-hint-proj'
        $dangleKit = Join-Path $TestRoot 'dangle-hint-kit'
        New-AssertKitCopy $dangleKit
        New-Item -ItemType Directory -Path $dangleProj -Force | Out-Null
        # Lite profile so the suppressed "Upgrade anytime" hint is genuinely
        # exercised (it is a lite-only summary line).
        $dangle = Invoke-InitAssert -InitPath (Join-Path $dangleKit 'init.ps1') -ProjectPath $dangleProj -InstallProfile lite
        if ($dangle.ExitCode -ne 0) { throw "Failed Test 36 (dangling kit): expected exit 0, got $($dangle.ExitCode)." }
        if (-not $dangle.Output.Contains('not staged at .promptkit/')) { throw 'Failed Test 36 (dangling kit): missing warning.' }
        if (-not $dangle.Output.Contains('Stage the kit:')) { throw 'Failed Test 36 (dangling kit): missing staging hint.' }
        if ($dangle.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36 (dangling kit): upgrade hint points at an unstaged kit path.' }

        # Test 36b: staged kit - when .promptkit/ carries a COMPLETE kit (the
        # installer plus every row of scripts/setup-assert-files.txt), the
        # relative upgrade hint is advertised and no warning prints.
        $stagedProj = Join-Path $TestRoot 'staged-hint-proj'
        $stagedKit = Join-Path $TestRoot 'staged-hint-kit'
        New-AssertKitCopy $stagedKit
        Add-CompleteKitStage -ProjectPath $stagedProj -KitPath $stagedKit
        # Lite profile so the "Upgrade anytime" hint is genuinely exercised.
        $staged = Invoke-InitAssert -InitPath (Join-Path $stagedKit 'init.ps1') -ProjectPath $stagedProj -InstallProfile lite
        if ($staged.ExitCode -ne 0) { throw "Failed Test 36b (staged kit): expected exit 0, got $($staged.ExitCode)." }
        if (-not $staged.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36b (staged kit): missing relative upgrade hint.' }
        if ($staged.Output.Contains('not staged at .promptkit/')) { throw 'Failed Test 36b (staged kit): dangling warning printed for a staged kit.' }
        if ($staged.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36b (staged kit): incomplete-copy warning printed for a complete kit.' }

        # Test 36c: partial kit - a .promptkit/ holding the installer but not the
        # workflow entry point is a partial copy: the upgrade hint would point at
        # pk:* commands that cannot resolve, so the warning must fire and the
        # hint must be suppressed. The recovery advice must also match the state
        # AND the door: this copy has no .git, so it is a courier install, which
        # has no upstream to pull from and must be replaced - and the advice must
        # warn that the removal deletes local edits and untracked files.
        $partialProj = Join-Path $TestRoot 'partial-hint-proj'
        $partialKit = Join-Path $TestRoot 'partial-hint-kit'
        New-AssertKitCopy $partialKit
        New-Item -ItemType Directory -Path (Join-Path $partialProj '.promptkit') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $partialKit 'init.ps1') -Destination (Join-Path $partialProj '.promptkit/init.ps1') -Force
        $partial = Invoke-InitAssert -InitPath (Join-Path $partialKit 'init.ps1') -ProjectPath $partialProj -InstallProfile lite
        if ($partial.ExitCode -ne 0) { throw "Failed Test 36c (partial kit): expected exit 0, got $($partial.ExitCode)." }
        if (-not $partial.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36c (partial kit): missing incomplete-copy warning.' }
        if (-not $partial.Output.Contains('Replace it: Remove-Item -Recurse -Force .promptkit')) { throw 'Failed Test 36c (partial kit): missing PowerShell removal advice.' }
        if ($partial.Output.Contains('rm -rf .promptkit')) { throw 'Failed Test 36c (partial kit): printed a bash command from the PowerShell installer.' }
        if (-not $partial.Output.Contains('check .promptkit/ for local edits and untracked files first')) { throw 'Failed Test 36c (partial kit): missing the data-loss warning before removal.' }
        if (-not $partial.Output.Contains('--force overlays the existing directory without cleaning it')) { throw 'Failed Test 36c (partial kit): missing --force caveat.' }
        if ($partial.Output.Contains('Restore it in place:')) { throw 'Failed Test 36c (partial kit): courier-door copy printed the submodule restore advice.' }
        if ($partial.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36c (partial kit): upgrade hint advertised from a partial kit copy.' }
        if ($partial.Output.Contains('Stage the kit:')) { throw 'Failed Test 36c (partial kit): printed stage-from-scratch advice, which cannot succeed on a non-empty .promptkit/.' }

        # Test 36d: the reviewer's tree - .promptkit/ holding exactly the
        # installer and the workflow entry point. Both files exist, so a two-file
        # check called this staged and advertised an upgrade path whose scripts/
        # directory was absent; the manifest-driven check must call it incomplete.
        $twoFileProj = Join-Path $TestRoot 'twofile-hint-proj'
        $twoFileKit = Join-Path $TestRoot 'twofile-hint-kit'
        New-AssertKitCopy $twoFileKit
        New-Item -ItemType Directory -Path (Join-Path $twoFileProj '.promptkit/workflows') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $twoFileKit 'init.ps1') -Destination (Join-Path $twoFileProj '.promptkit/init.ps1') -Force
        Copy-Item -LiteralPath (Join-Path $twoFileKit 'workflows/route.md') -Destination (Join-Path $twoFileProj '.promptkit/workflows/route.md') -Force
        $twoFile = Invoke-InitAssert -InitPath (Join-Path $twoFileKit 'init.ps1') -ProjectPath $twoFileProj -InstallProfile lite
        if ($twoFile.ExitCode -ne 0) { throw "Failed Test 36d (two-file kit): expected exit 0, got $($twoFile.ExitCode)." }
        if (-not $twoFile.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36d (two-file kit): two-file copy treated as a complete kit.' }
        if ($twoFile.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36d (two-file kit): upgrade hint advertised from a two-file kit copy.' }

        # Test 36e: a complete kit minus one manifest row is still incomplete.
        # The scripts/ directory is the row a two-file copy misses, so removing
        # it from an otherwise complete stage must flip the verdict back.
        $missingRowProj = Join-Path $TestRoot 'missingrow-hint-proj'
        $missingRowKit = Join-Path $TestRoot 'missingrow-hint-kit'
        New-AssertKitCopy $missingRowKit
        Add-CompleteKitStage -ProjectPath $missingRowProj -KitPath $missingRowKit
        Remove-Item -LiteralPath (Join-Path $missingRowProj '.promptkit/scripts') -Recurse -Force
        $missingRow = Invoke-InitAssert -InitPath (Join-Path $missingRowKit 'init.ps1') -ProjectPath $missingRowProj -InstallProfile lite
        if ($missingRow.ExitCode -ne 0) { throw "Failed Test 36e (missing manifest row): expected exit 0, got $($missingRow.ExitCode)." }
        if (-not $missingRow.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36e (missing manifest row): kit missing a manifest row treated as complete.' }
        if ($missingRow.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36e (missing manifest row): upgrade hint advertised from an incomplete kit copy.' }

        # Test 36f: submodule door - the same incomplete copy, but installed as a
        # git submodule. A submodule DOES have an upstream, so the recovery is an
        # in-place restore, not a replacement: "git submodule update --init
        # --force" checks the recorded commit out again, which brings back deleted
        # kit files. The plain "--init" form does nothing once the recorded commit
        # is already checked out, which is why the advice carries --force. The
        # scenario runs the advertised command and asserts it restores the file.
        $subDoorKitRepo = Join-Path $TestRoot 'subdoor-kitrepo'
        $subDoorHost = Join-Path $TestRoot 'subdoor-host'
        $subDoorRunner = Join-Path $TestRoot 'subdoor-runner'
        New-AssertKitCopy $subDoorKitRepo
        & git -C $subDoorKitRepo init -q
        & git -C $subDoorKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $subDoorKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $subDoorHost -Force | Out-Null
        & git -C $subDoorHost init -q
        $subDoorUrl = $subDoorKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $subDoorHost submodule add -q $subDoorUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36f (submodule door): fixture submodule add failed.' }
        # A real submodule records .git as a file (a gitdir pointer), not a directory.
        if (-not (Test-Path -LiteralPath (Join-Path $subDoorHost '.promptkit/.git') -PathType Leaf)) { throw 'Failed Test 36f (submodule door): expected .promptkit/.git to be a file.' }
        Remove-Item -LiteralPath (Join-Path $subDoorHost '.promptkit/workflows/debug.md') -Force
        New-AssertKitCopy $subDoorRunner
        $subDoor = Invoke-InitAssert -InitPath (Join-Path $subDoorRunner 'init.ps1') -ProjectPath $subDoorHost -InstallProfile lite
        if ($subDoor.ExitCode -ne 0) { throw "Failed Test 36f (submodule door): expected exit 0, got $($subDoor.ExitCode)." }
        if (-not $subDoor.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36f (submodule door): incomplete submodule kit treated as complete.' }
        if (-not $subDoor.Output.Contains('untracked files elsewhere in the kit are kept')) { throw 'Failed Test 36f (submodule door): missing the --force explanation.' }
        if ($subDoor.Output.Contains('Remove-Item -Recurse -Force .promptkit')) { throw 'Failed Test 36f (submodule door): told to delete a copy that can be restored in place.' }
        if ($subDoor.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36f (submodule door): upgrade hint advertised from an incomplete submodule kit.' }
        if (Test-Path -LiteralPath (Join-Path $subDoorHost '.promptkit/workflows/debug.md')) { throw 'Failed Test 36f (submodule door): fixture did not actually remove the workflow.' }
        # Execute the advice instead of matching it.
        $subDoorCmd = Get-PrintedRecoveryCommand $subDoor.Output
        if ([string]::IsNullOrEmpty($subDoorCmd)) { throw 'Failed Test 36f (submodule door): no printed recovery command.' }
        $null = Invoke-RecoveryCommand -HostPath $subDoorHost -Command $subDoorCmd
        if (-not (Test-Path -LiteralPath (Join-Path $subDoorHost '.promptkit/workflows/debug.md'))) { throw 'Failed Test 36f (submodule door): the printed restore command did not bring the file back.' }
        if ((Get-SubmodulePrefix $subDoorHost) -ne ' ') { throw 'Failed Test 36f (submodule door): the printed restore command left the submodule out of sync.' }

        # Test 36g: an EMPTY scripts/ directory satisfies the "scripts|dir" row and
        # nothing else. The installer sources scripts/terminal-picker.ps1 before it
        # parses an argument, so such a copy cannot run - it must be called
        # incomplete instead of advertising an upgrade command that dies.
        $emptyScriptsProj = Join-Path $TestRoot 'emptyscripts-hint-proj'
        $emptyScriptsKit = Join-Path $TestRoot 'emptyscripts-hint-kit'
        New-AssertKitCopy $emptyScriptsKit
        Add-CompleteKitStage -ProjectPath $emptyScriptsProj -KitPath $emptyScriptsKit
        Remove-Item -LiteralPath (Join-Path $emptyScriptsProj '.promptkit/scripts') -Recurse -Force
        New-Item -ItemType Directory -Path (Join-Path $emptyScriptsProj '.promptkit/scripts') -Force | Out-Null
        if (Test-Path -LiteralPath (Join-Path $emptyScriptsProj '.promptkit/scripts/terminal-picker.ps1')) { throw 'Failed Test 36g (empty scripts): fixture still holds the picker.' }
        $emptyScripts = Invoke-InitAssert -InitPath (Join-Path $emptyScriptsKit 'init.ps1') -ProjectPath $emptyScriptsProj -InstallProfile lite
        if ($emptyScripts.ExitCode -ne 0) { throw "Failed Test 36g (empty scripts): expected exit 0, got $($emptyScripts.ExitCode)." }
        if (-not $emptyScripts.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36g (empty scripts): empty scripts/ directory treated as a complete kit.' }
        if ($emptyScripts.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36g (empty scripts): upgrade hint advertised from a kit copy with an empty scripts/ directory.' }

        # Test 36h: a missing Lite workflow is incomplete too. The summary tells
        # the user to run pk:route, pk:debug, pk:commit, pk:checkpoint, pk:sync
        # and pk:profile, so a copy without workflows/debug.md cannot deliver what
        # it advertises.
        $missingWfProj = Join-Path $TestRoot 'missingwf-hint-proj'
        $missingWfKit = Join-Path $TestRoot 'missingwf-hint-kit'
        New-AssertKitCopy $missingWfKit
        Add-CompleteKitStage -ProjectPath $missingWfProj -KitPath $missingWfKit
        Remove-Item -LiteralPath (Join-Path $missingWfProj '.promptkit/workflows/debug.md') -Force
        $missingWf = Invoke-InitAssert -InitPath (Join-Path $missingWfKit 'init.ps1') -ProjectPath $missingWfProj -InstallProfile lite
        if ($missingWf.ExitCode -ne 0) { throw "Failed Test 36h (missing Lite workflow): expected exit 0, got $($missingWf.ExitCode)." }
        if (-not $missingWf.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36h (missing Lite workflow): kit missing a Lite workflow treated as complete.' }
        if ($missingWf.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36h (missing Lite workflow): upgrade hint advertised from an incomplete kit copy.' }

        # Test 36i: a DEINITIALIZED submodule, seen by the install-door assert.
        # "git submodule deinit" empties the directory but leaves the gitlink in
        # the parent index, so the kit is still REGISTERED even though
        # .promptkit/.git is gone. The assert validates the ENGINE tree, so an
        # install run from a separate engine still succeeds (test 36j covers that
        # path); point the assert at the staged copy to reach the state a user
        # hits when they check .promptkit/ itself. The tree check runs before the
        # door classification, so the verdict is partial-copy rather than
        # submodule - what matters is that the remedy it prints actually restores
        # the kit. The plain "update --remote --merge" form does not: it refuses
        # with "Submodule path '.promptkit' not initialized / Maybe you want to
        # use 'update --init'?", so the remedy carries --init and this scenario
        # runs it.
        $deinitKitRepo = Join-Path $TestRoot 'deinit-kitrepo'
        $deinitHost = Join-Path $TestRoot 'deinit-host'
        $deinitRunner = Join-Path $TestRoot 'deinit-runner'
        New-AssertKitCopy $deinitKitRepo
        & git -C $deinitKitRepo init -q
        & git -C $deinitKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $deinitKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $deinitHost -Force | Out-Null
        & git -C $deinitHost init -q
        $deinitUrl = $deinitKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $deinitHost submodule add -q $deinitUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36i (deinitialized submodule): fixture submodule add failed.' }
        & git -C $deinitHost submodule deinit -f .promptkit 2>&1 | Out-Null
        if (-not (Test-Path -LiteralPath (Join-Path $deinitHost '.promptkit') -PathType Container)) { throw 'Failed Test 36i (deinitialized submodule): deinit removed the directory.' }
        if (Test-Path -LiteralPath (Join-Path $deinitHost '.promptkit/.git')) { throw 'Failed Test 36i (deinitialized submodule): deinit left a .git entry.' }
        if (Test-Path -LiteralPath (Join-Path $deinitHost '.promptkit/init.ps1')) { throw 'Failed Test 36i (deinitialized submodule): deinit left the installer.' }
        New-AssertKitCopy $deinitRunner
        $deinitAssertOutput = & pwsh -NoProfile -File (Join-Path $deinitRunner 'scripts/check-setup-assert.ps1') -ProjectRoot $deinitHost -KitDir (Join-Path $deinitHost '.promptkit') -KitDirRel '.promptkit' 2>&1 | Out-String
        $deinitAssertCode = $LASTEXITCODE
        if ($deinitAssertCode -ne 1) { throw "Failed Test 36i (deinitialized submodule): expected exit 1, got $deinitAssertCode." }
        if (-not $deinitAssertOutput.Contains('ASSERT|partial-copy|missing:workflows/route.md|FAIL')) { throw 'Failed Test 36i (deinitialized submodule): missing the partial-copy tree verdict.' }
        if ($deinitAssertOutput.Contains('--remote')) { throw 'Failed Test 36i (deinitialized submodule): the remedy still carries --remote, which advances the checkout past the recorded gitlink.' }
        $deinitAssertCmd = Get-PrintedAssertRecoveryCommand $deinitAssertOutput
        if ([string]::IsNullOrEmpty($deinitAssertCmd)) { throw 'Failed Test 36i (deinitialized submodule): no printed recovery command in the remedy.' }
        $null = Invoke-RecoveryCommand -HostPath $deinitHost -Command $deinitAssertCmd
        if (-not (Test-Path -LiteralPath (Join-Path $deinitHost '.promptkit/init.ps1'))) { throw 'Failed Test 36i (deinitialized submodule): the printed remedy did not restore the kit.' }
        if ((Get-SubmodulePrefix $deinitHost) -ne ' ') { throw 'Failed Test 36i (deinitialized submodule): the printed remedy left the submodule out of sync.' }

        # Test 36j: the same deinitialized submodule on the install path. The
        # assert would exit before the summary, so the preflight is opted out
        # (PROMPTKIT_NO_PREFLIGHT) and the summary must classify the state as the
        # submodule door and name the in-place restore. Before the door was read
        # from the parent repository this printed the courier advice.
        & git -C $deinitHost submodule deinit -f .promptkit 2>&1 | Out-Null
        if (Test-Path -LiteralPath (Join-Path $deinitHost '.promptkit/init.ps1')) { throw 'Failed Test 36j (deinitialized submodule): fixture still holds the installer.' }
        $env:PROMPTKIT_NO_PREFLIGHT = '1'
        try {
            $deinit = Invoke-InitAssert -InitPath (Join-Path $deinitRunner 'init.ps1') -ProjectPath $deinitHost -InstallProfile lite
        } finally {
            Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
        }
        if ($deinit.ExitCode -ne 0) { throw "Failed Test 36j (deinitialized submodule): expected exit 0, got $($deinit.ExitCode)." }
        if (-not $deinit.Output.Contains('incomplete copy of the kit')) { throw 'Failed Test 36j (deinitialized submodule): deinitialized submodule treated as complete.' }
        if (-not $deinit.Output.Contains('the parent repository still records it')) { throw 'Failed Test 36j (deinitialized submodule): missing the --init explanation.' }
        if ($deinit.Output.Contains('Remove-Item -Recurse -Force .promptkit')) { throw 'Failed Test 36j (deinitialized submodule): told to delete a copy that can be restored in place.' }
        if ($deinit.Output.Contains('Upgrade anytime: .promptkit/init.ps1')) { throw 'Failed Test 36j (deinitialized submodule): upgrade hint advertised from a deinitialized submodule.' }
        $deinitCmd = Get-PrintedRecoveryCommand $deinit.Output
        if ([string]::IsNullOrEmpty($deinitCmd)) { throw 'Failed Test 36j (deinitialized submodule): no printed recovery command.' }
        $null = Invoke-RecoveryCommand -HostPath $deinitHost -Command $deinitCmd
        if (-not (Test-Path -LiteralPath (Join-Path $deinitHost '.promptkit/workflows/debug.md'))) { throw 'Failed Test 36j (deinitialized submodule): the printed restore command did not bring the kit back.' }
        if ((Get-SubmodulePrefix $deinitHost) -ne ' ') { throw 'Failed Test 36j (deinitialized submodule): the printed restore command left the submodule out of sync.' }

        # Test 36k: a REGISTERED submodule whose directory was DELETED. Nothing is
        # staged, so the summary takes the "not staged" branch - but the parent
        # repository still records the gitlink, so the advice is the in-place
        # restore, not "git submodule add", which refuses an existing index entry
        # with "fatal: '.promptkit' already exists in the index".
        $delDirKitRepo = Join-Path $TestRoot 'deldir-kitrepo'
        $delDirHost = Join-Path $TestRoot 'deldir-host'
        $delDirRunner = Join-Path $TestRoot 'deldir-runner'
        New-AssertKitCopy $delDirKitRepo
        & git -C $delDirKitRepo init -q
        & git -C $delDirKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $delDirKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $delDirHost -Force | Out-Null
        & git -C $delDirHost init -q
        $delDirUrl = $delDirKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $delDirHost submodule add -q $delDirUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36k (deleted submodule directory): fixture submodule add failed.' }
        Remove-Item -LiteralPath (Join-Path $delDirHost '.promptkit') -Recurse -Force
        if (Test-Path -LiteralPath (Join-Path $delDirHost '.promptkit')) { throw 'Failed Test 36k (deleted submodule directory): fixture directory survived.' }
        New-AssertKitCopy $delDirRunner
        $env:PROMPTKIT_NO_PREFLIGHT = '1'
        try {
            $delDir = Invoke-InitAssert -InitPath (Join-Path $delDirRunner 'init.ps1') -ProjectPath $delDirHost -InstallProfile lite
        } finally {
            Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
        }
        if ($delDir.ExitCode -ne 0) { throw "Failed Test 36k (deleted submodule directory): expected exit 0, got $($delDir.ExitCode)." }
        if (-not $delDir.Output.Contains('the kit is not staged at .promptkit/')) { throw 'Failed Test 36k (deleted submodule directory): missing the not-staged note.' }
        if (-not $delDir.Output.Contains('the parent repository still records the submodule; --init checks it out again')) { throw 'Failed Test 36k (deleted submodule directory): missing the --init explanation.' }
        if ($delDir.Output.Contains('Stage the kit:')) { throw 'Failed Test 36k (deleted submodule directory): told to run git submodule add, which refuses the existing index entry.' }
        if ($delDir.Output.Contains('Remove-Item -Recurse -Force .promptkit')) { throw 'Failed Test 36k (deleted submodule directory): told to delete a directory that is already gone.' }
        $delDirCmd = Get-PrintedRecoveryCommand $delDir.Output
        if ([string]::IsNullOrEmpty($delDirCmd)) { throw 'Failed Test 36k (deleted submodule directory): no printed recovery command.' }
        $null = Invoke-RecoveryCommand -HostPath $delDirHost -Command $delDirCmd
        if (-not (Test-Path -LiteralPath (Join-Path $delDirHost '.promptkit/init.ps1'))) { throw 'Failed Test 36k (deleted submodule directory): the printed restore command did not bring the kit back.' }
        if ((Get-SubmodulePrefix $delDirHost) -ne ' ') { throw 'Failed Test 36k (deleted submodule directory): the printed restore command left the submodule out of sync.' }
        }

        if ($Shard -eq 0 -or $Shard -eq 3) {
        # Test 36l: the DRIFTED state ('+'). A submodule whose checkout has moved
        # off the recorded gitlink is what "--remote" produces, and the old remedy
        # recommended the very command that creates it. The printed command must
        # clear the drift and land on the RECORDED commit, not on the remote tip.
        #
        # The advance also DROPS a manifest row, because the installer only prints
        # recovery advice when the staged kit is incomplete: a drifted-but-complete
        # kit still resolves every pk:* command, so the drift is the assert's
        # report (36m) rather than the installer's. Pairing the two states here
        # keeps the installer path exercised while still asserting that the
        # command lands on the recorded commit instead of the remote tip.
        $driftKitRepo = Join-Path $TestRoot 'drift-kitrepo'
        $driftHost = Join-Path $TestRoot 'drift-host'
        $driftRunner = Join-Path $TestRoot 'drift-runner'
        New-AssertKitCopy $driftKitRepo
        & git -C $driftKitRepo init -q
        & git -C $driftKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $driftKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $driftHost -Force | Out-Null
        & git -C $driftHost init -q
        $driftUrl = $driftKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $driftHost submodule add -q $driftUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36l (drifted submodule): fixture submodule add failed.' }
        # The gitlink is only recorded in a commit, so the host needs one before
        # "rev-parse HEAD:.promptkit" can name the recorded commit.
        & git -C $driftHost -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'add kit'
        $driftRecorded = (& git -C $driftHost rev-parse HEAD:.promptkit).Trim()
        & git -C $driftKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid rm -q workflows/debug.md
        & git -C $driftKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'kit advances'
        $driftCheckout = Join-Path $driftHost '.promptkit'
        & git -C $driftCheckout fetch -q origin
        & git -C $driftCheckout -c advice.detachedHead=false checkout -q origin/HEAD 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { & git -C $driftCheckout -c advice.detachedHead=false checkout -q FETCH_HEAD 2>&1 | Out-Null }
        if ((Get-SubmodulePrefix $driftHost) -ne '+') { throw 'Failed Test 36l (drifted submodule): fixture did not reach the drifted state.' }
        New-AssertKitCopy $driftRunner
        $env:PROMPTKIT_NO_PREFLIGHT = '1'
        try {
            $drift = Invoke-InitAssert -InitPath (Join-Path $driftRunner 'init.ps1') -ProjectPath $driftHost -InstallProfile lite
        } finally {
            Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
        }
        if ($drift.ExitCode -ne 0) { throw "Failed Test 36l (drifted submodule): expected exit 0, got $($drift.ExitCode)." }
        $driftCmd = Get-PrintedRecoveryCommand $drift.Output
        if ([string]::IsNullOrEmpty($driftCmd)) { throw 'Failed Test 36l (drifted submodule): no printed recovery command.' }
        if ($driftCmd.Contains('--remote')) { throw 'Failed Test 36l (drifted submodule): the recovery command carries --remote, which is what creates the drift it is meant to clear.' }
        $null = Invoke-RecoveryCommand -HostPath $driftHost -Command $driftCmd
        if ((Get-SubmodulePrefix $driftHost) -ne ' ') { throw 'Failed Test 36l (drifted submodule): the printed command did not clear the drift.' }
        if (((& git -C $driftHost rev-parse HEAD:.promptkit).Trim()) -ne $driftRecorded) { throw 'Failed Test 36l (drifted submodule): the printed command moved the recorded gitlink.' }
        if (((& git -C $driftCheckout rev-parse HEAD).Trim()) -ne $driftRecorded) { throw 'Failed Test 36l (drifted submodule): the printed command left the checkout on the remote tip instead of the recorded commit.' }

        # Test 36m: the assert's own remedy, on the drifted state. The assert is
        # the single owner of the command, so its remedy must be the same one the
        # installer prints - and it must clear the drift rather than advance the
        # checkout.
        #
        # This fixture drifts WITHOUT dropping a manifest row. The assert reports a
        # missing file before it classifies the door, so a drifted-but-complete kit
        # is the only shape in which the submodule status check is reached at all.
        $drift2KitRepo = Join-Path $TestRoot 'drift2-kitrepo'
        $drift2Host = Join-Path $TestRoot 'drift2-host'
        New-AssertKitCopy $drift2KitRepo
        & git -C $drift2KitRepo init -q
        & git -C $drift2KitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $drift2KitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $drift2Host -Force | Out-Null
        & git -C $drift2Host init -q
        $drift2Url = $drift2KitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $drift2Host submodule add -q $drift2Url .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36m (assert drift remedy): fixture submodule add failed.' }
        & git -C $drift2Host -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'add kit'
        $drift2Recorded = (& git -C $drift2Host rev-parse HEAD:.promptkit).Trim()
        Add-Content -LiteralPath (Join-Path $drift2KitRepo 'README.md') -Value '<!-- drift -->'
        & git -C $drift2KitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -am 'kit advances harmlessly'
        $drift2Checkout = Join-Path $drift2Host '.promptkit'
        & git -C $drift2Checkout fetch -q origin
        & git -C $drift2Checkout -c advice.detachedHead=false checkout -q origin/HEAD 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { & git -C $drift2Checkout -c advice.detachedHead=false checkout -q FETCH_HEAD 2>&1 | Out-Null }
        if ((Get-SubmodulePrefix $drift2Host) -ne '+') { throw 'Failed Test 36m (assert drift remedy): fixture did not reach the drifted state.' }
        $driftAssertOutput = & pwsh -NoProfile -File (Join-Path $RepoRoot 'scripts/check-setup-assert.ps1') -ProjectRoot $drift2Host -KitDir $drift2Checkout -KitDirRel '.promptkit' 2>&1 | Out-String
        $driftAssertCode = $LASTEXITCODE
        if ($driftAssertCode -ne 1) { throw "Failed Test 36m (assert drift remedy): expected exit 1, got $driftAssertCode." }
        if (-not $driftAssertOutput.Contains('ASSERT|submodule|status|FAIL')) { throw 'Failed Test 36m (assert drift remedy): missing the submodule status FAIL line.' }
        if ($driftAssertOutput.Contains('--remote')) { throw 'Failed Test 36m (assert drift remedy): the remedy still carries --remote.' }
        $driftAssertCmd = Get-PrintedAssertRecoveryCommand $driftAssertOutput
        if ([string]::IsNullOrEmpty($driftAssertCmd)) { throw 'Failed Test 36m (assert drift remedy): no printed recovery command in the remedy.' }
        $null = Invoke-RecoveryCommand -HostPath $drift2Host -Command $driftAssertCmd
        if ((Get-SubmodulePrefix $drift2Host) -ne ' ') { throw 'Failed Test 36m (assert drift remedy): the printed remedy did not clear the drift.' }
        if (((& git -C $drift2Checkout rev-parse HEAD).Trim()) -ne $drift2Recorded) { throw 'Failed Test 36m (assert drift remedy): the printed remedy left the checkout on the remote tip.' }

        # Test 36n: the --force warning must be TRUE. An untracked file elsewhere
        # in the kit survives, while an untracked file sitting at the path of a
        # missing tracked file is replaced. Both halves are asserted, because the
        # previous wording claimed untracked files are always kept and that is
        # false.
        $obstructKitRepo = Join-Path $TestRoot 'obstruct-kitrepo'
        $obstructHost = Join-Path $TestRoot 'obstruct-host'
        $obstructRunner = Join-Path $TestRoot 'obstruct-runner'
        New-AssertKitCopy $obstructKitRepo
        & git -C $obstructKitRepo init -q
        & git -C $obstructKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $obstructKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $obstructHost -Force | Out-Null
        & git -C $obstructHost init -q
        $obstructUrl = $obstructKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $obstructHost submodule add -q $obstructUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36n (obstruction): fixture submodule add failed.' }
        # The installer only prints recovery advice for an INCOMPLETE kit, so the
        # incompleteness comes from a manifest row (workflows/debug.md) while the
        # obstruction sits on a tracked file the manifest does not list
        # (workflows/plan.md): an untracked file at that path satisfies no
        # manifest row, so the kit stays incomplete and --force still has to
        # replace it.
        $obstructDebug = Join-Path $obstructHost '.promptkit/workflows/debug.md'
        $obstructPlan = Join-Path $obstructHost '.promptkit/workflows/plan.md'
        Remove-Item -LiteralPath $obstructDebug -Force
        Remove-Item -LiteralPath $obstructPlan -Force
        Set-Content -LiteralPath $obstructPlan -Value 'my own notes'
        Set-Content -LiteralPath (Join-Path $obstructHost '.promptkit/notes.md') -Value 'keep me'
        New-AssertKitCopy $obstructRunner
        $env:PROMPTKIT_NO_PREFLIGHT = '1'
        try {
            $obstruct = Invoke-InitAssert -InitPath (Join-Path $obstructRunner 'init.ps1') -ProjectPath $obstructHost -InstallProfile lite
        } finally {
            Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
        }
        if ($obstruct.ExitCode -ne 0) { throw "Failed Test 36n (obstruction): expected exit 0, got $($obstruct.ExitCode)." }
        if (-not $obstruct.Output.Contains('an untracked file sitting where a missing tracked file belongs is replaced')) { throw 'Failed Test 36n (obstruction): the --force warning does not state that an obstructing untracked file is replaced.' }
        $obstructCmd = Get-PrintedRecoveryCommand $obstruct.Output
        if ([string]::IsNullOrEmpty($obstructCmd)) { throw 'Failed Test 36n (obstruction): no printed recovery command.' }
        $null = Invoke-RecoveryCommand -HostPath $obstructHost -Command $obstructCmd
        if ((Get-Content -LiteralPath $obstructPlan -Raw).Trim() -eq 'my own notes') { throw 'Failed Test 36n (obstruction): the obstructing untracked file survived, so the warning overstates the risk.' }
        if ((Get-Content -LiteralPath (Join-Path $obstructHost '.promptkit/notes.md') -Raw).Trim() -ne 'keep me') { throw 'Failed Test 36n (obstruction): an untracked file elsewhere in the kit was deleted, so the warning understates the risk.' }
        if (-not (Test-Path -LiteralPath $obstructDebug -PathType Leaf)) { throw 'Failed Test 36n (obstruction): the missing manifest row was not restored.' }

        # Test 36o: a project root NESTED inside a monorepo. The kit submodule
        # lives at apps/demo/.promptkit, so the project root has no .git and no
        # .gitmodules of its own; the registration is recorded in the TOPLEVEL
        # index and .gitmodules. The old probe was guarded on "$proj/.git" and
        # skipped both, classifying a registered submodule as a courier copy.
        $nestedKitRepo = Join-Path $TestRoot 'nested-kitrepo'
        $nestedHost = Join-Path $TestRoot 'nested-host'
        $nestedProj = Join-Path $nestedHost 'apps/demo'
        $nestedRunner = Join-Path $TestRoot 'nested-runner'
        New-AssertKitCopy $nestedKitRepo
        & git -C $nestedKitRepo init -q
        & git -C $nestedKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $nestedKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $nestedProj -Force | Out-Null
        & git -C $nestedHost init -q
        $nestedUrl = $nestedKitRepo -replace '\\', '/'
        & git -c protocol.file.allow=always -C $nestedHost submodule add -q $nestedUrl apps/demo/.promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36o (nested project root): fixture submodule add failed.' }
        & git -C $nestedHost -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'add kit'
        if (Test-Path -LiteralPath (Join-Path $nestedProj '.git')) { throw 'Failed Test 36o (nested project root): fixture has a .git at the nested root.' }
        if (Test-Path -LiteralPath (Join-Path $nestedProj '.gitmodules')) { throw 'Failed Test 36o (nested project root): fixture has a .gitmodules at the nested root.' }
        & git -C $nestedHost submodule deinit -f apps/demo/.promptkit 2>&1 | Out-Null
        if (Test-Path -LiteralPath (Join-Path $nestedProj '.promptkit/.git')) { throw 'Failed Test 36o (nested project root): deinit left a .git entry.' }
        New-AssertKitCopy $nestedRunner
        $env:PROMPTKIT_NO_PREFLIGHT = '1'
        try {
            $nested = Invoke-InitAssert -InitPath (Join-Path $nestedRunner 'init.ps1') -ProjectPath $nestedProj -InstallProfile lite
        } finally {
            Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue
        }
        if ($nested.ExitCode -ne 0) { throw "Failed Test 36o (nested project root): expected exit 0, got $($nested.ExitCode)." }
        if ($nested.Output.Contains('Remove-Item -Recurse -Force .promptkit')) { throw 'Failed Test 36o (nested project root): a submodule registered from a nested project root was classified as a courier copy.' }
        $nestedCmd = Get-PrintedRecoveryCommand $nested.Output
        if ([string]::IsNullOrEmpty($nestedCmd)) { throw 'Failed Test 36o (nested project root): no printed recovery command.' }
        $null = Invoke-RecoveryCommand -HostPath $nestedProj -Command $nestedCmd
        if (-not (Test-Path -LiteralPath (Join-Path $nestedProj '.promptkit/init.ps1'))) { throw 'Failed Test 36o (nested project root): the printed command did not restore the kit.' }
        if ((Get-SubmodulePrefix $nestedProj) -ne ' ') { throw 'Failed Test 36o (nested project root): the printed command left the submodule out of sync.' }

        # Test 36p: the QUICKSTART removal recipe, executed. QUICKSTART.md's
        # ## Removing PromptKit OS section tells a reader how to take a
        # submodule install out, and until now nothing read that section. The
        # previous text inspected the kit with `git -C .promptkit log --branches`,
        # which misses a commit made on a detached HEAD, and resolved the module
        # name AFTER `git rm`, by which point .gitmodules is empty. This fixture
        # pulls the commands out of that section and runs them in the order
        # QUICKSTART.md prints them, against a kit registered under a name that
        # differs from its path, holds a commit reachable from no branch, and
        # ignores a file of its own. The bash fence is POSIX shell, so it runs
        # through bash; the subject is the QUICKSTART.md text, not the
        # PowerShell twin. This twin does NOT execute the PowerShell removal
        # commands: it executes the POSIX recipe through bash and pins the
        # PowerShell fence by shape below.
        $quickstartText = [System.IO.File]::ReadAllText((Join-Path $RepoRoot 'QUICKSTART.md'))
        # Read only the ## Removing PromptKit OS section: enter at its heading
        # and leave at the next level-2 heading, so no other fence in the
        # document can match. Inside it, read the plain bash fence a reader
        # copies. The bash twin reads the same section and fence with awk, so
        # both twins see the same commands.
        $quickstartCommands = @()
        $quickstartInSection = $false
        $quickstartInFence = $false
        foreach ($quickstartLine in $quickstartText.Split([char]10)) {
            $quickstartTrimmed = $quickstartLine.TrimEnd([char]13)
            if ($quickstartTrimmed -eq '## Removing PromptKit OS') { $quickstartInSection = $true; continue }
            if ($quickstartInSection -and $quickstartTrimmed.StartsWith('## ')) { $quickstartInSection = $false; continue }
            if (-not $quickstartInSection) { continue }
            if ($quickstartTrimmed -eq '```bash') { $quickstartInFence = $true; continue }
            if ($quickstartInFence -and $quickstartTrimmed -eq '```') { $quickstartInFence = $false; continue }
            if (-not $quickstartInFence) { continue }
            if ($quickstartTrimmed.StartsWith('name=') -or $quickstartTrimmed.StartsWith('git --git-dir=') -or $quickstartTrimmed.StartsWith('git submodule deinit ') -or $quickstartTrimmed.StartsWith('git rm ')) {
                $quickstartCommands += $quickstartTrimmed
            }
        }
        if ($quickstartCommands.Count -ne 5) { throw "Failed Test 36p (QUICKSTART removal): expected 5 removal commands in the QUICKSTART.md Removing section bash fence, found $($quickstartCommands.Count)." }
        $readmeKitRepo = Join-Path $TestRoot 'readme-kitrepo'
        $readmeHost = Join-Path $TestRoot 'readme-host'
        New-AssertKitCopy $readmeKitRepo
        # The kit ignores a file of its own, the way a real checkout would. The
        # note warns that a non-forced deinit deletes such a file without
        # refusing, and that a plain `status --short` never mentions it.
        [System.IO.File]::WriteAllText((Join-Path $readmeKitRepo '.gitignore'), 'private.env' + [char]10, $utf8NoBom)
        & git -C $readmeKitRepo init -q
        & git -C $readmeKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid add -A
        & git -C $readmeKitRepo -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'fixture kit'
        New-Item -ItemType Directory -Path $readmeHost -Force | Out-Null
        & git -C $readmeHost init -q
        $readmeUrl = $readmeKitRepo -replace '\\', '/'
        # The name carries a space: the awk lookup the note used to print splits
        # on whitespace and returns nothing for it, and an unquoted
        # `modules/$name` expansion dies on the second word.
        & git -c protocol.file.allow=always -C $readmeHost submodule add -q --name 'my kit' $readmeUrl .promptkit
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): fixture submodule add failed.' }
        & git -C $readmeHost -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'add kit'
        & git -C (Join-Path $readmeHost '.promptkit') checkout -q --detach
        & git -C (Join-Path $readmeHost '.promptkit') -c user.name=Fixture -c user.email=fixture@example.invalid commit -q --allow-empty -m 'kit detached only commit'
        $readmeDetached = (& git -C (Join-Path $readmeHost '.promptkit') rev-parse HEAD).Trim()
        # Record the detached commit in the host so the checkout is not itself a
        # local modification: the recipe below is the plain one, and a modified
        # gitlink would make the non-forced deinit refuse before the inspection
        # is exercised.
        & git -C $readmeHost -c user.name=Fixture -c user.email=fixture@example.invalid add .promptkit
        & git -C $readmeHost -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'record detached kit'
        # The ignored file is the one a reader would lose. It does not dirty the
        # host: git reports nothing for it, which is why the note's inspection
        # passes --ignored.
        [System.IO.File]::WriteAllText((Join-Path $readmeHost '.promptkit/private.env'), 'SECRET=1' + [char]10, $utf8NoBom)
        if ((& git -C $readmeHost status --porcelain)) { throw 'Failed Test 36p (QUICKSTART removal): fixture host is not clean.' }
        $readmeNameCmd = $quickstartCommands[0]
        $readmeLogCmd = $quickstartCommands[1]
        $readmeStatusCmd = $quickstartCommands[2]
        $readmeDeinitCmd = $quickstartCommands[3]
        $readmeRmCmd = $quickstartCommands[4]
        # QUICKSTART.md carries a PowerShell twin for the same recipe in the same
        # section. Nothing here executes it, so pin its shape: a Windows reader
        # must get the same inspection and the same removal.
        $readmePsFence = @()
        $readmeInPsFence = $false
        $quickstartInPsSection = $false
        foreach ($quickstartLine in $quickstartText.Split([char]10)) {
            $quickstartTrimmed = $quickstartLine.TrimEnd([char]13)
            if ($quickstartTrimmed -eq '## Removing PromptKit OS') { $quickstartInPsSection = $true; continue }
            if ($quickstartInPsSection -and $quickstartTrimmed.StartsWith('## ')) { $quickstartInPsSection = $false; continue }
            if (-not $quickstartInPsSection) { continue }
            if ($quickstartTrimmed -eq '```powershell') { $readmeInPsFence = $true; continue }
            if ($readmeInPsFence -and $quickstartTrimmed -eq '```') { $readmeInPsFence = $false; continue }
            if ($readmeInPsFence) { $readmePsFence += $quickstartTrimmed }
        }
        if (-not ($readmePsFence | Where-Object { $_ -like '$name = git config --file .gitmodules --list --name-only*' })) { throw 'Failed Test 36p (QUICKSTART removal): the PowerShell twin does not resolve the module name from .gitmodules.' }
        if (-not ($readmePsFence | Where-Object { $_ -eq 'git "--git-dir=$gitDir" --work-tree=.promptkit status --short --ignored' })) { throw 'Failed Test 36p (QUICKSTART removal): the PowerShell twin does not inspect the kit with --ignored.' }
        if (-not ($readmePsFence | Where-Object { $_ -eq 'git submodule deinit .promptkit' })) { throw 'Failed Test 36p (QUICKSTART removal): the PowerShell twin does not deinit the submodule.' }
        if (-not ($readmePsFence | Where-Object { $_ -eq 'git rm .promptkit' })) { throw 'Failed Test 36p (QUICKSTART removal): the PowerShell twin does not remove the gitlink.' }
        # Run one QUICKSTART.md command through bash from the project root, the way a
        # reader would, and return its stdout. The command goes into a script
        # file rather than a "-c" argument: ProcessStartInfo.Arguments is a
        # single string that Windows re-splits, so a command containing spaces
        # would reach bash as several arguments and only the first would run.
        $readmeBash = (Get-Command bash -ErrorAction SilentlyContinue)
        if ($null -eq $readmeBash) { throw 'Failed Test 36p (QUICKSTART removal): bash is required to execute the QUICKSTART recipe and was not found on PATH.' }
        $readmeScript = Join-Path $TestRoot 'readme-command.sh'
        $readmeRun = {
            param([string]$Command)
            [System.IO.File]::WriteAllText($readmeScript, "#!/usr/bin/env bash`nset -euo pipefail`n" + $Command + "`n", $utf8NoBom)
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $readmeBash.Source
            $psi.Arguments = '"' + $readmeScript + '"'
            $psi.WorkingDirectory = $readmeHost
            $psi.UseShellExecute = $false
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError = $true
            $psi.EnvironmentVariables['GIT_ALLOW_PROTOCOL'] = 'file'
            $proc = [System.Diagnostics.Process]::Start($psi)
            $stdout = $proc.StandardOutput.ReadToEnd()
            $null = $proc.StandardError.ReadToEnd()
            $proc.WaitForExit()
            return [pscustomobject]@{ ExitCode = $proc.ExitCode; Output = $stdout }
        }
        # The name has to be resolved while .gitmodules still records it.
        $readmeName = (& $readmeRun ($readmeNameCmd + '; printf ' + [char]39 + '%s' + [char]39 + ' "$name"'))
        if ($readmeName.ExitCode -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the name-resolution command failed.' }
        if ($readmeName.Output.Trim() -ne 'my kit') { throw "Failed Test 36p (QUICKSTART removal): resolved module name was '$($readmeName.Output.Trim())', expected 'my kit'." }
        # A reader runs the recipe in one shell, so the resolved name is still
        # set when the later commands run. Each command here is a separate bash
        # process, so the name is exported into the child environment instead.
        $env:name = $readmeName.Output.Trim()
        # ...which the awk lookup the note used to print does not: it splits the
        # name on whitespace and comes back empty.
        $readmeOldName = & $readmeRun 'git config --file .gitmodules --get-regexp ''^submodule\..*\.path$'' | awk ''$2==".promptkit"{sub(/^submodule\./,"",$1); sub(/\.path$/,"",$1); print $1}'''
        if ($readmeOldName.Output.Trim() -ne '') { throw 'Failed Test 36p (QUICKSTART removal): the awk lookup resolved a name containing a space, so the fixture no longer distinguishes the two forms.' }
        # ...and the unquoted `modules/$name` expansion the note used to print
        # splits the name into two arguments and dies on the second.
        $readmeOldGitDir = & $readmeRun 'git rev-parse --git-path modules/$name'
        if ($readmeOldGitDir.ExitCode -eq 0) { throw 'Failed Test 36p (QUICKSTART removal): the unquoted module path resolved, so the fixture no longer distinguishes the two forms.' }
        # The inspection has to find a commit that no branch points at.
        $readmeLog = & $readmeRun $readmeLogCmd
        if ($readmeLog.ExitCode -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the inspection command failed.' }
        if (-not $readmeLog.Output.Contains($readmeDetached.Substring(0, 7))) { throw 'Failed Test 36p (QUICKSTART removal): the inspection command did not list the detached-only commit.' }
        # ...which the --branches form QUICKSTART.md used to print does not.
        $readmeOldLog = & $readmeRun 'git -C .promptkit log --oneline --branches --not --remotes'
        if ($readmeOldLog.Output.Trim() -ne '') { throw 'Failed Test 36p (QUICKSTART removal): the --branches form listed the detached-only commit, so the fixture no longer distinguishes the two forms.' }
        # The kit's ignored file is invisible to a plain status and visible to
        # the --ignored form the note prints.
        $readmePlainStatus = & $readmeRun 'git --git-dir="$(git rev-parse --git-path "modules/$name")" --work-tree=.promptkit status --short'
        if ($readmePlainStatus.ExitCode -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the plain status command failed.' }
        if ($readmePlainStatus.Output.Trim() -ne '') { throw 'Failed Test 36p (QUICKSTART removal): the plain status command reported the ignored file, so the fixture no longer distinguishes the two forms.' }
        $readmeStatus = & $readmeRun $readmeStatusCmd
        if ($readmeStatus.ExitCode -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the status command failed.' }
        if ($readmeStatus.Output -notmatch '(?m)^!! private\.env\r?$') { throw 'Failed Test 36p (QUICKSTART removal): the --ignored status command did not report the ignored file.' }
        # Deinitializing empties the work tree, so `git -C .promptkit` answers
        # about the HOST repository from then on; the module-repository form
        # keeps answering about the kit.
        # A non-forced deinit does not refuse for an ignored file: it exits 0 and
        # the file is gone, which is the silent loss the note warns about.
        $readmeDeinit = & $readmeRun $readmeDeinitCmd
        if ($readmeDeinit.ExitCode -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the deinit command refused a kit holding only ignored files, but QUICKSTART.md says it exits 0.' }
        if (Test-Path -LiteralPath (Join-Path $readmeHost '.promptkit/.git')) { throw 'Failed Test 36p (QUICKSTART removal): deinit left a .git entry in the kit.' }
        if (Test-Path -LiteralPath (Join-Path $readmeHost '.promptkit/private.env')) { throw 'Failed Test 36p (QUICKSTART removal): the ignored file survived the deinit, so the silent-deletion warning is untested.' }
        $readmeToplevel = & $readmeRun 'git -C .promptkit rev-parse --show-toplevel'
        if ($readmeToplevel.Output.Trim() -eq (Join-Path $readmeHost '.promptkit')) { throw 'Failed Test 36p (QUICKSTART removal): the deinitialized kit still resolves to itself, so the guard this fixture covers is untested.' }
        $readmeLogAfter = & $readmeRun $readmeLogCmd
        if (-not $readmeLogAfter.Output.Contains($readmeDetached.Substring(0, 7))) { throw 'Failed Test 36p (QUICKSTART removal): the inspection command stopped finding the detached-only commit after deinit.' }
        # The removal completes, and the leftover module repository is what makes
        # a later re-add ask for --force, exactly as QUICKSTART.md says.
        $readmeRm = & $readmeRun $readmeRmCmd
        if ($readmeRm.ExitCode -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the removal command failed.' }
        & git -C $readmeHost -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m 'remove kit'
        if ((& git -C $readmeHost ls-files -s -- .promptkit)) { throw 'Failed Test 36p (QUICKSTART removal): the gitlink survived the removal.' }
        # -Force: on Linux a dot-prefixed file is hidden, and Get-Item without it
        # throws 'Could not find item' for a file that is right there.
        if ((Get-Item -LiteralPath (Join-Path $readmeHost '.gitmodules') -Force).Length -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): .gitmodules still records the submodule after removal.' }
        & git -c protocol.file.allow=always -C $readmeHost submodule add -q --name 'my kit' $readmeUrl .promptkit 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { throw 'Failed Test 36p (QUICKSTART removal): QUICKSTART.md says a leftover module repository makes a later re-add ask for --force, but it succeeded without it.' }
        & git -c protocol.file.allow=always -C $readmeHost submodule add -q --force --name 'my kit' $readmeUrl .promptkit 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Failed Test 36p (QUICKSTART removal): the --force re-add QUICKSTART.md names failed.' }
        if ((Get-SubmodulePrefix $readmeHost) -ne ' ') { throw 'Failed Test 36p (QUICKSTART removal): the --force re-add left the submodule out of sync.' }

        # Test 37: manifest coverage guard. Every engine-relative path the
        # installers resolve must be a row of scripts/setup-assert-files.txt or sit
        # on the exemption list below with a written reason. The manifest is what
        # the installer uses to decide whether a staged kit is complete, so a hard
        # dependency that escapes it makes the installer call a kit complete and
        # then advertise an upgrade command that dies at the first step needing the
        # missing file. The guard makes that rule mechanical instead of resting on
        # review.
        $manifestRows = @()
        foreach ($manifestRow in [System.IO.File]::ReadAllLines((Join-Path $RepoRoot 'scripts/setup-assert-files.txt'))) {
            $manifestLine = $manifestRow.Trim()
            if ($manifestLine -eq '' -or $manifestLine.StartsWith('#')) { continue }
            $manifestRows += $manifestLine.Split('|')[0].Trim()
        }
        if ($manifestRows.Count -lt 10) { throw "Failed Test 37 (manifest guard): expected at least 10 manifest rows, found $($manifestRows.Count)." }
        $manifestExemptions = @(
            '..|path arithmetic: the project root is derived from the engine directory, not read from it',
            '.git|engine identity probe: distinguishes a direct clone from a staged copy; a staged copy legitimately has none',
            'templates/agent-directive-lite-template.md|optional: the installer falls back to the full directive template with a warning',
            'templates/terminal-banner.txt|cosmetic: guarded by a file test and only drawn on an interactive setup',
            'templates/state-tracker-template.md|existence-guarded: docs/STATE.md is only seeded when the template is present',
            'templates/pull-request-template.md|existence-guarded: the PR template is only copied when present',
            'templates/github-issue-template.md|existence-guarded: the issue template is only copied when present'
        )
        $manifestExemptPaths = @{}
        foreach ($manifestEntry in $manifestExemptions) {
            $manifestParts = $manifestEntry.Split('|', 2)
            if ($manifestParts.Count -ne 2 -or [string]::IsNullOrWhiteSpace($manifestParts[1])) { throw "Failed Test 37 (manifest guard): exemption '$manifestEntry' carries no written reason." }
            $manifestExemptPaths[$manifestParts[0]] = $manifestParts[1]
        }
        $manifestGuard = {
            param([string]$EnginePath, [string]$Pattern)
            $engineText = [System.IO.File]::ReadAllText($EnginePath)
            $refs = @()
            foreach ($match in [regex]::Matches($engineText, $Pattern)) {
                $refs += $match.Groups[1].Value
            }
            $refs = @($refs | Sort-Object -Unique)
            if ($refs.Count -lt 10) { throw "Failed Test 37 (manifest guard): extracted only $($refs.Count) references from $(Split-Path -Leaf $EnginePath); the extraction pattern has gone stale." }
            foreach ($ref in $refs) {
                if ($manifestRows -contains $ref) { continue }
                if ($manifestExemptPaths.ContainsKey($ref)) { continue }
                throw "Failed Test 37 (manifest guard): $(Split-Path -Leaf $EnginePath) resolves '$ref', which is neither a row of scripts/setup-assert-files.txt nor an exemption with a written reason."
            }
        }
        # The pattern is parenthesised: in command-argument mode PowerShell does
        # not evaluate "+" concatenation, so an unparenthesised expression would
        # pass only its first fragment as the pattern.
        & $manifestGuard (Join-Path $RepoRoot 'init.sh') ('\$SCRIPT_DIR/([^"' + [char]39 + '\s)]+)')
        & $manifestGuard (Join-Path $RepoRoot 'init.ps1') ('Join-Path\s+\$(?:ScriptDir|PSScriptRoot)\s+["' + [char]39 + ']([^"' + [char]39 + ']+)["' + [char]39 + ']')
        # An exemption that no longer matches anything is a stale reason: removing
        # or renaming a reference must also retire its exemption.
        $installerText = [System.IO.File]::ReadAllText((Join-Path $RepoRoot 'init.sh')) + [System.IO.File]::ReadAllText((Join-Path $RepoRoot 'init.ps1'))
        foreach ($manifestPath in $manifestExemptPaths.Keys) {
            if (-not $installerText.Contains($manifestPath)) { throw "Failed Test 37 (manifest guard): exemption '$manifestPath' no longer matches any installer reference; retire it with the reference it excused." }
        }
        }
    } finally {
        if ($null -eq $savedNoInteractive) { Remove-Item Env:\PROMPTKIT_NO_INTERACTIVE -ErrorAction SilentlyContinue } else { $env:PROMPTKIT_NO_INTERACTIVE = $savedNoInteractive }
        if ($null -eq $savedNoPreflight) { Remove-Item Env:\PROMPTKIT_NO_PREFLIGHT -ErrorAction SilentlyContinue } else { $env:PROMPTKIT_NO_PREFLIGHT = $savedNoPreflight }
        # Test 36p exports the resolved submodule name so the later QUICKSTART.md
        # commands see it, the way one shell would; drop it here so a failure
        # inside the fixture cannot leak it into a later scenario.
        Remove-Item Env:\name -ErrorAction SilentlyContinue
    }

    if ($Shard -eq 0 -or $Shard -eq 1) {
    # Test 39a-39f: directive-block strip mode parity with the bash suite
    # (issue #814). The PowerShell twin had no strip-mode coverage; these run
    # the real init.ps1 against the same fixtures the bash suite uses.

    function Invoke-StripAssert {
        param([string]$StripRoot, [string[]]$StripArgs = @())
        $stripArgList = @("--strip-directives") + $StripArgs + @($StripRoot)
        return (Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens $stripArgList)
    }

    # Test 39a: mixed prose survives, a whitespace-only host file is deleted,
    # and the user-owned paths are untouched.
    $stripMixed = Join-Path $TestRoot "strip_mixed"
    New-Item -ItemType Directory -Path (Join-Path $stripMixed "docs") -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $stripMixed ".promptkit") -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripMixed "AGENTS.md"), "Custom prose.`n`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n`nAfter.", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $stripMixed "CLAUDE.md"), "<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n`n `n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $stripMixed "PROMPTKIT.md"), "user profile`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path (Join-Path $stripMixed "docs") "STATE.md"), "# State`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path (Join-Path $stripMixed ".promptkit") "init.sh"), "kit file`n", $utf8NoBom)
    $mixedProfileHash = (Get-FileHash -LiteralPath (Join-Path $stripMixed "PROMPTKIT.md") -Algorithm SHA256).Hash
    $mixedStateHash = (Get-FileHash -LiteralPath (Join-Path (Join-Path $stripMixed "docs") "STATE.md") -Algorithm SHA256).Hash
    $mixedKitHash = (Get-FileHash -LiteralPath (Join-Path (Join-Path $stripMixed ".promptkit") "init.sh") -Algorithm SHA256).Hash
    $mixedRun = Invoke-StripAssert -StripRoot $stripMixed
    if ($mixedRun.ExitCode -ne 0) { throw "Failed Test 39a (strip mixed): exit $($mixedRun.ExitCode): $($mixedRun.Output)" }
    $mixedAgents = [System.IO.File]::ReadAllText((Join-Path $stripMixed "AGENTS.md"))
    if (-not $mixedAgents.Contains("Custom prose.") -or -not $mixedAgents.Contains("After.")) {
        throw "Failed Test 39a (strip mixed): custom prose did not survive: $mixedAgents"
    }
    if ($mixedAgents.Contains("PROMPTKIT_START")) { throw "Failed Test 39a (strip mixed): directive marker survived." }
    if (Test-Path -LiteralPath (Join-Path $stripMixed "CLAUDE.md")) { throw "Failed Test 39a (strip mixed): whitespace-only host file was not deleted." }
    if ((Get-FileHash -LiteralPath (Join-Path $stripMixed "PROMPTKIT.md") -Algorithm SHA256).Hash -ne $mixedProfileHash) { throw "Failed Test 39a (strip mixed): PROMPTKIT.md was modified." }
    if ((Get-FileHash -LiteralPath (Join-Path (Join-Path $stripMixed "docs") "STATE.md") -Algorithm SHA256).Hash -ne $mixedStateHash) { throw "Failed Test 39a (strip mixed): docs/STATE.md was modified." }
    if ((Get-FileHash -LiteralPath (Join-Path (Join-Path $stripMixed ".promptkit") "init.sh") -Algorithm SHA256).Hash -ne $mixedKitHash) { throw "Failed Test 39a (strip mixed): .promptkit/init.sh was modified." }

    # Test 39b: CRLF and no-final-newline EOF state are byte-preserved.
    $stripBytes = Join-Path $TestRoot "strip_bytes"
    New-Item -ItemType Directory -Path $stripBytes -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripBytes "AGENTS.md"), "# Windows file`r`n`r`n<!-- PROMPTKIT_START -->`r`ndirective`r`n<!-- PROMPTKIT_END -->`r`n`r`nTail.`r`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $stripBytes ".cursorrules"), "Keep me`n`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->", $utf8NoBom)
    $bytesRun = Invoke-StripAssert -StripRoot $stripBytes
    if ($bytesRun.ExitCode -ne 0) { throw "Failed Test 39b (strip bytes): exit $($bytesRun.ExitCode): $($bytesRun.Output)" }
    $latin1 = [System.Text.Encoding]::GetEncoding(28591)
    $expectedAgents = $latin1.GetBytes("# Windows file`r`n`r`n`r`nTail.`r`n")
    $actualAgents = [System.IO.File]::ReadAllBytes((Join-Path $stripBytes "AGENTS.md"))
    if ([Convert]::ToBase64String($actualAgents) -ne [Convert]::ToBase64String($expectedAgents)) { throw "Failed Test 39b (strip bytes): CRLF bytes not preserved." }
    $expectedCursor = $latin1.GetBytes("Keep me`n`n")
    $actualCursor = [System.IO.File]::ReadAllBytes((Join-Path $stripBytes ".cursorrules"))
    if ([Convert]::ToBase64String($actualCursor) -ne [Convert]::ToBase64String($expectedCursor)) { throw "Failed Test 39b (strip bytes): EOF bytes not preserved." }

    # Test 39c: --dry-run reports the same plan and writes nothing.
    $stripDry = Join-Path $TestRoot "strip_dry"
    New-Item -ItemType Directory -Path $stripDry -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripDry "AGENTS.md"), "Prose.`n`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $stripDry "CLAUDE.md"), "<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n`n", $utf8NoBom)
    $dryAgentsBefore = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes((Join-Path $stripDry "AGENTS.md")))
    $dryClaudeBefore = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes((Join-Path $stripDry "CLAUDE.md")))
    $dryRun = Invoke-StripAssert -StripRoot $stripDry -StripArgs @("--dry-run")
    if ($dryRun.ExitCode -ne 0) { throw "Failed Test 39c (strip dry-run): exit $($dryRun.ExitCode): $($dryRun.Output)" }
    if (-not $dryRun.Output.Contains("would strip AGENTS.md")) { throw "Failed Test 39c (strip dry-run): missing AGENTS.md plan line." }
    if (-not $dryRun.Output.Contains("would delete CLAUDE.md")) { throw "Failed Test 39c (strip dry-run): missing CLAUDE.md plan line." }
    if (-not $dryRun.Output.Contains("Nothing was written")) { throw "Failed Test 39c (strip dry-run): missing immutability notice." }
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes((Join-Path $stripDry "AGENTS.md"))) -ne $dryAgentsBefore) { throw "Failed Test 39c (strip dry-run): AGENTS.md mutated." }
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes((Join-Path $stripDry "CLAUDE.md"))) -ne $dryClaudeBefore) { throw "Failed Test 39c (strip dry-run): CLAUDE.md mutated." }

    # Test 39d: malformed and reversed marker pairs are refused before any write.
    $stripBad = Join-Path $TestRoot "strip_bad"
    New-Item -ItemType Directory -Path $stripBad -Force | Out-Null
    $badAgents = Join-Path $stripBad "AGENTS.md"
    [System.IO.File]::WriteAllText($badAgents, "A`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    $badHashBefore = (Get-FileHash -LiteralPath $badAgents -Algorithm SHA256).Hash
    $badRun = Invoke-StripAssert -StripRoot $stripBad
    if ($badRun.ExitCode -ne 1) { throw "Failed Test 39d (strip double block): expected exit 1, got $($badRun.ExitCode)." }
    if (-not $badRun.Output.Contains("Cannot strip AGENTS.md")) { throw "Failed Test 39d (strip double block): refusal message missing." }
    if ((Get-FileHash -LiteralPath $badAgents -Algorithm SHA256).Hash -ne $badHashBefore) { throw "Failed Test 39d (strip double block): file mutated." }
    [System.IO.File]::WriteAllText($badAgents, "A`n<!-- PROMPTKIT_END -->`nd`n<!-- PROMPTKIT_START -->`n", $utf8NoBom)
    $revHashBefore = (Get-FileHash -LiteralPath $badAgents -Algorithm SHA256).Hash
    $revRun = Invoke-StripAssert -StripRoot $stripBad
    if ($revRun.ExitCode -ne 1) { throw "Failed Test 39d (strip reversed): expected exit 1, got $($revRun.ExitCode)." }
    if (-not $revRun.Output.Contains("Cannot strip AGENTS.md")) { throw "Failed Test 39d (strip reversed): refusal message missing." }
    if ((Get-FileHash -LiteralPath $badAgents -Algorithm SHA256).Hash -ne $revHashBefore) { throw "Failed Test 39d (strip reversed): file mutated." }

    # Test 39e: the .promptkit/ removal hint is door-matched.
    $stripHintCourier = Join-Path $TestRoot "strip_hint_courier"
    New-Item -ItemType Directory -Path (Join-Path $stripHintCourier ".promptkit") -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripHintCourier "AGENTS.md"), "<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    $hintCourierRun = Invoke-StripAssert -StripRoot $stripHintCourier
    if (-not $hintCourierRun.Output.Contains("Remove-Item -Recurse -Force .promptkit")) { throw "Failed Test 39e (courier hint): missing PowerShell removal command." }
    if ($hintCourierRun.Output.Contains("git submodule deinit")) { throw "Failed Test 39e (courier hint): printed submodule commands." }
    if (-not $hintCourierRun.Output.Contains("PROMPTKIT.md, docs/STATE.md and .promptkit/ are yours")) { throw "Failed Test 39e (courier hint): missing ownership notice." }
    $stripHintSubmodule = Join-Path $TestRoot "strip_hint_submodule"
    New-Item -ItemType Directory -Path (Join-Path $stripHintSubmodule ".promptkit") -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripHintSubmodule "AGENTS.md"), "<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path (Join-Path $stripHintSubmodule ".promptkit") ".git"), "gitdir: ../.git/modules/promptkit`n", $utf8NoBom)
    $hintSubmoduleRun = Invoke-StripAssert -StripRoot $stripHintSubmodule
    if (-not $hintSubmoduleRun.Output.Contains("git submodule deinit .promptkit")) { throw "Failed Test 39e (submodule hint): missing deinit command." }
    if (-not $hintSubmoduleRun.Output.Contains("git rm .promptkit")) { throw "Failed Test 39e (submodule hint): missing git rm command." }
    if ($hintSubmoduleRun.Output.Contains("Remove-Item -Recurse -Force .promptkit")) { throw "Failed Test 39e (submodule hint): printed courier command." }
    $stripHintNone = Join-Path $TestRoot "strip_hint_none"
    New-Item -ItemType Directory -Path $stripHintNone -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripHintNone "AGENTS.md"), "<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    $hintNoneRun = Invoke-StripAssert -StripRoot $stripHintNone
    if ($hintNoneRun.Output.Contains("Remove-Item -Recurse -Force .promptkit") -or $hintNoneRun.Output.Contains("git submodule deinit")) { throw "Failed Test 39e (no kit): printed a removal command." }

    # Test 39f: protected paths are refused by canonical identity, including the
    # Windows separator form and an in-repo symlink alias.
    $stripAlias = Join-Path $TestRoot "strip_alias"
    New-Item -ItemType Directory -Path (Join-Path $stripAlias "docs") -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $stripAlias "PROMPTKIT.md"), "user profile`n`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path (Join-Path $stripAlias "docs") "STATE.md"), "# State`n`n<!-- PROMPTKIT_START -->`nd`n<!-- PROMPTKIT_END -->`n", $utf8NoBom)
    $aliasProfileHash = (Get-FileHash -LiteralPath (Join-Path $stripAlias "PROMPTKIT.md") -Algorithm SHA256).Hash
    $aliasStateHash = (Get-FileHash -LiteralPath (Join-Path (Join-Path $stripAlias "docs") "STATE.md") -Algorithm SHA256).Hash
    $aliasTargets = @("./PROMPTKIT.md", "docs/./STATE.md", "docs//STATE.md")
    # Single quotes keep the backslash literal: this is the Windows separator
    # form, not a PowerShell escape. A double-quoted backtick here produced
    # "docsSTATE.md" and made Test 39f assert on a non-existent path in CI.
    if ($IsWindows) { $aliasTargets += 'docs\STATE.md' }
    foreach ($aliasTarget in $aliasTargets) {
        $aliasRun = Invoke-StripAssert -StripRoot $stripAlias -StripArgs @("--target=$aliasTarget")
        if ($aliasRun.ExitCode -ne 1) { throw "Failed Test 39f (protected alias $aliasTarget): expected exit 1, got $($aliasRun.ExitCode)." }
        if (-not $aliasRun.Output.Contains("protected PromptKit path")) { throw "Failed Test 39f (protected alias $aliasTarget): refusal message missing." }
    }
    if ((Get-FileHash -LiteralPath (Join-Path $stripAlias "PROMPTKIT.md") -Algorithm SHA256).Hash -ne $aliasProfileHash) { throw "Failed Test 39f (protected alias): PROMPTKIT.md was modified." }
    if ((Get-FileHash -LiteralPath (Join-Path (Join-Path $stripAlias "docs") "STATE.md") -Algorithm SHA256).Hash -ne $aliasStateHash) { throw "Failed Test 39f (protected alias): docs/STATE.md was modified." }
    $aliasLinkCreated = $false
    try {
        New-Item -ItemType SymbolicLink -Path (Join-Path $stripAlias "alias-rules.md") -Target (Join-Path $stripAlias "PROMPTKIT.md") -ErrorAction Stop | Out-Null
        $aliasLinkCreated = $true
    } catch {
        Write-Output "  SKIP: symbolic link creation unsupported on this host (strip alias)"
    }
    if ($aliasLinkCreated) {
        $aliasLinkRun = Invoke-StripAssert -StripRoot $stripAlias -StripArgs @("--target=alias-rules.md")
        if ($aliasLinkRun.ExitCode -ne 1) { throw "Failed Test 39f (symlink alias): expected exit 1, got $($aliasLinkRun.ExitCode)." }
        if (-not $aliasLinkRun.Output.Contains("protected PromptKit path")) { throw "Failed Test 39f (symlink alias): refusal message missing." }
        if ((Get-FileHash -LiteralPath (Join-Path $stripAlias "PROMPTKIT.md") -Algorithm SHA256).Hash -ne $aliasProfileHash) { throw "Failed Test 39f (symlink alias): PROMPTKIT.md was modified." }
    }
    # Test 39g: a host candidate that is a hard link to a user-owned PromptKit
    # file is refused by file identity, not by path (#818). Canonicalisation on
    # both sides cannot see a hard link, so #814's alias check let it through.
    $nl = [Environment]::NewLine
    $hardLinkSpecs = @(
        @{ Candidate = "AGENTS.md"; Target = "PROMPTKIT.md"; Expected = "protected PromptKit path" }
        @{ Candidate = ".cursorrules"; Target = "docs/STATE.md"; Expected = "protected PromptKit path" }
        @{ Candidate = "CLAUDE.md"; Target = ".promptkit/rules.md"; Expected = "inside the protected .promptkit/ directory" }
    )
    $hardLinkIndex = 0
    $hardLinkRefused = 0
    $hardLinkSkipped = 0
    foreach ($hardLinkSpec in $hardLinkSpecs) {
        $hardLinkIndex++
        $stripHardLink = Join-Path $TestRoot ("strip_hardlink_" + $hardLinkIndex)
        New-Item -ItemType Directory -Path (Join-Path $stripHardLink "docs") -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $stripHardLink ".promptkit") -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $stripHardLink "PROMPTKIT.md"), ([string]::Join($nl, @("user profile", "", "<!-- PROMPTKIT_START -->", "d", "<!-- PROMPTKIT_END -->")) + $nl), $utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path (Join-Path $stripHardLink "docs") "STATE.md"), ([string]::Join($nl, @("# State", "", "<!-- PROMPTKIT_START -->", "d", "<!-- PROMPTKIT_END -->")) + $nl), $utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path (Join-Path $stripHardLink ".promptkit") "rules.md"), ([string]::Join($nl, @("kit rules", "", "<!-- PROMPTKIT_START -->", "d", "<!-- PROMPTKIT_END -->")) + $nl), $utf8NoBom)
        $hlProfileHash = (Get-FileHash -LiteralPath (Join-Path $stripHardLink "PROMPTKIT.md") -Algorithm SHA256).Hash
        $hlStateHash = (Get-FileHash -LiteralPath (Join-Path (Join-Path $stripHardLink "docs") "STATE.md") -Algorithm SHA256).Hash
        $hlKitHash = (Get-FileHash -LiteralPath (Join-Path (Join-Path $stripHardLink ".promptkit") "rules.md") -Algorithm SHA256).Hash
        $hardLinkCreated = $false
        try {
            New-Item -ItemType HardLink -Path (Join-Path $stripHardLink $hardLinkSpec.Candidate) -Target (Join-Path $stripHardLink $hardLinkSpec.Target) -ErrorAction Stop | Out-Null
            $hardLinkCreated = $true
        } catch {
            $hardLinkSkipped++
        }
        if (-not $hardLinkCreated) { continue }
        $hlRun = Invoke-StripAssert -StripRoot $stripHardLink
        if ($hlRun.ExitCode -ne 1) { throw "Failed Test 39g (hard link $($hardLinkSpec.Candidate) -> $($hardLinkSpec.Target)): expected exit 1, got $($hlRun.ExitCode)." }
        if (-not $hlRun.Output.Contains($hardLinkSpec.Expected)) { throw "Failed Test 39g (hard link $($hardLinkSpec.Candidate)): refusal did not name the identity rule." }
        if (-not $hlRun.Output.Contains($hardLinkSpec.Candidate)) { throw "Failed Test 39g (hard link $($hardLinkSpec.Candidate)): refusal did not name the file." }
        if ((Get-FileHash -LiteralPath (Join-Path $stripHardLink "PROMPTKIT.md") -Algorithm SHA256).Hash -ne $hlProfileHash) { throw "Failed Test 39g (hard link $($hardLinkSpec.Candidate)): PROMPTKIT.md was modified." }
        if ((Get-FileHash -LiteralPath (Join-Path (Join-Path $stripHardLink "docs") "STATE.md") -Algorithm SHA256).Hash -ne $hlStateHash) { throw "Failed Test 39g (hard link $($hardLinkSpec.Candidate)): docs/STATE.md was modified." }
        if ((Get-FileHash -LiteralPath (Join-Path (Join-Path $stripHardLink ".promptkit") "rules.md") -Algorithm SHA256).Hash -ne $hlKitHash) { throw "Failed Test 39g (hard link $($hardLinkSpec.Candidate)): .promptkit/rules.md was modified." }
        $hardLinkRefused++
    }
    if (($hardLinkRefused + $hardLinkSkipped) -ne $hardLinkSpecs.Count) { throw "Failed Test 39g (hard links): only $($hardLinkRefused + $hardLinkSkipped) of $($hardLinkSpecs.Count) candidates were exercised." }
    if ($hardLinkSkipped -gt 0) { Write-Output "  SKIP: hard link creation unsupported on this host (strip identity)" }

    # Test 39h: two names for one inode are planned once, so the file is never
    # stripped or backed up twice under two names (#818).
    $stripDedupe = Join-Path $TestRoot "strip_dedupe"
    New-Item -ItemType Directory -Path $stripDedupe -Force | Out-Null
    $dedupeBlock = [string]::Join($nl, @("Before", "", "<!-- PROMPTKIT_START -->", "d", "<!-- PROMPTKIT_END -->", "", "After")) + $nl
    $dedupeExpected = [string]::Join($nl, @("Before", "", "", "After")) + $nl
    [System.IO.File]::WriteAllText((Join-Path $stripDedupe ".cursorrules"), $dedupeBlock, $utf8NoBom)
    $dedupeLinkCreated = $false
    try {
        New-Item -ItemType HardLink -Path (Join-Path $stripDedupe "CONVENTIONS.md") -Target (Join-Path $stripDedupe ".cursorrules") -ErrorAction Stop | Out-Null
        $dedupeLinkCreated = $true
    } catch {
        Write-Output "  SKIP: hard link creation unsupported on this host (strip identity)"
    }
    if ($dedupeLinkCreated) {
        $dedupeRun = Invoke-StripAssert -StripRoot $stripDedupe
        if ($dedupeRun.ExitCode -ne 0) { throw "Failed Test 39h (hard-linked pair): exit $($dedupeRun.ExitCode): $($dedupeRun.Output)" }
        $dedupeStripLines = @(($dedupeRun.Output -split "\r?\n") | Where-Object { $_.StartsWith("  stripped ") })
        if ($dedupeStripLines.Count -ne 1) { throw "Failed Test 39h (hard-linked pair): $($dedupeStripLines.Count) strip lines for one inode." }
        if (-not $dedupeRun.Output.Contains("  stripped .cursorrules")) { throw "Failed Test 39h (hard-linked pair): the surviving name is not the first candidate." }
        if (-not $dedupeRun.Output.Contains("Removed PromptKit directives from 1 file(s).")) { throw "Failed Test 39h (hard-linked pair): the removal count did not collapse to one file." }
        if ([System.IO.File]::ReadAllText((Join-Path $stripDedupe ".cursorrules")) -ne $dedupeExpected) { throw "Failed Test 39h (hard-linked pair): the first name has the wrong bytes." }
        if ([System.IO.File]::ReadAllText((Join-Path $stripDedupe "CONVENTIONS.md")) -ne $dedupeExpected) { throw "Failed Test 39h (hard-linked pair): the second name for the same inode was not stripped." }
    }

    # Test 40a: a courier-style install carries no .git, so a later direct run
    # without an explicit --engine-version= keeps the identity the project
    # already carries instead of stamping "unknown" over it (#819).
    $engineKit = Join-Path $TestRoot "engine_gitless_kit"
    New-AssertKitCopy -Destination $engineKit
    $engineKitInit = Join-Path $engineKit "init.ps1"
    $engineHost = Join-Path $TestRoot "engine_gitless_host"
    New-Item -ItemType Directory -Path $engineHost -Force | Out-Null
    $engineFirstRes = Invoke-InitInProcess -ScriptPath $engineKitInit -ArgTokens @('-ProjectRoot', $engineHost, '--lite', '--solo-fast', '--host=agents', '--add-host=claude', '--engine-version=v2.6.1')
    $engineFirst = $engineFirstRes.Output
    if ($engineFirstRes.ExitCode -ne 0) { throw "Failed Test 40a (engine identity): the first install exited $($engineFirstRes.ExitCode): $engineFirst" }
    $engineStatePath = Join-Path (Join-Path $engineHost "docs") "STATE.md"
    $engineAgentsPath = Join-Path $engineHost "AGENTS.md"
    $engineState = [System.IO.File]::ReadAllText($engineStatePath)
    $engineAgents = [System.IO.File]::ReadAllText($engineAgentsPath)
    if (-not $engineState.Contains("- **Engine Version**: v2.6.1 @ unknown")) { throw "Failed Test 40a (engine identity): docs/STATE.md did not record v2.6.1: $engineState" }
    if (-not $engineAgents.Contains("Engine: v2.6.1 (unknown)")) { throw "Failed Test 40a (engine identity): AGENTS.md did not record v2.6.1." }
    $engineSecondRes = Invoke-InitInProcess -ScriptPath $engineKitInit -ArgTokens @('-ProjectRoot', $engineHost, '--lite', '--solo-fast', '--host=agents')
    $engineSecond = $engineSecondRes.Output
    if ($engineSecondRes.ExitCode -ne 0) { throw "Failed Test 40a (engine identity): the re-run exited $($engineSecondRes.ExitCode): $engineSecond" }
    $engineState = [System.IO.File]::ReadAllText($engineStatePath)
    $engineAgents = [System.IO.File]::ReadAllText($engineAgentsPath)
    if (-not $engineState.Contains("- **Engine Version**: v2.6.1 @ unknown")) { throw "Failed Test 40a (engine identity): a re-run without --engine-version= lost the stamp in docs/STATE.md: $engineState" }
    if (-not $engineAgents.Contains("Engine: v2.6.1 (unknown)")) { throw "Failed Test 40a (engine identity): a re-run without --engine-version= lost the stamp in AGENTS.md." }
    if ($engineAgents.Contains("Engine: unknown")) { throw "Failed Test 40a (engine identity): a re-run without --engine-version= degraded the identity to unknown." }
    # A host that already says "unknown" must not shadow a later host that still
    # carries a real stamp (#819): neutralize docs/STATE.md and AGENTS.md and let
    # the directive scan recover the identity from CLAUDE.md.
    $engineStateNeutral = [System.IO.File]::ReadAllText($engineStatePath).Replace('v2.6.1 @ unknown', 'unknown @ unknown')
    [System.IO.File]::WriteAllText($engineStatePath, $engineStateNeutral)
    $engineAgentsNeutral = [System.IO.File]::ReadAllText($engineAgentsPath).Replace('Engine: v2.6.1 (unknown)', 'Engine: unknown (unknown)')
    [System.IO.File]::WriteAllText($engineAgentsPath, $engineAgentsNeutral)
    $engineClaudePath = Join-Path $engineHost "CLAUDE.md"
    $engineClaude = [System.IO.File]::ReadAllText($engineClaudePath)
    if (-not $engineClaude.Contains("Engine: v2.6.1 (unknown)")) { throw "Failed Test 40a (engine identity): CLAUDE.md did not record v2.6.1." }
    $engineNeutralRes = Invoke-InitInProcess -ScriptPath $engineKitInit -ArgTokens @('-ProjectRoot', $engineHost, '--lite', '--solo-fast', '--host=agents', '--add-host=claude')
    $engineNeutral = $engineNeutralRes.Output
    if ($engineNeutralRes.ExitCode -ne 0) { throw "Failed Test 40a (engine identity): the neutralized re-run exited $($engineNeutralRes.ExitCode): $engineNeutral" }
    $engineState = [System.IO.File]::ReadAllText($engineStatePath)
    $engineAgents = [System.IO.File]::ReadAllText($engineAgentsPath)
    $engineClaude = [System.IO.File]::ReadAllText($engineClaudePath)
    if (-not $engineState.Contains("- **Engine Version**: v2.6.1 @ unknown")) { throw "Failed Test 40a (engine identity): an unknown state stamp shadowed a later valid host." }
    if (-not $engineAgents.Contains("Engine: v2.6.1 (unknown)")) { throw "Failed Test 40a (engine identity): an unknown host directive shadowed a later valid host." }
    if ($engineAgents.Contains("Engine: unknown")) { throw "Failed Test 40a (engine identity): the recovered identity degraded to unknown." }
    if (-not $engineClaude.Contains("Engine: v2.6.1 (unknown)")) { throw "Failed Test 40a (engine identity): the valid host stamp was lost." }
    $engineThirdRes = Invoke-InitInProcess -ScriptPath $engineKitInit -ArgTokens @('-ProjectRoot', $engineHost, '--lite', '--solo-fast', '--host=agents', '--engine-version=v2.6.2')
    $engineThird = $engineThirdRes.Output
    if ($engineThirdRes.ExitCode -ne 0) { throw "Failed Test 40a (engine identity): the override run exited $($engineThirdRes.ExitCode): $engineThird" }
    $engineState = [System.IO.File]::ReadAllText($engineStatePath)
    $engineAgents = [System.IO.File]::ReadAllText($engineAgentsPath)
    if (-not $engineState.Contains("- **Engine Version**: v2.6.2 @ unknown")) { throw "Failed Test 40a (engine identity): an explicit --engine-version= did not override docs/STATE.md: $engineState" }
    if (-not $engineAgents.Contains("Engine: v2.6.2 (unknown)")) { throw "Failed Test 40a (engine identity): an explicit --engine-version= did not override AGENTS.md." }
    $engineFresh = Join-Path $TestRoot "engine_gitless_fresh"
    New-Item -ItemType Directory -Path $engineFresh -Force | Out-Null
    $engineFreshRes = Invoke-InitInProcess -ScriptPath $engineKitInit -ArgTokens @('-ProjectRoot', $engineFresh, '--lite', '--solo-fast', '--host=agents')
    $engineFreshOut = $engineFreshRes.Output
    if ($engineFreshRes.ExitCode -ne 0) { throw "Failed Test 40a (engine identity): the fresh install exited $($engineFreshRes.ExitCode): $engineFreshOut" }
    $engineFreshAgents = [System.IO.File]::ReadAllText((Join-Path $engineFresh "AGENTS.md"))
    if (-not $engineFreshAgents.Contains("Engine: unknown")) { throw "Failed Test 40a (engine identity): a fresh git-less install should still report unknown." }

    # Test 41a-d: Issue #925 transaction handshake (PROMPTKIT_TX_STATUS_FILE) & verified rollback.
    $savedTxEnv = $env:PROMPTKIT_TX_STATUS_FILE
    try {
        $txOkHost = Join-Path $TestRoot "tx_ok_host"
        New-Item -ItemType Directory -Path $txOkHost -Force | Out-Null
        $txOkFile = Join-Path $TestRoot "tx_ok.log"
        [System.IO.File]::WriteAllText($txOkFile, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $txOkFile
        $txOkRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $txOkHost, '--lite', '--host=agents')
        if ($txOkRes.ExitCode -ne 0) { throw "Failed Test 41a (tx ok): exit $($txOkRes.ExitCode): $($txOkRes.Output)" }
        $txOkLines = (([System.IO.File]::ReadAllText($txOkFile) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($txOkLines -ne "ENTERED,COMMIT_STARTED,COMMITTED") { throw "Failed Test 41a (tx ok): unexpected tx log '$txOkLines'." }

        $txAbortHost = Join-Path $TestRoot "tx_abort_host"
        New-Item -ItemType Directory -Path $txAbortHost -Force | Out-Null
        $txAbortFile = Join-Path $TestRoot "tx_abort.log"
        [System.IO.File]::WriteAllText($txAbortFile, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $txAbortFile
        $txAbortRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $txAbortHost, '--lite', '--host=nonexistent_host')
        if ($txAbortRes.ExitCode -eq 0) { throw "Failed Test 41b (tx abort): invalid host unexpectedly succeeded." }
        $txAbortLines = (([System.IO.File]::ReadAllText($txAbortFile) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($txAbortLines -ne "ENTERED,PRE_MUTATION_ABORT") { throw "Failed Test 41b (tx abort): unexpected tx log '$txAbortLines'." }
        if ((Test-Path -LiteralPath (Join-Path $txAbortHost "PROMPTKIT.md")) -or (Test-Path -LiteralPath (Join-Path $txAbortHost "AGENTS.md"))) {
            throw "Failed Test 41b (tx abort): pre-mutation abort wrote project files."
        }

        $txBadHost = Join-Path $TestRoot "tx_bad_host"
        New-Item -ItemType Directory -Path $txBadHost -Force | Out-Null
        $env:PROMPTKIT_TX_STATUS_FILE = Join-Path (Join-Path $TestRoot "nonexistent_dir_925") "status.log"
        $txBadRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $txBadHost, '--lite', '--host=agents')
        if ($txBadRes.ExitCode -eq 0) { throw "Failed Test 41c (unwritable tx file): unexpectedly succeeded." }
        if ((Test-Path -LiteralPath (Join-Path $txBadHost "PROMPTKIT.md")) -or (Test-Path -LiteralPath (Join-Path $txBadHost "AGENTS.md"))) {
            throw "Failed Test 41c (unwritable tx file): mutated consumer files before commit start."
        }

        $txRbHost = Join-Path $TestRoot "tx_rb_host"
        New-Item -ItemType Directory -Path $txRbHost -Force | Out-Null
        Remove-Item Env:PROMPTKIT_TX_STATUS_FILE -ErrorAction SilentlyContinue
        $txRbSeed = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $txRbHost, '--lite', '--host=agents')
        if ($txRbSeed.ExitCode -ne 0) { throw "Failed Test 41d (seed): $($txRbSeed.Output)" }
        $txRbRo = Join-Path $txRbHost "ro_target.md"
        [System.IO.File]::WriteAllText($txRbRo, "# Readonly target`n", $utf8NoBom)
        (Get-Item -LiteralPath $txRbRo).IsReadOnly = $true
        $txRbProfBefore = (Get-FileHash -LiteralPath (Join-Path $txRbHost "PROMPTKIT.md") -Algorithm SHA256).Hash
        $txRbAgentsBefore = (Get-FileHash -LiteralPath (Join-Path $txRbHost "AGENTS.md") -Algorithm SHA256).Hash
        $txRbFile = Join-Path $TestRoot "tx_rb.log"
        [System.IO.File]::WriteAllText($txRbFile, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $txRbFile
        try {
            $txRbRes = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $txRbHost, '--balanced', '--host=agents', '--target=ro_target.md')
            if ($txRbRes.ExitCode -eq 0) { throw "Failed Test 41d (rollback): readonly target update unexpectedly succeeded." }
        } finally {
            if (Test-Path -LiteralPath $txRbRo) { (Get-Item -LiteralPath $txRbRo).IsReadOnly = $false }
        }
        $txRbLines = (([System.IO.File]::ReadAllText($txRbFile) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($txRbLines -ne "ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED") { throw "Failed Test 41d (rollback): unexpected tx log '$txRbLines'." }
        if ((Get-FileHash -LiteralPath (Join-Path $txRbHost "PROMPTKIT.md") -Algorithm SHA256).Hash -ne $txRbProfBefore) { throw "Failed Test 41d: PROMPTKIT.md not restored." }
        if ((Get-FileHash -LiteralPath (Join-Path $txRbHost "AGENTS.md") -Algorithm SHA256).Hash -ne $txRbAgentsBefore) { throw "Failed Test 41d: AGENTS.md not restored." }

        # Test 41e: ROLLBACK_FAILED preserves installer backup dir when restore itself fails (locked PROMPTKIT.md).
        $txRbfHost = Join-Path $TestRoot "tx_rbf_host"
        New-Item -ItemType Directory -Path $txRbfHost -Force | Out-Null
        Remove-Item Env:PROMPTKIT_TX_STATUS_FILE -ErrorAction SilentlyContinue
        $txRbfSeed = Invoke-InitInProcess -ScriptPath $initScriptPath -ArgTokens @('-ProjectRoot', $txRbfHost, '--lite', '--host=agents')
        if ($txRbfSeed.ExitCode -ne 0) { throw "Failed Test 41e (seed): $($txRbfSeed.Output)" }
        $txRbfProfile = Join-Path $txRbfHost "PROMPTKIT.md"
        $txRbfFile = Join-Path $TestRoot "tx_rbf.log"
        [System.IO.File]::WriteAllText($txRbfFile, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $txRbfFile
        $lockStream = [System.IO.File]::Open($txRbfProfile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        $txRbfOut = ""
        try {
            $txRbfRes = & pwsh -NoProfile -File $initScriptPath -ProjectRoot $txRbfHost --balanced --host=agents 2>&1
            $txRbfRc = $LASTEXITCODE
            $txRbfOut = ($txRbfRes | Out-String)
        } finally {
            $lockStream.Dispose()
        }
        if ($txRbfRc -eq 0) { throw "Failed Test 41e (rollback failed): locked PROMPTKIT.md update unexpectedly succeeded." }
        $txRbfLines = (([System.IO.File]::ReadAllText($txRbfFile) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($txRbfLines -ne "ENTERED,COMMIT_STARTED,ROLLBACK_FAILED") { throw "Failed Test 41e (rollback failed): expected ROLLBACK_FAILED, got '$txRbfLines' ($txRbfOut)." }
        $bkpMatch = [regex]::Match($txRbfOut, 'preserved installer backup at:\s*(\S+)')
        if (-not $bkpMatch.Success) { throw "Failed Test 41e (rollback failed): backup path not reported in stderr: $txRbfOut" }
        $preservedBkp = $bkpMatch.Groups[1].Value.Trim()
        if (-not (Test-Path -LiteralPath (Join-Path $preservedBkp "PROMPTKIT.md"))) { throw "Failed Test 41e (rollback failed): preserved backup missing PROMPTKIT.md at '$preservedBkp'." }
        Remove-Item -LiteralPath $preservedBkp -Recurse -Force -ErrorAction SilentlyContinue

        # Test 41f: Post-commit Step 8 assert failure still records COMMITTED before non-zero exit.
        $txPostKit = Join-Path $TestRoot "tx_post_kit"
        New-AssertKitCopy -Destination $txPostKit
        Remove-Item -LiteralPath (Join-Path $txPostKit "workflows/route.md") -Force
        $txPostHost = Join-Path $TestRoot "tx_post_host"
        New-Item -ItemType Directory -Path $txPostHost -Force | Out-Null
        $txPostFile = Join-Path $TestRoot "tx_post.log"
        [System.IO.File]::WriteAllText($txPostFile, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $txPostFile
        $txPostRes = Invoke-InitInProcess -ScriptPath (Join-Path $txPostKit "init.ps1") -ArgTokens @('-ProjectRoot', $txPostHost, '--lite', '--host=agents')
        if ($txPostRes.ExitCode -eq 0) { throw "Failed Test 41f (post-commit assert): partial kit unexpectedly exited 0." }
        $txPostLines = (([System.IO.File]::ReadAllText($txPostFile) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($txPostLines -ne "ENTERED,COMMIT_STARTED,COMMITTED") { throw "Failed Test 41f (post-commit assert): expected COMMITTED, got '$txPostLines'." }

        # Test 42a-m (19 shared cases): Issue #927 lossless byte-preserving STATE.md stamping, idempotent no-op,
        # encoding/duplicate guards, archive provenance wording, and post-commit/rollback accuracy.
        $s927Kit = Join-Path $TestRoot "s927_archive_kit"
        New-AssertKitCopy -Destination $s927Kit
        $s927Init = Join-Path $s927Kit "init.ps1"
        $utf8Bom = New-Object System.Text.UTF8Encoding($true)

        function Assert-ByteEqual([byte[]]$Actual, [byte[]]$Expected, [string]$Label) {
            if ($Actual.Length -ne $Expected.Length) {
                throw "Failed Test 42 ($Label): byte length mismatch actual=$($Actual.Length) expected=$($Expected.Length)."
            }
            for ($idx = 0; $idx -lt $Actual.Length; $idx++) {
                if ($Actual[$idx] -ne $Expected[$idx]) {
                    throw "Failed Test 42 ($Label): byte mismatch at offset $idx actual=$($Actual[$idx]) expected=$($Expected[$idx])."
                }
            }
        }

        function Invoke-S927Case {
            param(
                [string]$Name,
                [byte[]]$InitialBytes,
                [byte[]]$ExpectedBytes,
                [string]$EngineVer,
                [string]$KitPath = $s927Init,
                [bool]$ExpectChange = $true,
                [string]$ExpectedOutPattern = "",
                [bool]$CaptureSubprocess = $false
            )
            $proj = Join-Path $TestRoot ("s927_" + $Name)
            $docs = Join-Path $proj "docs"
            New-Item -ItemType Directory -Path $docs -Force | Out-Null
            $state = Join-Path $docs "STATE.md"
            [System.IO.File]::WriteAllBytes($state, $InitialBytes)
            $staleTime = [DateTime]::SpecifyKind([DateTime]::Parse("2020-01-02T03:04:05"), [DateTimeKind]::Utc)
            [System.IO.File]::SetLastWriteTimeUtc($state, $staleTime)
            $argTokens = @('-ProjectRoot', $proj, '--lite', '--host=agents')
            if (-not [string]::IsNullOrEmpty($EngineVer)) {
                $argTokens += "--engine-version=$EngineVer"
            }
            if ($CaptureSubprocess) {
                $subArgs = @('-NoProfile', '-File', $KitPath, '-ProjectRoot', $proj, '--lite', '--host=agents')
                if (-not [string]::IsNullOrEmpty($EngineVer)) { $subArgs += "--engine-version=$EngineVer" }
                $subOut = (& $pwshExe @subArgs 2>&1 | Out-String)
                if ($LASTEXITCODE -ne 0) { throw "Failed Test 42 ($Name): subprocess init.ps1 exited $LASTEXITCODE ($subOut)" }
                $outText = $subOut
            } else {
                $res = Invoke-InitInProcess -ScriptPath $KitPath -ArgTokens $argTokens
                if ($res.ExitCode -ne 0) { throw "Failed Test 42 ($Name): init.ps1 exited $($res.ExitCode) ($($res.Output))" }
                $outText = $res.Output
            }
            $actualBytes = [System.IO.File]::ReadAllBytes($state)
            Assert-ByteEqual $actualBytes $ExpectedBytes $Name
            if (-not $ExpectChange) {
                $afterTime = [System.IO.File]::GetLastWriteTimeUtc($state)
                if ($afterTime -ne $staleTime) {
                    throw "Failed Test 42 ($Name): mtime changed on no-op ($staleTime -> $afterTime)."
                }
                if ($outText -match 'Stamped docs/STATE\.md') {
                    throw "Failed Test 42 ($Name): unexpected Stamped line on no-op: $outText"
                }
            }
            if (-not [string]::IsNullOrEmpty($ExpectedOutPattern) -and $outText -notmatch $ExpectedOutPattern) {
                throw "Failed Test 42 ($Name): missing pattern '$ExpectedOutPattern' in output: $outText"
            }
        }

        # 42a: Fresh seed without STATE.md -> created, stamped, archive provenance note printed.
        $s927Fresh = Join-Path $TestRoot "s927_fresh"
        New-Item -ItemType Directory -Path $s927Fresh -Force | Out-Null
        $freshRes = Invoke-InitInProcess -ScriptPath $s927Init -ArgTokens @('-ProjectRoot', $s927Fresh, '--lite', '--host=agents', '--engine-version=v2.12.1')
        if ($freshRes.ExitCode -ne 0) { throw "Failed Test 42a: $($freshRes.Output)" }
        if ($freshRes.Output -notmatch [regex]::Escape('Created: docs/STATE.md')) { throw "Failed Test 42a: missing Created line" }
        if ($freshRes.Output -notmatch [regex]::Escape('Stamped docs/STATE.md Engine Version -> v2.12.1 @ unknown (Git metadata unavailable; unknown SHA is expected for archive installations)')) {
            throw "Failed Test 42a: missing archive provenance line: $($freshRes.Output)"
        }
        $freshStateLines = [System.IO.File]::ReadAllLines((Join-Path $s927Fresh "docs\STATE.md"))
        if ($freshStateLines -notcontains '- **Engine Version**: v2.12.1 @ unknown') { throw "Failed Test 42a: STATE.md missing expected row" }

        # 42b: Existing different stamp (LF no BOM, Unicode CJK/emoji + $1/\/&/| prose preserved byte-for-byte).
        $diffBefore = $utf8NoBom.GetBytes("# State café 中文 🚀`n- Keep: `$1 \1 & |`n- **Last Updated**: 2026-12-01`n- **Engine Version**: v2.12.0 @ deadbee`nTrailing   `n`nEnd`n")
        $diffAfter = $utf8NoBom.GetBytes("# State café 中文 🚀`n- Keep: `$1 \1 & |`n- **Last Updated**: 2026-12-01`n- **Engine Version**: v2.12.1 @ unknown`nTrailing   `n`nEnd`n")
        Invoke-S927Case -Name "diff" -InitialBytes $diffBefore -ExpectedBytes $diffAfter -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern ([regex]::Escape('[✓] Stamped docs/STATE.md Engine Version -> v2.12.1 @ unknown (Git metadata unavailable; unknown SHA is expected for archive installations)'))

        # 42c: Identical stamp no-op -> exact bytes & mtime unchanged, no Stamped stdout.
        Invoke-S927Case -Name "noop" -InitialBytes $diffAfter -ExpectedBytes $diffAfter -EngineVer "v2.12.1" -ExpectChange $false

        # 42d: UTF-8 BOM + pure CRLF (replace, insert after Last Updated, and identical CRLF no-op).
        $bomCrlfBefore = $utf8Bom.GetBytes("# State`r`n- **Last Updated**: 2026-12-01`r`n- **Engine Version**: v2.12.0 @ unknown`r`nTail`r`n")
        $bomCrlfAfter = $utf8Bom.GetBytes("# State`r`n- **Last Updated**: 2026-12-01`r`n- **Engine Version**: v2.12.1 @ unknown`r`nTail`r`n")
        $bomCrlfInsert = $utf8Bom.GetBytes("# State`r`n- **Last Updated**: 2026-12-01`r`nTail`r`n")
        Invoke-S927Case -Name "bom_crlf" -InitialBytes $bomCrlfBefore -ExpectedBytes $bomCrlfAfter -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern 'Stamped docs/STATE\.md Engine Version -> v2\.12\.1 @ unknown'
        Invoke-S927Case -Name "bom_crlf_ins" -InitialBytes $bomCrlfInsert -ExpectedBytes $bomCrlfAfter -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern ([regex]::Escape('[+] Stamped docs/STATE.md Engine Version -> v2.12.1 @ unknown'))
        Invoke-S927Case -Name "bom_crlf_noop" -InitialBytes $bomCrlfAfter -ExpectedBytes $bomCrlfAfter -EngineVer "v2.12.1" -ExpectChange $false

        # 42e: Mixed LF/CRLF preserved per line.
        $mixedBefore = $utf8NoBom.GetBytes("# Header`r`n- **Last Updated**: 2026-12-01`n- **Engine Version**: v2.12.0 @ unknown`r`nTail LF`nEnd CRLF`r`n")
        $mixedAfter = $utf8NoBom.GetBytes("# Header`r`n- **Last Updated**: 2026-12-01`n- **Engine Version**: v2.12.1 @ unknown`r`nTail LF`nEnd CRLF`r`n")
        Invoke-S927Case -Name "mixed" -InitialBytes $mixedBefore -ExpectedBytes $mixedAfter -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern 'Stamped docs/STATE\.md'

        # 42f: Stamp at EOF without trailing newline -> no unwanted trailing newline added.
        $eofStampBefore = $utf8NoBom.GetBytes("# State`r`n- **Last Updated**: 2026-12-01`r`n- **Engine Version**: v2.12.0 @ oldsha")
        $eofStampAfter = $utf8NoBom.GetBytes("# State`r`n- **Last Updated**: 2026-12-01`r`n- **Engine Version**: v2.12.1 @ unknown")
        Invoke-S927Case -Name "eof_stamp" -InitialBytes $eofStampBefore -ExpectedBytes $eofStampAfter -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern 'Stamped docs/STATE\.md'

        # 42g: Last Updated at EOF without trailing newline (single-line -> LF fallback; CRLF predecessor -> CRLF).
        $eofLu1Before = $utf8NoBom.GetBytes("- **Last Updated**: 2026-12-01")
        $eofLu1After = $utf8NoBom.GetBytes("- **Last Updated**: 2026-12-01`n- **Engine Version**: v2.12.1 @ unknown")
        Invoke-S927Case -Name "eof_lu1" -InitialBytes $eofLu1Before -ExpectedBytes $eofLu1After -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern 'Stamped docs/STATE\.md'
        $eofLu2Before = $utf8NoBom.GetBytes("# H`r`n- **Last Updated**: 2026-12-01")
        $eofLu2After = $utf8NoBom.GetBytes("# H`r`n- **Last Updated**: 2026-12-01`r`n- **Engine Version**: v2.12.1 @ unknown")
        Invoke-S927Case -Name "eof_lu2" -InitialBytes $eofLu2Before -ExpectedBytes $eofLu2After -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern 'Stamped docs/STATE\.md'

        # 42h: BOM-prefixed first-line anchor recognized and BOM preserved.
        $bomLine1Before = $utf8Bom.GetBytes("- **Engine Version**: v2.12.0 @ old`nBody`n")
        $bomLine1After = $utf8Bom.GetBytes("- **Engine Version**: v2.12.1 @ unknown`nBody`n")
        Invoke-S927Case -Name "bom_line1" -InitialBytes $bomLine1Before -ExpectedBytes $bomLine1After -EngineVer "v2.12.1" -ExpectChange $true -ExpectedOutPattern 'Stamped docs/STATE\.md'

        # 42i: Duplicate Engine Version rows -> untouched, unchanged mtime, ambiguity warning on stderr, no Stamped stdout.
        $dupBytes = $utf8NoBom.GetBytes("# State`n- **Engine Version**: v2.12.0 @ unknown`n## History`n- **Engine Version**: v2.10.0 @ abc1234`n")
        Invoke-S927Case -Name "dup" -InitialBytes $dupBytes -ExpectedBytes $dupBytes -EngineVer "v2.12.1" -ExpectChange $false -ExpectedOutPattern 'multiple Engine Version rows' -CaptureSubprocess $true

        # 42j: Missing anchors & empty existing file -> untouched, unchanged mtime, no Stamped stdout.
        $noAnchorBytes = $utf8NoBom.GetBytes("# Notes only`nNothing to stamp here.`n")
        Invoke-S927Case -Name "noanchor" -InitialBytes $noAnchorBytes -ExpectedBytes $noAnchorBytes -EngineVer "v2.12.1" -ExpectChange $false
        Invoke-S927Case -Name "empty" -InitialBytes ([byte[]]@()) -ExpectedBytes ([byte[]]@()) -EngineVer "v2.12.1" -ExpectChange $false

        # 42k: Unsupported encodings (malformed UTF-8 & UTF-16LE BOM + NUL bytes) -> untouched, encoding warning.
        $badUtf8Bytes = [byte[]](0x23, 0x20, 0xC0, 0xAF, 0x0A) + $utf8NoBom.GetBytes("- **Engine Version**: v2.12.0 @ unknown`n")
        Invoke-S927Case -Name "badutf8" -InitialBytes $badUtf8Bytes -ExpectedBytes $badUtf8Bytes -EngineVer "v2.12.1" -ExpectChange $false -ExpectedOutPattern 'unsupported or malformed UTF-8' -CaptureSubprocess $true
        $utf16Bytes = [byte[]](0xFF, 0xFE, 0x23, 0x00, 0x20, 0x00, 0x53, 0x00)
        Invoke-S927Case -Name "utf16" -InitialBytes $utf16Bytes -ExpectedBytes $utf16Bytes -EngineVer "v2.12.1" -ExpectChange $false -ExpectedOutPattern 'unsupported or malformed UTF-8' -CaptureSubprocess $true

        # 42l: Git repo provenance vs unresolved-.git SHA provenance (must NOT falsely blame archive install when .git exists).
        if (Get-Command git -ErrorAction SilentlyContinue) {
            $s927GitKit = Join-Path $TestRoot "s927_git_kit"
            New-AssertKitCopy -Destination $s927GitKit
            & git -C $s927GitKit init -q
            & git -C $s927GitKit config user.email "test@example.com"
            & git -C $s927GitKit config user.name "Test"
            & git -C $s927GitKit add -A
            & git -C $s927GitKit commit -q -m "seed"
            & git -C $s927GitKit tag v3.1.4
            $gitShortSha = (& git -C $s927GitKit rev-parse --short HEAD | Select-Object -First 1).Trim()
            Invoke-S927Case -Name "git_host" -InitialBytes ($utf8NoBom.GetBytes("# S`n- **Engine Version**: v1.0.0 @ 0000000`n")) -ExpectedBytes ($utf8NoBom.GetBytes("# S`n- **Engine Version**: v3.1.4 @ $gitShortSha`n")) -EngineVer "" -KitPath (Join-Path $s927GitKit "init.ps1") -ExpectChange $true -ExpectedOutPattern ([regex]::Escape("Stamped docs/STATE.md Engine Version -> v3.1.4 @ $gitShortSha") + "(\r?\n|$)")

            $s927EmptyGitKit = Join-Path $TestRoot "s927_emptygit_kit"
            New-AssertKitCopy -Destination $s927EmptyGitKit
            & git -C $s927EmptyGitKit init -q
            Invoke-S927Case -Name "emptygit_host" -InitialBytes ($utf8NoBom.GetBytes("# S`n- **Engine Version**: v1.0.0 @ 0000000`n")) -ExpectedBytes ($utf8NoBom.GetBytes("# S`n- **Engine Version**: unknown @ unknown`n")) -EngineVer "" -KitPath (Join-Path $s927EmptyGitKit "init.ps1") -ExpectChange $true -ExpectedOutPattern ([regex]::Escape('Stamped docs/STATE.md Engine Version -> unknown @ unknown (Git commit SHA unavailable)'))
        }

        # 42m: Post-stamp ROLLBACK_CONFIRMED (with BOM+CRLF STATE.md) restores exact bytes and emits ZERO Stamped line;
        # ROLLBACK_FAILED preserves backup and emits ZERO Stamped claim; Step 8 post-commit failure retains Stamped output.
        $s927RbHost = Join-Path $TestRoot "s927_rb_host"
        New-Item -ItemType Directory -Path (Join-Path $s927RbHost "docs") -Force | Out-Null
        $rbSeed = Invoke-InitInProcess -ScriptPath $s927Init -ArgTokens @('-ProjectRoot', $s927RbHost, '--lite', '--host=agents', '--engine-version=v2.12.0')
        if ($rbSeed.ExitCode -ne 0) { throw "Failed Test 42m (rb seed): $($rbSeed.Output)" }
        $rbOrigStateBytes = $utf8Bom.GetBytes("# State`r`n- **Engine Version**: v2.12.0 @ deadbee`r`n")
        [System.IO.File]::WriteAllBytes((Join-Path $s927RbHost "docs\STATE.md"), $rbOrigStateBytes)
        $rbRoTarget = Join-Path $s927RbHost "ro_fail.md"
        [System.IO.File]::WriteAllText($rbRoTarget, "# ReadOnly`n", $utf8NoBom)
        (Get-Item -LiteralPath $rbRoTarget).IsReadOnly = $true
        $rbTxLog = Join-Path $TestRoot "s927_rb.tx"
        [System.IO.File]::WriteAllText($rbTxLog, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $rbTxLog
        try {
            $rbRunRes = Invoke-InitInProcess -ScriptPath $s927Init -ArgTokens @('-ProjectRoot', $s927RbHost, '--lite', '--host=agents', '--target=ro_fail.md', '--engine-version=v2.12.1')
            if ($rbRunRes.ExitCode -eq 0) { throw "Failed Test 42m (ROLLBACK_CONFIRMED): unexpectedly succeeded" }
        } finally {
            if (Test-Path -LiteralPath $rbRoTarget) { (Get-Item -LiteralPath $rbRoTarget).IsReadOnly = $false }
        }
        $rbLines = (([System.IO.File]::ReadAllText($rbTxLog) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($rbLines -ne "ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED") { throw "Failed Test 42m: unexpected tx log '$rbLines'" }
        Assert-ByteEqual ([System.IO.File]::ReadAllBytes((Join-Path $s927RbHost "docs\STATE.md"))) $rbOrigStateBytes "42m_rollback_confirmed"
        if ($rbRunRes.Output -match 'Stamped docs/STATE\.md') { throw "Failed Test 42m: emitted Stamped line on ROLLBACK_CONFIRMED" }

        $s927RbfHost = Join-Path $TestRoot "s927_rbf_host"
        New-Item -ItemType Directory -Path (Join-Path $s927RbfHost "docs") -Force | Out-Null
        $rbfSeed = Invoke-InitInProcess -ScriptPath $s927Init -ArgTokens @('-ProjectRoot', $s927RbfHost, '--lite', '--host=agents', '--engine-version=v2.12.0')
        if ($rbfSeed.ExitCode -ne 0) { throw "Failed Test 42m (rbf seed): $($rbfSeed.Output)" }
        $rbfTxLog = Join-Path $TestRoot "s927_rbf.tx"
        [System.IO.File]::WriteAllText($rbfTxLog, "", $utf8NoBom)
        $env:PROMPTKIT_TX_STATUS_FILE = $rbfTxLog
        $rbfLock = [System.IO.File]::Open((Join-Path $s927RbfHost "PROMPTKIT.md"), [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        $rbfOut = ""
        try {
            $rbfRes = & $pwshExe -NoProfile -File $s927Init -ProjectRoot $s927RbfHost --balanced --host=agents --engine-version=v2.12.1 2>&1
            $rbfRc = $LASTEXITCODE
            $rbfOut = ($rbfRes | Out-String)
        } finally {
            $rbfLock.Dispose()
        }
        if ($rbfRc -eq 0) { throw "Failed Test 42m (ROLLBACK_FAILED): unexpectedly succeeded" }
        $rbfLines = (([System.IO.File]::ReadAllText($rbfTxLog) -split "`r?`n") | Where-Object { $_ -ne "" }) -join ","
        if ($rbfLines -ne "ENTERED,COMMIT_STARTED,ROLLBACK_FAILED") { throw "Failed Test 42m: expected ROLLBACK_FAILED, got '$rbfLines'" }
        if ($rbfOut -match 'Stamped docs/STATE\.md') { throw "Failed Test 42m: emitted Stamped line on ROLLBACK_FAILED" }
        $rbfBkpMatch = [regex]::Match($rbfOut, 'preserved installer backup at:\s*(\S+)')
        if (-not $rbfBkpMatch.Success) { throw "Failed Test 42m: missing backup dir diagnostic" }
        $rbfBkpDir = $rbfBkpMatch.Groups[1].Value.Trim()
        if (-not (Test-Path -LiteralPath (Join-Path $rbfBkpDir "STATE.md"))) { throw "Failed Test 42m: preserved backup missing STATE.md at '$rbfBkpDir'" }
        Remove-Item -LiteralPath $rbfBkpDir -Recurse -Force -ErrorAction SilentlyContinue

        $txPostOut = Invoke-InitInProcess -ScriptPath (Join-Path $txPostKit "init.ps1") -ArgTokens @('-ProjectRoot', $txPostHost, '--lite', '--host=agents', '--engine-version=v2.12.1')
        if ($txPostOut.ExitCode -eq 0) { throw "Failed Test 42m (Step 8): expected partial kit non-zero exit" }
        if ($txPostOut.Output -notmatch 'Stamped docs/STATE\.md Engine Version -> v2\.12\.1 @ unknown') {
            throw "Failed Test 42m (Step 8): missing committed Stamped output on post-commit Step 8 failure: $($txPostOut.Output)"
        }
        $step8StateLines = [System.IO.File]::ReadAllLines((Join-Path $txPostHost "docs\STATE.md"))
        if ($step8StateLines -notcontains '- **Engine Version**: v2.12.1 @ unknown') {
            throw "Failed Test 42m (Step 8): STATE.md missing v2.12.1 stamp"
        }
    } finally {
        if ($null -eq $savedTxEnv) {
            Remove-Item Env:PROMPTKIT_TX_STATUS_FILE -ErrorAction SilentlyContinue
        } else {
            $env:PROMPTKIT_TX_STATUS_FILE = $savedTxEnv
        }
    }

    # v2.14 Batch 2: section-aware Test 43 fixtures cover optional §8 and §9
    # independently. Section boundaries are always the earliest of the next
    # level-two heading, a machine-readable metadata footer, or EOF.
    $principleH8 = '## 8. Project Goals'
    $principleH9 = '## 9. Engineering Decision Principles'

    function Get-PrincipleSectionContent {
        param([string]$Content, [string]$HeadingPrefix)
        $lines = ($Content -replace "`r", '') -split "`n"
        $out = [System.Collections.Generic.List[string]]::new()
        $inSection = $false
        foreach ($line in $lines) {
            if (-not $inSection -and $line.StartsWith($HeadingPrefix)) { $inSection = $true; $out.Add($line); continue }
            if ($inSection) {
                if ($line -match '^## ' -or $line -match '^[a-z][a-z0-9_-]*:[ \t]') { break }
                $out.Add($line)
            }
        }
        return ($out -join "`n")
    }

    function Remove-PrincipleProfileSection {
        param([string[]]$Lines, [string]$HeadingPrefix)
        $out = [System.Collections.Generic.List[string]]::new()
        $skip = $false
        foreach ($line in $Lines) {
            $probe = $line -replace "`r", ''
            if (-not $skip -and $probe.StartsWith($HeadingPrefix)) { $skip = $true; continue }
            if ($skip) {
                if ($probe -match '^## ' -or $probe -match '^[a-z][a-z0-9_-]*:[ \t]') { $skip = $false } else { continue }
            }
            $out.Add($line)
        }
        return $out.ToArray()
    }

    function Add-PrincipleEntriesBeforeSectionEnd {
        param([string[]]$Lines, [string]$HeadingPrefix, [string[]]$Entries)
        $out = [System.Collections.Generic.List[string]]::new()
        $inSection = $false
        $inserted = $false
        foreach ($line in $Lines) {
            $probe = $line -replace "`r", ''
            if ($inSection -and ($probe -match '^## ' -or $probe -match '^[a-z][a-z0-9_-]*:[ \t]')) {
                if (-not $inserted) { foreach ($entry in $Entries) { $out.Add($entry) }; $inserted = $true }
                $inSection = $false
            }
            if (-not $inSection -and $probe.StartsWith($HeadingPrefix)) { $inSection = $true }
            $out.Add($line)
        }
        if ($inSection -and -not $inserted) { foreach ($entry in $Entries) { $out.Add($entry) } }
        return $out.ToArray()
    }

    function Add-PrincipleLinesBeforeFooter {
        param([string[]]$Lines, [string[]]$BlockLines)
        $out = [System.Collections.Generic.List[string]]::new()
        $inserted = $false
        foreach ($line in $Lines) {
            if (-not $inserted -and $line -match '^profile:') { foreach ($blockLine in $BlockLines) { $out.Add($blockLine) }; $inserted = $true }
            $out.Add($line)
        }
        if (-not $inserted) { throw "Failed Test 43: could not locate profile metadata footer for section 10 fixture" }
        return $out.ToArray()
    }

    function Write-PrincipleProfile {
        param([string]$Path, [string[]]$Lines)
        [System.IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"), $utf8NoBom)
    }

    function Test-FreshGoalSectionContent {
        param([string]$Section)
        if ([string]::IsNullOrWhiteSpace($Section)) { return $false }
        $needles = @(
            '## 8. Project Goals & Subsystem Objectives (Optional)',
            'Non-authoritative projection — compact empty placeholder.',
            'Leave this section empty unless a human-approved goal exists.',
            'Project only: Goal ID | Scope | Source | Observable Success Signal (optional).',
            'Never add an agent-proposed or unapproved candidate goal.'
        )
        foreach ($needle in $needles) {
            if (-not $Section.Contains($needle)) { return $false }
        }
        if ($Section -match '(?m)^- (\*\*)?Goal ID(\*\*)?:|GOAL-[a-z0-9]') { return $false }
        if ($Section -match '(?m)^(profile|tracking):') { return $false }
        return $true
    }

    function Test-FreshPrincipleSectionContent {
        param([string]$Section)
        if ([string]::IsNullOrWhiteSpace($Section)) { return $false }
        $needles = @(
            '## 9. Engineering Decision Principles (Optional)',
            'Non-authoritative compact placeholder',
            'keep empty unless a human-approved principle exists',
            'project only Principle ID | Scope | Source | optional concise Statement',
            'never seed unapproved candidates',
            'legacy profiles remain valid',
            'Never reconstruct approved content or edit silently',
            'reconcile only by authorized edit from verified source or explicit human correction',
            'Rules: protocols/discovery-intake.md §G'
        )
        foreach ($needle in $needles) {
            if (-not $Section.Contains($needle)) { return $false }
        }
        if ($Section -match '(?m)^- (\*\*)?(Principle ID|Statement|Scope|Rationale|Source / Provenance|Conflict Handling|Approval Evidence|Status / Supersession)(\*\*)?:|^- PRINCIPLE-[a-z0-9]') { return $false }
        if ($Section -match '(?m)^(profile|tracking):') { return $false }
        return $true
    }

    $principleFreshRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "principle-fresh") -Force).FullName
    $principleFreshOut = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleFreshRoot, "--balanced", "--host=agents")
    if ($principleFreshOut.ExitCode -ne 0) { throw "Failed Test 43: fresh init failed: $($principleFreshOut.Output)" }
    $principleFreshPath = Join-Path $principleFreshRoot "PROMPTKIT.md"
    $principleFresh = [System.IO.File]::ReadAllText($principleFreshPath, [System.Text.Encoding]::UTF8)
    if ($principleFresh -notmatch "(?m)^## 8\. Project Goals & Subsystem Objectives \(Optional\)\r?$") { throw "Failed Test 43: fresh profile missing optional goal section" }
    if ($principleFresh -notmatch "(?m)^## 9\. Engineering Decision Principles \(Optional\)\r?$") { throw "Failed Test 43: fresh profile missing optional principle section" }
    $principleFreshGoalSection = Get-PrincipleSectionContent -Content $principleFresh -HeadingPrefix $principleH8
    $principleFreshSection9 = Get-PrincipleSectionContent -Content $principleFresh -HeadingPrefix $principleH9
    if (-not (Test-FreshGoalSectionContent -Section $principleFreshGoalSection)) { throw "Failed Test 43: fresh profile section 8 failed Batch 1 placeholder/empty guard" }
    if (-not (Test-FreshPrincipleSectionContent -Section $principleFreshSection9)) { throw "Failed Test 43: fresh profile section 9 failed placeholder/empty guard" }
    # Negative controls: the fresh-section guards reject invalid section entries.
    if (Test-FreshGoalSectionContent -Section ($principleFreshGoalSection + "`n- GOAL-demo-001 | Scope: project | Source: DECISION-demo-001")) { throw "Failed Test 43: fresh section 8 guard accepted a populated GOAL-* entry" }
    if (Test-FreshGoalSectionContent -Section ($principleFreshGoalSection + "`n- **Goal ID**: GOAL-demo-001")) { throw "Failed Test 43: fresh section 8 guard accepted a populated Goal ID field" }
    if (Test-FreshGoalSectionContent -Section ($principleFreshGoalSection -replace [regex]::Escape('Leave this section empty unless a human-approved goal exists.'), '')) { throw "Failed Test 43: fresh section 8 guard accepted missing empty-by-default guidance" }
    if (Test-FreshPrincipleSectionContent -Section ($principleFreshSection9 + "`n- PRINCIPLE-demo-001 | Scope: project | Source: DECISION-demo-001")) { throw "Failed Test 43: fresh section 9 guard accepted a populated PRINCIPLE-* entry" }
    if (Test-FreshPrincipleSectionContent -Section ($principleFreshSection9 + "`n- **Principle ID**: PRINCIPLE-demo-001")) { throw "Failed Test 43: fresh section 9 guard accepted a populated Principle ID field" }
    if (Test-FreshPrincipleSectionContent -Section ($principleFreshSection9 -replace [regex]::Escape('Non-authoritative compact placeholder'), '')) { throw "Failed Test 43: fresh section 9 guard accepted missing non-authoritative placeholder text" }
    $principleFreshBeforeBytes = [System.IO.File]::ReadAllBytes($principleFreshPath)
    $principleFreshRerun = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleFreshRoot, "--balanced", "--host=agents")
    if ($principleFreshRerun.ExitCode -ne 0) { throw "Failed Test 43: fresh rerun failed: $($principleFreshRerun.Output)" }
    $principleFreshAfterBytes = [System.IO.File]::ReadAllBytes($principleFreshPath)
    if ([Convert]::ToBase64String($principleFreshBeforeBytes) -cne [Convert]::ToBase64String($principleFreshAfterBytes)) { throw "Failed Test 43: fresh canonical LF profile not byte-identical on no-op rerun" }

    $principleFreshLines = [System.IO.File]::ReadAllLines($principleFreshPath)
    $principleLegacyLines = @(Remove-PrincipleProfileSection -Lines $principleFreshLines -HeadingPrefix $principleH8)
    $principleLegacyLines = @(Remove-PrincipleProfileSection -Lines $principleLegacyLines -HeadingPrefix $principleH9)
    $principleLegacyWithMarker = [System.Collections.Generic.List[string]]::new()
    $principleMarkerInserted = $false
    foreach ($line in $principleLegacyLines) {
        if (-not $principleMarkerInserted -and $line -match '^profile:') { $principleLegacyWithMarker.Add('<!-- B2_LEGACY_MARKER -->'); $principleLegacyWithMarker.Add(''); $principleMarkerInserted = $true }
        $principleLegacyWithMarker.Add($line)
    }
    if (-not $principleMarkerInserted) { throw "Failed Test 43: legacy fixture could not locate profile footer" }
    $principleLegacyRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "principle-legacy") -Force).FullName
    $principleLegacyPath = Join-Path $principleLegacyRoot "PROMPTKIT.md"
    Write-PrincipleProfile -Path $principleLegacyPath -Lines $principleLegacyWithMarker.ToArray()
    $principleLegacyBeforeBytes = [System.IO.File]::ReadAllBytes($principleLegacyPath)
    $principleLegacyOut = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleLegacyRoot, "--balanced", "--host=agents")
    if ($principleLegacyOut.ExitCode -ne 0) { throw "Failed Test 43: legacy init failed: $($principleLegacyOut.Output)" }
    $principleLegacyAfterBytes = [System.IO.File]::ReadAllBytes($principleLegacyPath)
    $principleLegacyAfter = [System.IO.File]::ReadAllText($principleLegacyPath, [System.Text.Encoding]::UTF8)
    if ([Convert]::ToBase64String($principleLegacyBeforeBytes) -cne [Convert]::ToBase64String($principleLegacyAfterBytes)) { throw "Failed Test 43: legacy profile bytes changed during installer update" }
    if ($principleLegacyAfter -match "(?m)^## 8\. Project Goals" -or $principleLegacyAfter -match "(?m)^## 9\. Engineering Decision Principles") { throw "Failed Test 43: installer added an optional section to legacy profile" }
    if (-not $principleLegacyAfter.Contains("<!-- B2_LEGACY_MARKER -->") -or -not $principleLegacyAfter.Contains("## 7. Non-Negotiable Architecture Rules & Guardrails")) { throw "Failed Test 43: legacy profile marker or section 7 lost" }

    # Section 8 only: approved DECISION and external policy entries stay intact.
    $principleH8Root = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "principle-h8") -Force).FullName
    $principleH8Path = Join-Path $principleH8Root "PROMPTKIT.md"
    $principleH8Lines = @(Remove-PrincipleProfileSection -Lines $principleFreshLines -HeadingPrefix $principleH9)
    $principleH8Lines = @(Add-PrincipleEntriesBeforeSectionEnd -Lines $principleH8Lines -HeadingPrefix $principleH8 -Entries @(
        '- GOAL-demo-001 | Scope: project | Source: DECISION-demo-001 | Observable Success Signal (optional): reduced manual reports',
        '- GOAL-demo-002 | Scope: docs | Source: policy: docs/ROADMAP.md#goals | Observable Success Signal (optional): roadmap milestone observed',
        'User-maintained goal notes stay untouched.'
    ))
    Write-PrincipleProfile -Path $principleH8Path -Lines $principleH8Lines
    $principleH8BeforeBytes = [System.IO.File]::ReadAllBytes($principleH8Path)
    $principleH8Out = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleH8Root, "--balanced", "--host=agents")
    if ($principleH8Out.ExitCode -ne 0) { throw "Failed Test 43: section 8-only init failed: $($principleH8Out.Output)" }
    $principleH8AfterBytes = [System.IO.File]::ReadAllBytes($principleH8Path)
    $principleH8After = [System.IO.File]::ReadAllText($principleH8Path, [System.Text.Encoding]::UTF8)
    if ([Convert]::ToBase64String($principleH8BeforeBytes) -cne [Convert]::ToBase64String($principleH8AfterBytes)) { throw "Failed Test 43: section 8-only profile bytes changed during installer update" }
    $principleH8Slice = Get-PrincipleSectionContent -Content $principleH8After -HeadingPrefix $principleH8
    if (-not $principleH8Slice.Contains('User-maintained goal notes stay untouched.')) { throw "Failed Test 43: user-written section 8 content lost" }
    if (([regex]::Matches($principleH8Slice, [regex]::Escape('- GOAL-demo-001 |'))).Count -ne 1 -or ([regex]::Matches($principleH8Slice, [regex]::Escape('- GOAL-demo-002 |'))).Count -ne 1) { throw "Failed Test 43: approved/external goal entry lost or duplicated" }
    if ($principleH8After -match "(?m)^## 9\. Engineering Decision Principles") { throw "Failed Test 43: installer added section 9 to section 8-only profile" }

    # Section 9 only: approved DECISION and external policy entries stay intact.
    $principleH9Root = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "principle-h9") -Force).FullName
    $principleH9Path = Join-Path $principleH9Root "PROMPTKIT.md"
    $principleH9Lines = @(Remove-PrincipleProfileSection -Lines $principleFreshLines -HeadingPrefix $principleH8)
    $principleH9Lines = @(Add-PrincipleEntriesBeforeSectionEnd -Lines $principleH9Lines -HeadingPrefix $principleH9 -Entries @(
        '- PRINCIPLE-demo-001 | Scope: project | Source: DECISION-demo-001 | Statement (optional): extend existing features before automation',
        '- PRINCIPLE-demo-002 | Scope: auth | Source: policy: docs/ENGINEERING-PRINCIPLES.md#auth | Statement (optional): deny by default',
        'User-maintained principle notes stay untouched.'
    ))
    Write-PrincipleProfile -Path $principleH9Path -Lines $principleH9Lines
    $principleH9BeforeBytes = [System.IO.File]::ReadAllBytes($principleH9Path)
    $principleH9Out = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleH9Root, "--balanced", "--host=agents")
    if ($principleH9Out.ExitCode -ne 0) { throw "Failed Test 43: section 9-only init failed: $($principleH9Out.Output)" }
    $principleH9AfterBytes = [System.IO.File]::ReadAllBytes($principleH9Path)
    $principleH9After = [System.IO.File]::ReadAllText($principleH9Path, [System.Text.Encoding]::UTF8)
    if ([Convert]::ToBase64String($principleH9BeforeBytes) -cne [Convert]::ToBase64String($principleH9AfterBytes)) { throw "Failed Test 43: section 9-only profile bytes changed during installer update" }
    $principleH9Slice = Get-PrincipleSectionContent -Content $principleH9After -HeadingPrefix $principleH9
    if (-not $principleH9Slice.Contains('User-maintained principle notes stay untouched.')) { throw "Failed Test 43: user-written section 9 content lost" }
    if (([regex]::Matches($principleH9Slice, [regex]::Escape('- PRINCIPLE-demo-001 |'))).Count -ne 1 -or ([regex]::Matches($principleH9Slice, [regex]::Escape('- PRINCIPLE-demo-002 |'))).Count -ne 1) { throw "Failed Test 43: approved/external principle entry lost or duplicated" }
    if ($principleH9After -match "(?m)^## 8\. Project Goals") { throw "Failed Test 43: installer added section 8 to section 9-only profile" }

    # Both sections populated independently, user-written content, footer, and §10.
    $principleBothRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "principle-both") -Force).FullName
    $principleBothPath = Join-Path $principleBothRoot "PROMPTKIT.md"
    $principleBothLines = @(Add-PrincipleEntriesBeforeSectionEnd -Lines $principleFreshLines -HeadingPrefix $principleH8 -Entries @(
        '- GOAL-demo-001 | Scope: project | Source: DECISION-demo-001 | Observable Success Signal (optional): reduced manual reports',
        '- GOAL-demo-002 | Scope: docs | Source: policy: docs/ROADMAP.md#goals | Observable Success Signal (optional): roadmap milestone observed',
        'User-maintained goal notes stay untouched.'
    ))
    $principleBothLines = @(Add-PrincipleEntriesBeforeSectionEnd -Lines $principleBothLines -HeadingPrefix $principleH9 -Entries @(
        '- PRINCIPLE-demo-001 | Scope: project | Source: DECISION-demo-001 | Statement (optional): extend existing features before automation',
        '- PRINCIPLE-demo-002 | Scope: auth | Source: policy: docs/ENGINEERING-PRINCIPLES.md#auth | Statement (optional): deny by default',
        'User-maintained principle notes stay untouched.'
    ))
    $principleBothLines = @(Add-PrincipleLinesBeforeFooter -Lines $principleBothLines -BlockLines @(
        '---',
        '',
        '## 10. Project Notes',
        '',
        'User-authored note with words GOAL-extra-999 and PRINCIPLE-extra-999 that must stay outside sections 8 and 9.'
    ))
    Write-PrincipleProfile -Path $principleBothPath -Lines $principleBothLines
    $principleBothContent = [System.IO.File]::ReadAllText($principleBothPath, [System.Text.Encoding]::UTF8)
    $principleBothH9Index = $principleBothContent.IndexOf('## 9. Engineering Decision Principles')
    $principleBothH10Index = $principleBothContent.IndexOf('## 10. Project Notes')
    $principleBothProfileIndex = $principleBothContent.IndexOf("`nprofile: balanced")
    $principleBothFooterIndex = $principleBothContent.IndexOf("`ntracking: local")
    if ($principleBothH9Index -lt 0 -or $principleBothH10Index -le $principleBothH9Index -or $principleBothProfileIndex -le $principleBothH10Index -or $principleBothFooterIndex -le $principleBothProfileIndex) {
        throw "Failed Test 43: section 10 fixture must follow section 9 and precede profile/tracking metadata footer"
    }
    $principleBothBeforeBytes = [System.IO.File]::ReadAllBytes($principleBothPath)
    $principleBothOut = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleBothRoot, "--balanced", "--host=agents")
    if ($principleBothOut.ExitCode -ne 0) { throw "Failed Test 43: both-sections init failed: $($principleBothOut.Output)" }
    $principleBothAfterBytes = [System.IO.File]::ReadAllBytes($principleBothPath)
    $principleBothAfter = [System.IO.File]::ReadAllText($principleBothPath, [System.Text.Encoding]::UTF8)
    if ([Convert]::ToBase64String($principleBothBeforeBytes) -cne [Convert]::ToBase64String($principleBothAfterBytes)) { throw "Failed Test 43: both-sections profile bytes changed during installer update" }
    $principleBoth8 = Get-PrincipleSectionContent -Content $principleBothAfter -HeadingPrefix $principleH8
    $principleBoth9 = Get-PrincipleSectionContent -Content $principleBothAfter -HeadingPrefix $principleH9
    foreach ($needle in @('- GOAL-demo-001 |','- GOAL-demo-002 |','User-maintained goal notes stay untouched.')) {
        if (([regex]::Matches($principleBoth8, [regex]::Escape($needle))).Count -ne 1) { throw "Failed Test 43: section 8 entry lost or duplicated" }
    }
    foreach ($needle in @('- PRINCIPLE-demo-001 |','- PRINCIPLE-demo-002 |','User-maintained principle notes stay untouched.')) {
        if (([regex]::Matches($principleBoth9, [regex]::Escape($needle))).Count -ne 1) { throw "Failed Test 43: section 9 entry lost or duplicated" }
    }
    if ($principleBoth8.Contains('- PRINCIPLE-demo-001 |')) { throw "Failed Test 43: section 8 boundary leaked into section 9" }
    if ($principleBoth9.Contains('- GOAL-demo-001 |')) { throw "Failed Test 43: section 9 boundary leaked into section 8" }
    if ($principleBoth9.Contains('PRINCIPLE-extra-999')) { throw "Failed Test 43: section 9 did not stop at the next level-two heading" }
    if ($principleBoth9.Contains('## 10. Project Notes')) { throw "Failed Test 43: section 9 slice includes the next heading" }
    if ($principleBoth9 -match '(?m)^profile: balanced') { throw "Failed Test 43: section 9 did not stop at the machine footer" }
    if ($principleBoth9 -match '(?m)^tracking: local') { throw "Failed Test 43: section 9 did not stop at the machine footer" }
    if ($principleBoth8 -match '(?m)^profile: balanced') { throw "Failed Test 43: section 8 did not stop at the machine footer" }
    if (-not $principleBothAfter.Contains("## 10. Project Notes") -or -not $principleBothAfter.Contains('User-authored note with words GOAL-extra-999 and PRINCIPLE-extra-999')) { throw "Failed Test 43: subsequent section 10 or user-written content lost" }

    # EOF delimiter probe (helper-only fixture; canonical profile footer is absent).
    $principleEofContent = "## 9. Engineering Decision Principles (Optional)`n- PRINCIPLE-eof-001 | Scope: project | Source: DECISION-eof-001`n"
    $principleEofSlice = Get-PrincipleSectionContent -Content $principleEofContent -HeadingPrefix $principleH9
    if (-not $principleEofSlice.Contains('- PRINCIPLE-eof-001 |')) { throw "Failed Test 43: section helper failed at EOF boundary" }

    # CRLF case is exercised separately: existing init.ps1 normalizes CRLF to LF
    # while preserving section content. Byte identity is not claimed for CRLF.
    $principleCrlfRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "principle-crlf") -Force).FullName
    $principleCrlfPath = Join-Path $principleCrlfRoot "PROMPTKIT.md"
    $principleCrlfContent = $principleBothContent.Replace("`r`n", "`n").Replace("`n", "`r`n")
    [System.IO.File]::WriteAllText($principleCrlfPath, $principleCrlfContent, $utf8NoBom)
    if (-not $principleCrlfContent.Contains("`r")) { throw "Failed Test 43: CRLF fixture was not CRLF" }
    $principleCrlfBeforeBytes = [System.IO.File]::ReadAllBytes($principleCrlfPath)
    $principleCrlfOut = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleCrlfRoot, "--balanced", "--host=agents")
    if ($principleCrlfOut.ExitCode -ne 0) { throw "Failed Test 43: CRLF init failed: $($principleCrlfOut.Output)" }
    $principleCrlfAfterBytes = [System.IO.File]::ReadAllBytes($principleCrlfPath)
    $principleCrlfAfter = [System.IO.File]::ReadAllText($principleCrlfPath, [System.Text.Encoding]::UTF8)
    if ([Convert]::ToBase64String($principleCrlfBeforeBytes) -ceq [Convert]::ToBase64String($principleCrlfAfterBytes)) { throw "Failed Test 43: CRLF fixture unexpectedly byte-identical; existing init.ps1 normalizes line endings" }
    if ($principleCrlfAfter.Contains("`r")) { throw "Failed Test 43: existing init.ps1 CRLF normalization did not produce LF" }
    if (-not $principleCrlfAfter.Contains('- PRINCIPLE-demo-001 |') -or -not $principleCrlfAfter.Contains('User-authored note with words GOAL-extra-999 and PRINCIPLE-extra-999')) { throw "Failed Test 43: CRLF normalization lost section content" }
    if (-not ($principleCrlfAfter -ceq $principleBothContent)) { throw "Failed Test 43: normalized CRLF content differs from canonical LF content" }
    $principleCrlfBeforeRerunBytes = [System.IO.File]::ReadAllBytes($principleCrlfPath)
    $principleCrlfRerun = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $principleCrlfRoot, "--balanced", "--host=agents")
    if ($principleCrlfRerun.ExitCode -ne 0) { throw "Failed Test 43: normalized CRLF rerun failed: $($principleCrlfRerun.Output)" }
    $principleCrlfAfterRerunBytes = [System.IO.File]::ReadAllBytes($principleCrlfPath)
    if ([Convert]::ToBase64String($principleCrlfBeforeRerunBytes) -cne [Convert]::ToBase64String($principleCrlfAfterRerunBytes)) { throw "Failed Test 43: normalized CRLF profile is not stable on second rerun" }
    # v2.14 Batch 4: synthetic existing-project adoption fixture. An existing project
    # keeps a legacy profile without §8/§9 and user-owned content; authorized profile
    # edits add only the compact projections, and installer updates neither reinstall,
    # auto-migrate, nor rewrite project files or user-owned sections.
    function Add-AdoptionSectionBeforeProjectNotes {
        param([string[]]$Lines, [string[]]$BlockLines)
        $out = [System.Collections.Generic.List[string]]::new()
        $inserted = $false
        foreach ($line in $Lines) {
            if (-not $inserted -and $line -match '^## 10\. Project Notes$') {
                foreach ($blockLine in $BlockLines) { $out.Add($blockLine) }
                $out.Add('')
                $inserted = $true
            }
            $out.Add($line)
        }
        if (-not $inserted) { throw "Failed Test 43 adoption: could not locate section 10 fixture heading" }
        return $out.ToArray()
    }

    function Get-PrincipleSectionOccurrences {
        param([string]$Content, [string]$HeadingPrefix, [string]$Needle)
        $section = Get-PrincipleSectionContent -Content $Content -HeadingPrefix $HeadingPrefix
        if ([string]::IsNullOrEmpty($section)) { return 0 }
        return ([regex]::Matches($section, [regex]::Escape($Needle))).Count
    }

    function Get-AdoptionFooterText {
        param([string]$Content)
        $lines = ($Content -replace "`r", '') -split "`n"
        return (($lines | Where-Object { $_ -match '^(profile|tracking):[ \t]' }) -join "`n")
    }

    function Get-AdoptionLineNumber {
        param([string[]]$Lines, [string]$Pattern)
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            if ($Lines[$i] -match $Pattern) { return ($i + 1) }
        }
        return 0
    }

    function Assert-AdoptionProjectFilesUnchanged {
        param([string]$ReadmePath, [string]$ReadmeBefore, [string]$NotesPath, [string]$NotesBefore)
        if ($ReadmeBefore -cne [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($ReadmePath))) { throw "Failed Test 43 adoption: existing project README changed" }
        if ($NotesBefore -cne [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($NotesPath))) { throw "Failed Test 43 adoption: existing project notes changed" }
    }

    function Assert-AdoptionFooterPreserved {
        param([string]$Content, [string]$FooterBefore)
        if ((Get-AdoptionFooterText -Content $Content) -cne $FooterBefore) { throw "Failed Test 43 adoption: profile/tracking footer changed" }
    }

    $adoptionRoot = (New-Item -ItemType Directory -Path (Join-Path $TestRoot "adoption-existing") -Force).FullName
    New-Item -ItemType Directory -Path (Join-Path $adoptionRoot "docs") -Force | Out-Null
    $adoptionReadmePath = Join-Path $adoptionRoot "README.md"
    $adoptionNotesPath = Join-Path $adoptionRoot "docs/NOTES.md"
    [System.IO.File]::WriteAllText($adoptionReadmePath, "# Synthetic Existing Project`nExisting user-owned README content.`n", $utf8NoBom)
    [System.IO.File]::WriteAllText($adoptionNotesPath, "# Existing notes`nUser-owned project note.`n", $utf8NoBom)
    $adoptionReadmeBefore = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionReadmePath))
    $adoptionNotesBefore = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionNotesPath))
    $adoptionUserText = 'User-authored existing-project note with words GOAL-user-999 and PRINCIPLE-user-999'
    $adoptionLegacyLines = [System.IO.File]::ReadAllLines((Join-Path $principleLegacyRoot "PROMPTKIT.md"))
    $adoptionSeedLines = @(Add-PrincipleLinesBeforeFooter -Lines $adoptionLegacyLines -BlockLines @(
        '---',
        '',
        '## 10. Project Notes',
        '',
        "$adoptionUserText that must stay outside sections 8 and 9."
    ))
    $adoptionProfilePath = Join-Path $adoptionRoot "PROMPTKIT.md"
    Write-PrincipleProfile -Path $adoptionProfilePath -Lines $adoptionSeedLines
    $adoptionLegacyBefore = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionProfilePath))
    $adoptionLegacyContent = [System.IO.File]::ReadAllText($adoptionProfilePath, [System.Text.Encoding]::UTF8)
    $adoptionFooterBefore = Get-AdoptionFooterText -Content $adoptionLegacyContent
    if ([string]::IsNullOrWhiteSpace($adoptionFooterBefore)) { throw "Failed Test 43 adoption: legacy fixture missing profile/tracking footer" }
    if (-not [string]::IsNullOrEmpty((Get-PrincipleSectionContent -Content $adoptionLegacyContent -HeadingPrefix $principleH8))) { throw "Failed Test 43 adoption: legacy fixture unexpectedly has section 8" }
    if (-not [string]::IsNullOrEmpty((Get-PrincipleSectionContent -Content $adoptionLegacyContent -HeadingPrefix $principleH9))) { throw "Failed Test 43 adoption: legacy fixture unexpectedly has section 9" }
    if (-not (Get-PrincipleSectionContent -Content $adoptionLegacyContent -HeadingPrefix '## 10. Project Notes').Contains($adoptionUserText)) { throw "Failed Test 43 adoption: legacy user-owned note missing from section 10" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionLegacyContent -HeadingPrefix $principleH8 -Needle 'GOAL-user-999') -ne 0) { throw "Failed Test 43 adoption: misplaced/unrelated GOAL text counted in section 8" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionLegacyContent -HeadingPrefix $principleH9 -Needle 'PRINCIPLE-user-999') -ne 0) { throw "Failed Test 43 adoption: misplaced/unrelated PRINCIPLE text counted in section 9" }
    $adoptionLegacyOut = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $adoptionRoot, "--balanced", "--host=agents")
    if ($adoptionLegacyOut.ExitCode -ne 0) { throw "Failed Test 43 adoption: legacy init failed: $($adoptionLegacyOut.Output)" }
    if ($adoptionLegacyBefore -cne [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionProfilePath))) { throw "Failed Test 43 adoption: legacy profile changed during installer update" }
    $adoptionLegacyContent = [System.IO.File]::ReadAllText($adoptionProfilePath, [System.Text.Encoding]::UTF8)
    Assert-AdoptionFooterPreserved -Content $adoptionLegacyContent -FooterBefore $adoptionFooterBefore
    Assert-AdoptionProjectFilesUnchanged -ReadmePath $adoptionReadmePath -ReadmeBefore $adoptionReadmeBefore -NotesPath $adoptionNotesPath -NotesBefore $adoptionNotesBefore
    if (-not [string]::IsNullOrEmpty((Get-PrincipleSectionContent -Content $adoptionLegacyContent -HeadingPrefix $principleH8))) { throw "Failed Test 43 adoption: installer auto-added section 8 to legacy profile" }
    if (-not [string]::IsNullOrEmpty((Get-PrincipleSectionContent -Content $adoptionLegacyContent -HeadingPrefix $principleH9))) { throw "Failed Test 43 adoption: installer auto-added section 9 to legacy profile" }
    if (-not (Get-PrincipleSectionContent -Content $adoptionLegacyContent -HeadingPrefix '## 10. Project Notes').Contains($adoptionUserText)) { throw "Failed Test 43 adoption: user-owned legacy note lost" }

    # Authorized partial edit 1: add only the compact §8 projection before §10.
    $adoptionH8Lines = @(Add-AdoptionSectionBeforeProjectNotes -Lines $adoptionSeedLines -BlockLines @(
        '## 8. Project Goals & Subsystem Objectives (Optional)',
        '',
        '- GOAL-adopt-001 | Scope: project | Source: policy: docs/ROADMAP.md#goals | Observable Success Signal (optional): recurring reports reduced'
    ))
    Write-PrincipleProfile -Path $adoptionProfilePath -Lines $adoptionH8Lines
    $adoptionH8Before = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionProfilePath))
    $adoptionH8Content = [System.IO.File]::ReadAllText($adoptionProfilePath, [System.Text.Encoding]::UTF8)
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH8Content -HeadingPrefix $principleH8 -Needle '- GOAL-adopt-001 |') -ne 1) { throw "Failed Test 43 adoption: approved section 8 entry missing or misplaced" }
    if (-not [string]::IsNullOrEmpty((Get-PrincipleSectionContent -Content $adoptionH8Content -HeadingPrefix $principleH9))) { throw "Failed Test 43 adoption: unauthorized section 9 appeared after partial edit" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH8Content -HeadingPrefix $principleH8 -Needle 'PRINCIPLE-adopt-001') -ne 0) { throw "Failed Test 43 adoption: principle entry misplaced into section 8" }
    if (-not (Get-PrincipleSectionContent -Content $adoptionH8Content -HeadingPrefix '## 10. Project Notes').Contains($adoptionUserText)) { throw "Failed Test 43 adoption: user-owned note missing from section 10 after partial edit" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH8Content -HeadingPrefix $principleH8 -Needle 'GOAL-user-999') -ne 0) { throw "Failed Test 43 adoption: unrelated GOAL text counted in section 8 after partial edit" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH8Content -HeadingPrefix $principleH9 -Needle 'GOAL-user-999') -ne 0) { throw "Failed Test 43 adoption: unrelated GOAL text counted in section 9 after partial edit" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH8Content -HeadingPrefix $principleH8 -Needle '## 9. Engineering Decision Principles') -ne 0) { throw "Failed Test 43 adoption: section 9 heading leaked into section 8" }
    $adoptionH8Out = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $adoptionRoot, "--balanced", "--host=agents")
    if ($adoptionH8Out.ExitCode -ne 0) { throw "Failed Test 43 adoption: partial section 8 init failed: $($adoptionH8Out.Output)" }
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionProfilePath)) -cne $adoptionH8Before) { throw "Failed Test 43 adoption: authorized section 8 profile changed during installer update" }
    Assert-AdoptionFooterPreserved -Content ([System.IO.File]::ReadAllText($adoptionProfilePath, [System.Text.Encoding]::UTF8)) -FooterBefore $adoptionFooterBefore
    Assert-AdoptionProjectFilesUnchanged -ReadmePath $adoptionReadmePath -ReadmeBefore $adoptionReadmeBefore -NotesPath $adoptionNotesPath -NotesBefore $adoptionNotesBefore

    # Authorized partial edit 2: add only the compact §9 projection before §10.
    $adoptionH8OnlyLines = [System.IO.File]::ReadAllLines($adoptionProfilePath)
    $adoptionH9Lines = @(Add-AdoptionSectionBeforeProjectNotes -Lines $adoptionH8OnlyLines -BlockLines @(
        '## 9. Engineering Decision Principles (Optional)',
        '',
        '- PRINCIPLE-adopt-001 | Scope: project | Source: DECISION-adopt-001 | Statement (optional): extend existing features before automation'
    ))
    Write-PrincipleProfile -Path $adoptionProfilePath -Lines $adoptionH9Lines
    $adoptionH9Content = [System.IO.File]::ReadAllText($adoptionProfilePath, [System.Text.Encoding]::UTF8)
    $adoptionH8SliceBefore = Get-PrincipleSectionContent -Content $adoptionH9Content -HeadingPrefix $principleH8
    $adoptionH9SliceBefore = Get-PrincipleSectionContent -Content $adoptionH9Content -HeadingPrefix $principleH9
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH8 -Needle '- GOAL-adopt-001 |') -ne 1) { throw "Failed Test 43 adoption: section 8 entry lost or duplicated after authorized section 9 edit" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH9 -Needle '- PRINCIPLE-adopt-001 |') -ne 1) { throw "Failed Test 43 adoption: authorized section 9 entry missing or duplicated" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH8 -Needle 'PRINCIPLE-adopt-001') -ne 0) { throw "Failed Test 43 adoption: principle entry leaked into section 8" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH9 -Needle 'GOAL-adopt-001') -ne 0) { throw "Failed Test 43 adoption: goal entry leaked into section 9" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH8 -Needle 'GOAL-user-999') -ne 0) { throw "Failed Test 43 adoption: unrelated GOAL text counted in section 8 after adoption" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH9 -Needle 'PRINCIPLE-user-999') -ne 0) { throw "Failed Test 43 adoption: unrelated PRINCIPLE text counted in section 9 after adoption" }
    if (-not (Get-PrincipleSectionContent -Content $adoptionH9Content -HeadingPrefix '## 10. Project Notes').Contains($adoptionUserText)) { throw "Failed Test 43 adoption: user-owned note missing from subsequent section 10 after authorized adoption" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH9 -Needle '## 10. Project Notes') -ne 0) { throw "Failed Test 43 adoption: section 9 slice includes subsequent section 10" }
    if ((Get-PrincipleSectionOccurrences -Content $adoptionH9Content -HeadingPrefix $principleH9 -Needle 'profile: balanced') -ne 0) { throw "Failed Test 43 adoption: section 9 slice includes metadata footer" }
    $adoptionFinalLines = [System.IO.File]::ReadAllLines($adoptionProfilePath)
    $adoptionH8Line = Get-AdoptionLineNumber -Lines $adoptionFinalLines -Pattern '^## 8\. Project Goals'
    $adoptionH9Line = Get-AdoptionLineNumber -Lines $adoptionFinalLines -Pattern '^## 9\. Engineering Decision Principles'
    $adoptionH10Line = Get-AdoptionLineNumber -Lines $adoptionFinalLines -Pattern '^## 10\. Project Notes'
    $adoptionProfileLine = Get-AdoptionLineNumber -Lines $adoptionFinalLines -Pattern '^profile:[ \t]'
    $adoptionTrackingLine = Get-AdoptionLineNumber -Lines $adoptionFinalLines -Pattern '^tracking:[ \t]'
    if ($adoptionH8Line -le 0 -or $adoptionH9Line -le $adoptionH8Line -or $adoptionH10Line -le $adoptionH9Line -or $adoptionProfileLine -le $adoptionH10Line -or $adoptionTrackingLine -le $adoptionProfileLine) { throw "Failed Test 43 adoption: section and footer order changed" }
    $adoptionH9Before = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionProfilePath))
    $adoptionH9Out = Invoke-InitInProcess -ScriptPath (Join-Path $RepoRoot "init.ps1") -ArgTokens @("-ProjectRoot", $adoptionRoot, "--balanced", "--host=agents")
    if ($adoptionH9Out.ExitCode -ne 0) { throw "Failed Test 43 adoption: adopted init failed: $($adoptionH9Out.Output)" }
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($adoptionProfilePath)) -cne $adoptionH9Before) { throw "Failed Test 43 adoption: authorized adopted profile changed during installer update" }
    $adoptionH9AfterContent = [System.IO.File]::ReadAllText($adoptionProfilePath, [System.Text.Encoding]::UTF8)
    if ($adoptionH8SliceBefore -cne (Get-PrincipleSectionContent -Content $adoptionH9AfterContent -HeadingPrefix $principleH8)) { throw "Failed Test 43 adoption: section 8 bytes changed during installer update" }
    if ($adoptionH9SliceBefore -cne (Get-PrincipleSectionContent -Content $adoptionH9AfterContent -HeadingPrefix $principleH9)) { throw "Failed Test 43 adoption: section 9 bytes changed during installer update" }
    Assert-AdoptionFooterPreserved -Content $adoptionH9AfterContent -FooterBefore $adoptionFooterBefore
    Assert-AdoptionProjectFilesUnchanged -ReadmePath $adoptionReadmePath -ReadmeBefore $adoptionReadmeBefore -NotesPath $adoptionNotesPath -NotesBefore $adoptionNotesBefore
    Write-Host "Synthetic existing-project adoption fixture: legacy profile without §8/§9, user-owned content, project files, section-aware §8/§9 placement, subsequent §10 and footer order, and authorized partial §8 then §9 edits preserved without reinstall or automatic migration"

    Write-Host "Section-aware goal/principle projection guard: init.ps1 fresh/empty/legacy/section8-only/section9-only/both/section10/footer/EOF/LF/CRLF profiles ok (CRLF normalization to LF disclosed)"

    Write-Host "init.ps1 non-destructive update, fail-closed CLI parser (unknown flag, unknown tracking, two project roots; nothing created), byte-identical -Help/--help with the full option list, CRLF/LF compatibility, duplicate/reversed/incomplete markers, literal $, UTF-8 emoji/CJK, directory target, strict byte-idempotency, host selection, add-host, custom-target, containment, transaction rollback, GitHub-template tracking gate, freshness-aware hint (empty, busy, courier-staged, submodule-staged), dangling-kit warning (unstaged, complete, partial, two-file, missing-manifest-row, empty-scripts, missing-lite-workflow, deinitialized-submodule, deleted-submodule-directory, drifted-submodule, obstructed-untracked-file, nested-project-root) with install-door-matched recovery advice (courier replace with a data-loss warning, submodule in-place restore EXECUTED and verified in all four submodule states, deinitialized and deleted-directory submodules restored in place, drifted checkout returned to the recorded commit, nested project root classified from the toplevel index), install-door structural-assert tests, directive-block strip mode (mixed prose preserved, whitespace-only host file deleted, CRLF and no-final-newline EOF bytes preserved, --dry-run writes nothing, malformed and reversed markers refused, door-matched .promptkit/ removal hints, canonical protected-path aliases including the Windows separator form and an in-repo symlink), the manifest coverage guard (every engine-relative reference is a manifest row or a reasoned exemption), and the QUICKSTART removal recipe (commands extracted from QUICKSTART.md's Removing section bash fence and EXECUTED against a submodule registered under a name containing a space and holding a detached-only commit plus an ignored file: the name resolved before removal where the old awk lookup returns nothing, the quoted module path where the unquoted expansion dies, --all finding the detached commit where --branches finds nothing, --ignored reporting the ignored file where a plain status reports nothing, a non-forced deinit exiting 0 and DELETING that ignored file, the module repository inspected directly instead of through the deinitialized work tree, deinit/rm/commit leaving no gitlink and an empty .gitmodules, the leftover module repository making a plain re-add fail while --force reuses it, hard-link candidates to PROMPTKIT.md, docs/STATE.md and .promptkit/ refused by file identity with the protected files byte-identical, two names for one inode stripped once, the engine identity of a git-less courier install preserved across a later direct run without an explicit --engine-version= and still overridable by one, and the PowerShell twin pinned by shape) passed." -ForegroundColor Green
    }
} finally {
    Remove-Item -Path $TestRoot -Recurse -Force -ErrorAction SilentlyContinue
}
