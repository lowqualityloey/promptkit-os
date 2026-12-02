# PromptKit OS - host invocation-adapter fixtures (issue #857).
#
# PowerShell twin of scripts/tests/run-invocation-adapters-tests.sh. It proves
# the same invocation-gating contract through the PowerShell front doors, so
# parity is a gate rather than a claim (T1 invariant I6):
#   1. the manifest validator fails closed on drift, orphans, and bad classes;
#   2. the adapter installer renders exactly the user-only workflows, is
#      byte-identical on re-run, detects drift, and refuses to touch a file it
#      did not create or a path that escapes the project root;
#   3. the OpenCode path stays advisory and never writes opencode.json;
#   4. pk:doctor reports the opt-in as absent on a default install, passes a
#      healthy install, and flags a tampered adapter;
#   5. init.sh, init.ps1 and the npm courier never reference the installer
#      (T1 invariant I3: nothing installs enforcement by default).

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$validatorPs1 = Join-Path $repoRoot "scripts/validate-workflow-invocation.ps1"
$installerPs1 = Join-Path $repoRoot "scripts/install-invocation-adapters.ps1"
$doctorPs1 = Join-Path $repoRoot "scripts/check-doctor.ps1"
$manifestSrc = Join-Path $repoRoot "scripts/workflow-invocation-classes.txt"

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("pk-invocation-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null

$script:passed = 0
$script:failed = 0
$script:skipped = 0

function Pass-Case([string]$Name) {
    $script:passed += 1
    Write-Output "PASS|$Name"
}

function Fail-Case([string]$Name) {
    $script:failed += 1
    [Console]::Error.WriteLine("FAIL|$Name")
}

function Skip-Case([string]$Name) {
    $script:skipped += 1
    Write-Output "SKIP|$Name"
}

function Assert-Exit([string]$Name, [int]$Want, [int]$Got) {
    if ($Got -eq $Want) { Pass-Case $Name } else { Fail-Case "$Name (exit $Got, want $Want)" }
}

function Assert-Contains([string]$Name, [string]$Needle, [string]$Haystack) {
    if ($Haystack -and $Haystack.Contains($Needle)) { Pass-Case $Name } else { Fail-Case "$Name (missing: $Needle)" }
}

function Assert-NotContains([string]$Name, [string]$Needle, [string]$Haystack) {
    if ($Haystack -and $Haystack.Contains($Needle)) { Fail-Case "$Name (unexpected: $Needle)" } else { Pass-Case $Name }
}

function Assert-Equal([string]$Name, [string]$Want, [string]$Got) {
    if ($Want -eq $Got) { Pass-Case $Name } else { Fail-Case "$Name (got $Got, want $Want)" }
}

# Runs the forwarder in a child pwsh so the process stderr stream is genuinely
# captured. In-process invocation sends [Console]::Error to the parent's stderr
# handle, which PowerShell redirection does not see.
function Invoke-Child([string]$File, [string[]]$Arguments) {
    $pwsh = (Get-Process -Id $PID).Path
    $output = & $pwsh -NoProfile -File $File @Arguments 2>&1 | Out-String
    return @{ Exit = $LASTEXITCODE; Output = $output }
}

function Get-TreeHash([string]$Dir) {
    $lines = Get-ChildItem -LiteralPath $Dir -Recurse -File | Sort-Object FullName | ForEach-Object {
        $rel = $_.FullName.Substring($Dir.Length).TrimStart([char]92, [char]47)
        $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
        "$rel $hash"
    }
    $joined = ($lines -join "`n")
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($joined)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace("-", "").ToLowerInvariant()
}

# A minimal project root the installer and doctor both accept: the manifest, the
# workflow bodies it points at, and the PROMPTKIT.md doctor requires.
function New-Root([string]$Dir) {
    foreach ($sub in @("scripts", "workflows", "docs/tasks")) {
        New-Item -ItemType Directory -Path (Join-Path $Dir $sub) -Force | Out-Null
    }
    Copy-Item -LiteralPath $manifestSrc -Destination (Join-Path $Dir "scripts/workflow-invocation-classes.txt")
    foreach ($name in @("auto", "commit", "onboard", "pr", "ship", "api", "auth", "checkpoint", "data", "debug", "design-system", "doctor", "fix", "perf", "plan", "profile", "refactor", "reflect", "research", "review", "route", "sync", "tasks", "test", "tutor", "verify-bootstrap")) {
        Set-Content -LiteralPath (Join-Path $Dir "workflows/$name.md") -Value "# $name Workflow"
    }
    Set-Content -LiteralPath (Join-Path $Dir "PROMPTKIT.md") -Value "profile: balanced"
}

# The five user-only workflows, ordinal-sorted, as the manifest declares them.
$userOnlyNames = @("auto", "commit", "onboard", "pr", "ship")
$modelInvocableNames = @("api", "auth", "checkpoint", "data", "debug", "design-system", "doctor", "fix", "perf", "plan", "profile", "refactor", "reflect", "research", "review", "route", "sync", "tasks", "test", "tutor", "verify-bootstrap")

function Get-SkillsDir([string]$HostName) {
    switch ($HostName) {
        "claude" { return ".claude/skills" }
        "cursor" { return ".cursor/skills" }
        "codex" { return ".agents/skills" }
        default { throw "unknown host $HostName" }
    }
}

# Doctor rows for the invocation scope only, so an unrelated check in a minimal
# fixture cannot mask the row this suite is asserting on.
function Get-InvocationRows([string]$Output) {
    return (@($Output -split "`n" | Where-Object { $_ -match '^invocation(:|\t)' }) -join "`n")
}

$script:SymlinkCapable = $false
try {
    $probeRoot = Join-Path $tmp "symlink-probe"
    New-Item -ItemType Directory -Path (Join-Path $probeRoot "target") -Force | Out-Null
    $probeLink = Join-Path $probeRoot "link"
    New-Item -ItemType SymbolicLink -Path $probeLink -Target (Join-Path $probeRoot "target") -ErrorAction Stop | Out-Null
    $script:SymlinkCapable = $null -ne (Get-Item -LiteralPath $probeLink -Force -ErrorAction SilentlyContinue)
} catch {
    $script:SymlinkCapable = $false
}

try {
    # --- 1. manifest validation --------------------------------------------

    $clean = Join-Path $tmp "clean"
    New-Root $clean
    $r = Invoke-Child $validatorPs1 @("-Root", $clean)
    Assert-Exit "validator passes on the shipped manifest" 0 $r.Exit
    Assert-Contains "validator reports the row split" "26 rows (5 user-only, 21 model-invocable)" $r.Output

    $unclassified = Join-Path $tmp "unclassified"
    New-Root $unclassified
    Set-Content -LiteralPath (Join-Path $unclassified "workflows/extra.md") -Value "# extra"
    $r = Invoke-Child $validatorPs1 @("-Root", $unclassified)
    Assert-Exit "validator fails on an unclassified workflow" 1 $r.Exit
    Assert-Contains "validator names the unclassified workflow" "unclassified|VIOLATION|extra" $r.Output

    $orphan = Join-Path $tmp "orphan"
    New-Root $orphan
    Add-Content -LiteralPath (Join-Path $orphan "scripts/workflow-invocation-classes.txt") -Value "ghost|model-invocable"
    $r = Invoke-Child $validatorPs1 @("-Root", $orphan)
    Assert-Exit "validator fails on an orphan manifest row" 1 $r.Exit
    Assert-Contains "validator names the orphan row" "orphan|VIOLATION|ghost" $r.Output

    $badclass = Join-Path $tmp "badclass"
    New-Root $badclass
    Add-Content -LiteralPath (Join-Path $badclass "scripts/workflow-invocation-classes.txt") -Value "extra|sometimes"
    Set-Content -LiteralPath (Join-Path $badclass "workflows/extra.md") -Value "# extra"
    $r = Invoke-Child $validatorPs1 @("-Root", $badclass)
    Assert-Exit "validator fails closed on an unknown class" 2 $r.Exit
    Assert-Contains "validator reports the unknown class" 'unknown class "sometimes"' $r.Output

    $nomanifest = Join-Path $tmp "nomanifest"
    New-Item -ItemType Directory -Path (Join-Path $nomanifest "workflows") -Force | Out-Null
    $r = Invoke-Child $validatorPs1 @("-Root", $nomanifest)
    Assert-Exit "validator fails closed when the manifest is missing" 2 $r.Exit

    # --- 2. adapter install / check / remove -------------------------------

    foreach ($hostName in @("claude", "cursor", "codex")) {
        $root = Join-Path $tmp "host-$hostName"
        New-Root $root
        $skills = Get-SkillsDir $hostName

        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Install")
        Assert-Exit "$hostName`: install succeeds" 0 $r.Exit

        $count = 0
        foreach ($name in $userOnlyNames) {
            if (Test-Path -LiteralPath (Join-Path $root "$skills/pk-$name/SKILL.md") -PathType Leaf) { $count += 1 }
        }
        Assert-Equal "$hostName`: an adapter exists for every user-only workflow" "5" "$count"

        $leaked = 0
        foreach ($name in $modelInvocableNames) {
            if (Test-Path -LiteralPath (Join-Path $root "$skills/pk-$name")) { $leaked += 1 }
        }
        Assert-Equal "$hostName`: no adapter exists for a model-invocable workflow" "0" "$leaked"

        if ($hostName -eq "codex") {
            $policies = 0
            foreach ($name in $userOnlyNames) {
                $policy = Join-Path $root "$skills/pk-$name/agents/openai.yaml"
                if ((Test-Path -LiteralPath $policy -PathType Leaf) -and ((Get-Content -LiteralPath $policy -Raw).Contains("allow_implicit_invocation: false"))) { $policies += 1 }
            }
            Assert-Equal "codex: every adapter carries the implicit-invocation gate" "5" "$policies"
        } else {
            $gates = 0
            foreach ($name in $userOnlyNames) {
                $skill = Join-Path $root "$skills/pk-$name/SKILL.md"
                if ((Test-Path -LiteralPath $skill -PathType Leaf) -and ((Get-Content -LiteralPath $skill -Raw) -match '(?m)^disable-model-invocation: true$')) { $gates += 1 }
            }
            Assert-Equal "$hostName`: every adapter carries disable-model-invocation" "5" "$gates"
        }

        $firstHash = Get-TreeHash $root
        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Install")
        Assert-Exit "$hostName`: re-install succeeds" 0 $r.Exit
        Assert-Contains "$hostName`: re-install reports no change" "RESULT|CURRENT" $r.Output
        Assert-Equal "$hostName`: re-install is byte-identical" $firstHash (Get-TreeHash $root)

        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Check")
        Assert-Exit "$hostName`: check passes on a clean install" 0 $r.Exit
        Assert-Contains "$hostName`: check reports current" "RESULT|CURRENT" $r.Output

        # Drift: append a line to one managed adapter and the check must fail.
        Add-Content -LiteralPath (Join-Path $root "$skills/pk-pr/SKILL.md") -Value "hand edit"
        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Check")
        Assert-Exit "$hostName`: check fails on drift" 1 $r.Exit
        Assert-Contains "$hostName`: check names the drifted file" "DRIFT|" $r.Output

        # A hand-edited managed file must not be deleted, and the refusal must be
        # atomic: nothing else in the tree may disappear.
        $beforeRefusal = Get-TreeHash $root
        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Remove")
        Assert-Exit "$hostName`: remove refuses a hand-edited managed file" 2 $r.Exit
        Assert-Contains "$hostName`: refusal explains itself" "refusing to delete a managed file a human edited" $r.Output
        Assert-Equal "$hostName`: refusal leaves the tree untouched" $beforeRefusal (Get-TreeHash $root)

        # Restore, then a clean remove must delete every managed file and prune
        # the directories it created.
        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Install")
        Assert-Exit "$hostName`: install repairs the drift" 0 $r.Exit
        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Remove")
        Assert-Exit "$hostName`: remove succeeds on a clean install" 0 $r.Exit
        Assert-Contains "$hostName`: remove reports removal" "RESULT|REMOVED" $r.Output
        if (Test-Path -LiteralPath (Join-Path $root $skills)) {
            Fail-Case "$hostName`: remove prunes the skills directory it created"
        } else {
            Pass-Case "$hostName`: remove prunes the skills directory it created"
        }

        $r = Invoke-Child $installerPs1 @("-Root", $root, "-Host", $hostName, "-Check")
        Assert-Exit "$hostName`: check passes once the adapters are gone" 0 $r.Exit
        Assert-Contains "$hostName`: check reports the opt-in as absent" "RESULT|ABSENT" $r.Output
    }

    # --- 2b. fail-closed refusals ------------------------------------------

    $foreign = Join-Path $tmp "foreign"
    New-Root $foreign
    New-Item -ItemType Directory -Path (Join-Path $foreign ".claude/skills/pk-auto") -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $foreign ".claude/skills/pk-auto/SKILL.md") -Value "user content"
    $r = Invoke-Child $installerPs1 @("-Root", $foreign, "-Host", "claude", "-Install")
    Assert-Exit "installer refuses to overwrite a file it did not create" 2 $r.Exit
    Assert-Contains "refusal names the foreign file" "refusing to overwrite a file PromptKit OS did not create" $r.Output
    Assert-Equal "refusal leaves the foreign file intact" "user content" (Get-Content -LiteralPath (Join-Path $foreign ".claude/skills/pk-auto/SKILL.md") -Raw).Trim()

    if ($script:SymlinkCapable) {
        $symlinked = Join-Path $tmp "symlinked"
        New-Root $symlinked
        New-Item -ItemType Directory -Path (Join-Path $symlinked "outside") -Force | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $symlinked ".claude") -Target (Join-Path $symlinked "outside") -ErrorAction Stop | Out-Null
        $r = Invoke-Child $installerPs1 @("-Root", $symlinked, "-Host", "claude", "-Install")
        Assert-Exit "installer refuses to write through a symlinked directory" 2 $r.Exit
        Assert-Contains "symlink refusal explains itself" "refusing to write through a symlink" $r.Output
        $written = @(Get-ChildItem -LiteralPath (Join-Path $symlinked "outside") -Force)
        Assert-Equal "symlink refusal wrote nothing through the link" "0" "$($written.Count)"

        $escaping = Join-Path $tmp "escaping"
        New-Root $escaping
        $escapeTarget = Join-Path $tmp "escape-target"
        New-Item -ItemType Directory -Path (Join-Path $escaping ".cursor") -Force | Out-Null
        New-Item -ItemType Directory -Path $escapeTarget -Force | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $escaping ".cursor/skills") -Target $escapeTarget -ErrorAction Stop | Out-Null
        $r = Invoke-Child $installerPs1 @("-Root", $escaping, "-Host", "cursor", "-Install")
        Assert-Exit "installer refuses a path that escapes the project root" 2 $r.Exit
        $escaped = @(Get-ChildItem -LiteralPath $escapeTarget -Force)
        Assert-Equal "out-of-root refusal wrote nothing outside the root" "0" "$($escaped.Count)"
    } else {
        Skip-Case "installer refuses to write through a symlinked directory (symlink creation unavailable on this platform)"
        Skip-Case "installer refuses a path that escapes the project root (symlink creation unavailable on this platform)"
    }

    $badhost = Join-Path $tmp "badhost"
    New-Root $badhost
    $r = Invoke-Child $installerPs1 @("-Root", $badhost, "-Host", "nope", "-Install")
    Assert-Exit "installer rejects an unknown host" 2 $r.Exit
    Assert-Contains "unknown-host refusal lists the supported hosts" "unknown host: nope" $r.Output

    $noaction = Join-Path $tmp "noaction"
    New-Root $noaction
    $r = Invoke-Child $installerPs1 @("-Root", $noaction, "-Host", "claude")
    Assert-Exit "installer requires an action" 2 $r.Exit

    # --- 3. OpenCode stays advisory ----------------------------------------

    $opencode = Join-Path $tmp "opencode"
    New-Root $opencode
    $opencodeJson = Join-Path $opencode "opencode.json"
    Set-Content -LiteralPath $opencodeJson -Value "{`n  `"`$schema`": `"https://opencode.ai/config.json`"`n}"
    $opencodeBefore = (Get-FileHash -LiteralPath $opencodeJson -Algorithm SHA256).Hash

    $r = Invoke-Child $installerPs1 @("-Root", $opencode, "-PrintOpencodeSnippet")
    Assert-Exit "opencode snippet exits 0" 0 $r.Exit
    $snippet = $r.Output
    $parsed = $null
    try { $parsed = $snippet | ConvertFrom-Json } catch { $parsed = $null }
    if ($null -ne $parsed) { Pass-Case "opencode snippet is valid JSON" } else { Fail-Case "opencode snippet is valid JSON" }
    $denies = 0
    foreach ($name in $userOnlyNames) {
        if ($snippet.Contains("`"pk-$name`": `"deny`"")) { $denies += 1 }
    }
    Assert-Equal "opencode snippet denies every user-only workflow" "5" "$denies"
    Assert-NotContains "opencode snippet denies no model-invocable workflow" 'pk-review' $snippet

    $r = Invoke-Child $installerPs1 @("-Root", $opencode, "-Host", "opencode", "-Install")
    Assert-Exit "opencode install is advisory and exits 0" 0 $r.Exit
    Assert-Contains "opencode install says it is advisory" "ADVISORY" $r.Output
    Assert-Contains "opencode install points at the snippet" "--print-opencode-snippet" $r.Output
    Assert-Equal "opencode install never modifies opencode.json" $opencodeBefore (Get-FileHash -LiteralPath $opencodeJson -Algorithm SHA256).Hash
    if (Test-Path -LiteralPath (Join-Path $opencode ".opencode/skills")) {
        Fail-Case "opencode install creates no adapter directory"
    } else {
        Pass-Case "opencode install creates no adapter directory"
    }

    # --- 4. pk:doctor integration ------------------------------------------

    $doctorDefault = Join-Path $tmp "doctor-default"
    New-Root $doctorDefault
    $r = Invoke-Child $doctorPs1 @($doctorDefault)
    $rows = Get-InvocationRows $r.Output
    Assert-Contains "doctor reports the opt-in as absent on a default install" "SKIP(opt-in absent)" $rows
    Assert-NotContains "doctor never fails a default install over invocation gating" "DIVERGED" $rows

    $doctorOk = Join-Path $tmp "doctor-ok"
    New-Root $doctorOk
    Invoke-Child $installerPs1 @("-Root", $doctorOk, "-Host", "claude", "-Install") | Out-Null
    Invoke-Child $installerPs1 @("-Root", $doctorOk, "-Host", "codex", "-Install") | Out-Null
    $r = Invoke-Child $doctorPs1 @($doctorOk)
    $rows = Get-InvocationRows $r.Output
    Assert-Contains "doctor sees the installed claude adapters" "invocation:.claude/skills/pk-pr/SKILL.md" $rows
    Assert-Contains "doctor sees the installed codex adapters" "invocation:.agents/skills/pk-ship/SKILL.md" $rows
    Assert-NotContains "doctor passes a healthy adapter install" "DIVERGED" $rows

    $doctorDrift = Join-Path $tmp "doctor-drift"
    New-Root $doctorDrift
    Invoke-Child $installerPs1 @("-Root", $doctorDrift, "-Host", "claude", "-Install") | Out-Null
    $driftSkill = Join-Path $doctorDrift ".claude/skills/pk-pr/SKILL.md"
    $driftText = (Get-Content -LiteralPath $driftSkill -Raw) -replace '(?m)^disable-model-invocation: true$', 'disable-model-invocation: false'
    Set-Content -LiteralPath $driftSkill -Value $driftText -NoNewline
    $r = Invoke-Child $doctorPs1 @($doctorDrift)
    $rows = Get-InvocationRows $r.Output
    Assert-Contains "doctor flags a tampered host gate" "DIVERGED" $rows
    Assert-Contains "doctor names the tampered adapter" "invocation:.claude/skills/pk-pr/SKILL.md" $rows

    if ($script:SymlinkCapable) {
        $doctorSymlink = Join-Path $tmp "doctor-symlink"
        New-Root $doctorSymlink
        Invoke-Child $installerPs1 @("-Root", $doctorSymlink, "-Host", "claude", "-Install") | Out-Null
        $leaf = Join-Path $doctorSymlink ".claude/skills/pk-pr/SKILL.md"
        $outsideLeaf = Join-Path $doctorSymlink "outside-leaf.md"
        Move-Item -LiteralPath $leaf -Destination $outsideLeaf
        New-Item -ItemType SymbolicLink -Path $leaf -Target $outsideLeaf -ErrorAction Stop | Out-Null
        $r = Invoke-Child $doctorPs1 @($doctorSymlink)
        $rows = Get-InvocationRows $r.Output
        Assert-Contains "doctor flags a symlinked adapter" "adapter path is or contains a symlink" $rows
    } else {
        Skip-Case "doctor flags a symlinked adapter (symlink creation unavailable on this platform)"
    }

    # --- 5. I3: nothing installs an adapter by default ---------------------

    foreach ($courier in @("init.sh", "init.ps1", "package/bin/promptkit-os.js")) {
        $path = Join-Path $repoRoot $courier
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Fail-Case "I3: $courier is missing from the checkout"
        } elseif ((Get-Content -LiteralPath $path -Raw).Contains("install-invocation-adapters")) {
            Fail-Case "I3: $courier must not reference the invocation-adapter installer"
        } else {
            Pass-Case "I3: $courier does not reference the invocation-adapter installer"
        }
    }

    # --- summary -----------------------------------------------------------

    if ($script:failed -eq 0) {
        Write-Output "INVOCATION_ADAPTER_TESTS|PASS|$($script:passed) passed, $($script:skipped) skipped"
        exit 0
    }
    [Console]::Error.WriteLine("INVOCATION_ADAPTER_TESTS|FAIL|$($script:failed) failed, $($script:passed) passed, $($script:skipped) skipped")
    exit 1
}
finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
