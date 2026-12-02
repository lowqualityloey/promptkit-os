# PromptKit OS - consumer enforcement fixtures (T2 pilot, issue #856).
#
# PowerShell twin of scripts/tests/run-consumer-enforcement-tests.sh. It proves
# the same six idempotency properties from the enforcement spec section 6.1 and
# the same exit-code contract from section 5.4, through the PowerShell front
# doors, so parity is a gate rather than a claim (T1 invariant I6).

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$checkerSh = Join-Path $repoRoot "scripts/check-consumer-enforcement.sh"
$checkerPs1 = Join-Path $repoRoot "scripts/check-consumer-enforcement.ps1"
$checkerMjs = Join-Path $repoRoot "scripts/check-consumer-enforcement.mjs"
$installerSh = Join-Path $repoRoot "scripts/install-enforcement-hook.sh"
$installerPs1 = Join-Path $repoRoot "scripts/install-enforcement-hook.ps1"
$installerMjs = Join-Path $repoRoot "scripts/install-enforcement-hook.mjs"

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("pk-enforcement-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null

$script:passed = 0
$script:failed = 0

function Pass-Case([string]$Name) {
    $script:passed += 1
    Write-Output "PASS|$Name"
}

function Fail-Case([string]$Name) {
    $script:failed += 1
    [Console]::Error.WriteLine("FAIL|$Name")
}

function Assert-Exit([string]$Name, [int]$Want, [int]$Got) {
    if ($Got -eq $Want) { Pass-Case $Name } else { Fail-Case "$Name (exit $Got, want $Want)" }
}

function Assert-Contains([string]$Name, [string]$Needle, [string]$Haystack) {
    if ($Haystack -and $Haystack.Contains($Needle)) { Pass-Case $Name } else { Fail-Case "$Name (missing: $Needle)" }
}

function Assert-Equal([string]$Name, [string]$Want, [string]$Got) {
    if ($Want -eq $Got) { Pass-Case $Name } else { Fail-Case "$Name (got $Got, want $Want)" }
}

function Invoke-Capture([string]$File, [string[]]$Arguments) {
    $output = & $File @Arguments 2>&1 | Out-String
    return @{ Exit = $LASTEXITCODE; Output = $output }
}

# Runs the forwarder in a child pwsh so the process stderr stream is genuinely
# captured. In-process invocation sends [Console]::Error to the parent's stderr
# handle, which PowerShell redirection does not see.
function Invoke-Child([string]$File, [string[]]$Arguments) {
    $pwsh = (Get-Process -Id $PID).Path
    $output = & $pwsh -NoProfile -File $File @Arguments 2>&1 | Out-String
    return @{ Exit = $LASTEXITCODE; Output = $output }
}

function New-ValidTree([string]$Dir) {
    foreach ($sub in @("templates", "workflows", "protocols", "docs")) {
        New-Item -ItemType Directory -Path (Join-Path $Dir $sub) -Force | Out-Null
    }
    Set-Content -LiteralPath (Join-Path $Dir "AGENTS.md") -Value @("<!-- PROMPTKIT_START -->", "directive", "<!-- PROMPTKIT_END -->")
    Set-Content -LiteralPath (Join-Path $Dir "PROMPTKIT.md") -Value "profile: balanced"
    Set-Content -LiteralPath (Join-Path $Dir "templates/agent-directive-template.md") -Value "# directive"
    Set-Content -LiteralPath (Join-Path $Dir "workflows/plan.md") -Value "# plan"
    Set-Content -LiteralPath (Join-Path $Dir "protocols/code-quality-gate.md") -Value "# gate"
    Set-Content -LiteralPath (Join-Path $Dir "docs/STATE.md") -Value "# state"
}

function New-Repo([string]$Dir) {
    New-Item -ItemType Directory -Path (Join-Path $Dir "scripts") -Force | Out-Null
    & git -C $Dir init -q . | Out-Null
    & git -C $Dir config user.email "fixture@example.invalid" | Out-Null
    & git -C $Dir config user.name "Fixture" | Out-Null
    & git -C $Dir config commit.gpgsign false | Out-Null
    $hooks = Get-HooksDir $Dir
    if (Test-Path -LiteralPath $hooks) { Get-ChildItem -LiteralPath $hooks -File | Remove-Item -Force }
    foreach ($name in @("check-consumer-enforcement.mjs", "check-consumer-enforcement.sh", "check-consumer-enforcement.ps1", "install-enforcement-hook.mjs", "install-enforcement-hook.sh", "install-enforcement-hook.ps1")) {
        Copy-Item -LiteralPath (Join-Path $repoRoot "scripts/$name") -Destination (Join-Path $Dir "scripts/$name") -Force
    }
}

function Get-HooksDir([string]$Dir) {
    return (& git -C $Dir rev-parse --path-format=absolute --git-path hooks | Out-String).Trim()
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

function Get-CommitExit([string]$Dir) {
    & git -C $Dir add -A 2>&1 | Out-Null
    & git -C $Dir commit -q -m "fixture commit" 2>&1 | Out-Null
    return $LASTEXITCODE
}

try {
    # --- entry point contract ---------------------------------------------

    $valid = Join-Path $tmp "valid"
    New-Item -ItemType Directory -Path $valid -Force | Out-Null
    New-ValidTree $valid

    $r = Invoke-Capture $checkerPs1 @("-Root", $valid)
    Assert-Exit "entry point passes a valid tree" 0 $r.Exit
    Assert-Contains "entry point reports the directive check" "directive|PASS" $r.Output
    Assert-Contains "entry point reports the profile check" "profile|PASS balanced" $r.Output
    Assert-Contains "entry point reports the engine check" "engine|PASS" $r.Output
    Assert-Contains "entry point reports the state check" "state|PASS" $r.Output
    Assert-Contains "entry point reports the attribution check" "attribution|PASS" $r.Output
    Assert-Contains "entry point ends with result|PASS" "result|PASS" $r.Output

    $empty = Join-Path $tmp "empty"
    New-Item -ItemType Directory -Path $empty -Force | Out-Null
    $r = Invoke-Capture $checkerPs1 @("-Root", $empty)
    Assert-Exit "entry point fails a violating tree" 1 $r.Exit
    Assert-Contains "violating tree reports result|VIOLATION" "result|VIOLATION" $r.Output
    Assert-Contains "violating tree names the missing directive" "directive|VIOLATION" $r.Output

    $r = Invoke-Capture $checkerPs1 @("-Root", (Join-Path $tmp "does-not-exist"))
    Assert-Exit "entry point errors on a missing root" 2 $r.Exit
    Assert-Contains "missing root reports result|ERROR" "result|ERROR" $r.Output

    $r = Invoke-Capture $checkerPs1 @("--bogus")
    Assert-Exit "entry point errors on an unknown argument" 2 $r.Exit

    $r = Invoke-Capture $checkerPs1 @("--help")
    Assert-Exit "entry point help exits 0" 0 $r.Exit
    Assert-Contains "help documents the exit contract" "Exit codes" $r.Output

    $before = Get-TreeHash $valid
    Invoke-Capture $checkerPs1 @("-Root", $valid) | Out-Null
    Assert-Equal "entry point writes nothing" $before (Get-TreeHash $valid)

    # Fail closed when node is absent: exit 2, never a silent pass.
    $savedPath = $env:PATH
    try {
        $env:PATH = "/nonexistent"
        $r = Invoke-Child $checkerPs1 @("-Root", $valid)
    }
    finally {
        $env:PATH = $savedPath
    }
    Assert-Exit "entry point fails closed without node" 2 $r.Exit
    Assert-Contains "missing node is reported on stderr" "node is required" $r.Output

    # --- installer: marker-managed, re-entrant, reversible -----------------

    $repo = Join-Path $tmp "repo"
    New-Item -ItemType Directory -Path $repo -Force | Out-Null
    New-Repo $repo
    New-ValidTree $repo
    $hook = Join-Path (Get-HooksDir $repo) "pre-commit"

    $r = Invoke-Capture $installerPs1 @("-Root", $repo, "-WithHooks")
    Assert-Exit "installer installs into a repository without a hook" 0 $r.Exit
    Assert-Contains "installer reports INSTALLED" "enforcement-hook|INSTALLED|" $r.Output
    if (Test-Path -LiteralPath $hook) { Pass-Case "installed hook exists" } else { Fail-Case "installed hook exists" }

    $firstHash = (Get-FileHash -LiteralPath $hook -Algorithm SHA256).Hash
    $r = Invoke-Capture $installerPs1 @("-Root", $repo, "-WithHooks")
    Assert-Exit "installer re-run exits 0" 0 $r.Exit
    Assert-Contains "installer re-run reports UNCHANGED" "enforcement-hook|UNCHANGED|" $r.Output
    Assert-Equal "installer re-run is byte-identical" $firstHash (Get-FileHash -LiteralPath $hook -Algorithm SHA256).Hash

    $r = Invoke-Capture $installerPs1 @("-Root", $repo, "-Check")
    Assert-Exit "check reports a current install" 0 $r.Exit
    Assert-Contains "check reports CURRENT" "enforcement-hook|CURRENT|" $r.Output

    $r = Invoke-Capture $installerPs1 @("-Root", $repo, "-Remove")
    Assert-Exit "remove exits 0" 0 $r.Exit
    Assert-Contains "remove reports REMOVED" "enforcement-hook|REMOVED|" $r.Output
    if (Test-Path -LiteralPath $hook) { Fail-Case "remove deletes a hook it created" } else { Pass-Case "remove deletes a hook it created" }

    $r = Invoke-Capture $installerPs1 @("-Root", $repo, "-Remove")
    Assert-Exit "remove on an absent hook exits 0" 0 $r.Exit
    Assert-Contains "remove on an absent hook reports ABSENT" "enforcement-hook|ABSENT|" $r.Output

    # --- installer: preserves and restores a pre-existing hook -------------

    $repo2 = Join-Path $tmp "repo2"
    New-Item -ItemType Directory -Path $repo2 -Force | Out-Null
    New-Repo $repo2
    New-ValidTree $repo2
    $hook2 = Join-Path (Get-HooksDir $repo2) "pre-commit"
    Set-Content -LiteralPath $hook2 -Value @("#!/bin/sh", "echo pre-existing hook", "exit 0")
    & chmod 0700 $hook2
    $originalHash = (Get-FileHash -LiteralPath $hook2 -Algorithm SHA256).Hash
    $originalMode = (& stat -c "%a" $hook2 | Out-String).Trim()

    $r = Invoke-Capture $installerPs1 @("-Root", $repo2, "-WithHooks")
    Assert-Exit "installer installs over a pre-existing hook" 0 $r.Exit
    $sidecar = "$hook2.promptkit-enforcement-orig"
    if (Test-Path -LiteralPath $sidecar) { Pass-Case "installer preserves the original in a sidecar" } else { Fail-Case "installer preserves the original in a sidecar" }
    Assert-Equal "sidecar holds the original bytes" $originalHash (Get-FileHash -LiteralPath $sidecar -Algorithm SHA256).Hash
    Assert-Equal "sidecar holds the original mode" $originalMode (& stat -c "%a" $sidecar | Out-String).Trim()
    Assert-Contains "managed region is present" "# >>> PROMPTKIT_CONSUMER_ENFORCEMENT >>>" (Get-Content -LiteralPath $hook2 -Raw)
    Assert-Contains "pre-existing content survives" "echo pre-existing hook" (Get-Content -LiteralPath $hook2 -Raw)

    $r = Invoke-Capture $installerPs1 @("-Root", $repo2, "-Remove")
    Assert-Exit "remove over a pre-existing hook exits 0" 0 $r.Exit
    Assert-Equal "remove restores the original bytes" $originalHash (Get-FileHash -LiteralPath $hook2 -Algorithm SHA256).Hash
    Assert-Equal "remove restores the original mode" $originalMode (& stat -c "%a" $hook2 | Out-String).Trim()
    if (Test-Path -LiteralPath $sidecar) { Fail-Case "remove deletes the sidecar" } else { Pass-Case "remove deletes the sidecar" }

    # --- installer: drift detection and non-destructive conflict -----------

    $repo3 = Join-Path $tmp "repo3"
    New-Item -ItemType Directory -Path $repo3 -Force | Out-Null
    New-Repo $repo3
    New-ValidTree $repo3
    $hook3 = Join-Path (Get-HooksDir $repo3) "pre-commit"
    Invoke-Capture $installerPs1 @("-Root", $repo3, "-WithHooks") | Out-Null
    $edited = (Get-Content -LiteralPath $hook3 -Raw).Replace('pk_module=""', 'pk_module="hand-edited"')
    Set-Content -LiteralPath $hook3 -Value $edited -NoNewline
    $editedHash = (Get-FileHash -LiteralPath $hook3 -Algorithm SHA256).Hash

    $r = Invoke-Capture $installerPs1 @("-Root", $repo3, "-Check")
    Assert-Exit "check detects drift" 1 $r.Exit
    Assert-Contains "check reports DRIFT" "enforcement-hook|DRIFT|" $r.Output

    $r = Invoke-Capture $installerPs1 @("-Root", $repo3, "-Remove")
    Assert-Exit "remove refuses an edited region" 2 $r.Exit
    Assert-Contains "remove reports REFUSED" "enforcement-hook|REFUSED|" $r.Output
    Assert-Equal "refused remove leaves the file untouched" $editedHash (Get-FileHash -LiteralPath $hook3 -Algorithm SHA256).Hash

    # --- installer: deterministic body -------------------------------------

    $repo4 = Join-Path $tmp "repo4"
    New-Item -ItemType Directory -Path $repo4 -Force | Out-Null
    New-Repo $repo4
    New-ValidTree $repo4
    Invoke-Capture $installerPs1 @("-Root", $repo4, "-WithHooks") | Out-Null
    $hook4 = Join-Path (Get-HooksDir $repo4) "pre-commit"
    Assert-Equal "managed body is deterministic across repositories" $firstHash (Get-FileHash -LiteralPath $hook4 -Algorithm SHA256).Hash

    # --- installer: error paths --------------------------------------------

    $r = Invoke-Capture $installerPs1 @("-Root", (Join-Path $tmp "not-a-repo"), "-WithHooks")
    Assert-Exit "installer errors outside a git repository" 2 $r.Exit

    $r = Invoke-Capture $installerPs1 @("-Root", $repo)
    Assert-Exit "installer requires an action" 2 $r.Exit

    $savedPath = $env:PATH
    try {
        $env:PATH = "/nonexistent"
        $r = Invoke-Capture $installerPs1 @("-Root", $repo, "-WithHooks")
    }
    finally {
        $env:PATH = $savedPath
    }
    Assert-Exit "installer fails closed without node" 2 $r.Exit

    # --- the hook actually blocks ------------------------------------------

    $blocked = Join-Path $tmp "blocked"
    New-Item -ItemType Directory -Path $blocked -Force | Out-Null
    New-Repo $blocked
    New-Item -ItemType Directory -Path (Join-Path $blocked "docs") -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $blocked "docs/STATE.md") -Value "# state"
    Invoke-Capture $installerPs1 @("-Root", $blocked, "-WithHooks") | Out-Null
    Assert-Exit "hook blocks a commit on a violating tree" 1 (Get-CommitExit $blocked)

    $allowed = Join-Path $tmp "allowed"
    New-Item -ItemType Directory -Path $allowed -Force | Out-Null
    New-Repo $allowed
    New-ValidTree $allowed
    Invoke-Capture $installerPs1 @("-Root", $allowed, "-WithHooks") | Out-Null
    Assert-Exit "hook allows a commit on a valid tree" 0 (Get-CommitExit $allowed)

    $early = Join-Path $tmp "early"
    New-Item -ItemType Directory -Path $early -Force | Out-Null
    New-Repo $early
    New-Item -ItemType Directory -Path (Join-Path $early "docs") -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $early "docs/STATE.md") -Value "# state"
    $earlyHook = Join-Path (Get-HooksDir $early) "pre-commit"
    Set-Content -LiteralPath $earlyHook -Value @("#!/bin/sh", "exit 0")
    Invoke-Capture $installerPs1 @("-Root", $early, "-WithHooks") | Out-Null
    Assert-Exit "hook fires before a pre-existing exit 0" 1 (Get-CommitExit $early)

    $failclosed = Join-Path $tmp "failclosed"
    New-Item -ItemType Directory -Path $failclosed -Force | Out-Null
    New-Repo $failclosed
    New-ValidTree $failclosed
    Set-Content -LiteralPath (Join-Path $failclosed "scripts/check-consumer-enforcement.mjs") -Value @("process.exit(2);")
    Invoke-Capture $installerPs1 @("-Root", $failclosed, "-WithHooks") | Out-Null
    Assert-Exit "hook blocks when the checker exits 2" 1 (Get-CommitExit $failclosed)

    # A consumer archive preserves the tracked file mode, and the tracked mode of
    # the forwarders is 0644. The hook must still work when nothing under scripts/
    # is executable, otherwise every commit in a real install is blocked.
    $nonexec = Join-Path $tmp "nonexec"
    New-Item -ItemType Directory -Path $nonexec -Force | Out-Null
    New-Repo $nonexec
    New-ValidTree $nonexec
    & chmod 0644 (Join-Path $nonexec "scripts/check-consumer-enforcement.sh") (Join-Path $nonexec "scripts/check-consumer-enforcement.mjs")
    Invoke-Capture $installerPs1 @("-Root", $nonexec, "-WithHooks") | Out-Null
    Assert-Exit "hook works when the shipped scripts are not executable" 0 (Get-CommitExit $nonexec)

    # --- summary -----------------------------------------------------------

    if ($script:failed -eq 0) {
        Write-Output "CONSUMER_ENFORCEMENT_TESTS|PASS|$($script:passed) passed"
        exit 0
    }
    [Console]::Error.WriteLine("CONSUMER_ENFORCEMENT_TESTS|FAIL|$($script:failed) failed, $($script:passed) passed")
    exit 1
}
finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
