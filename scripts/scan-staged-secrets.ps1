# Scan staged additions for common credential patterns without printing matched content.
param(
    [string]$Root = "."
)

$ErrorActionPreference = "Stop"

function Invoke-GitCapture {
    param([string[]]$GitArguments)

    $gitCommand = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $gitCommand) {
        $gitCommand = Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
    }
    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $gitCommand.Source
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    foreach ($argument in $GitArguments) {
        $null = $startInfo.ArgumentList.Add($argument)
    }

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    $memory = [System.IO.MemoryStream]::new()
    try {
        if (-not $process.Start()) { throw "Could not start Git." }
        $copyTask = $process.StandardOutput.BaseStream.CopyToAsync($memory)
        $errorTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $copyTask.GetAwaiter().GetResult()
        $stderr = $errorTask.GetAwaiter().GetResult()
        return [pscustomobject]@{
            ExitCode = $process.ExitCode
            Bytes = $memory.ToArray()
            ErrorText = $stderr
        }
    }
    finally {
        $memory.Dispose()
        $process.Dispose()
    }
}

function Stop-Scan {
    param([string]$Message)
    [Console]::Error.WriteLine($Message)
    # The bundle temporary exists only for a conformance bundle; a fail-closed
    # path must not leave an unpacked fixture repository behind.
    if ($script:bundleRoot -and (Test-Path -LiteralPath $script:bundleRoot)) {
        try { [System.IO.Directory]::Delete($script:bundleRoot, $true) } catch { }
    }
    exit 2
}

try {
    # ProviderPath (not .Path): .Path can carry the provider qualifier prefix
    # (e.g. Microsoft.PowerShell.Core\FileSystem::\\wsl.localhost\...), which
    # git cannot resolve - every scan would fail closed with no diagnostics.
    $resolvedRoot = (Resolve-Path -LiteralPath $Root -ErrorAction Stop).ProviderPath
    $pathResult = Invoke-GitCapture @("--literal-pathspecs", "-C", $resolvedRoot, "diff", "--cached", "--name-only", "--diff-filter=ACMRT", "-z")
    if ($pathResult.ExitCode -ne 0) {
        Stop-Scan "Staged secret scan could not enumerate staged paths; stop before committing."
    }
    $utf8 = [System.Text.UTF8Encoding]::new($false, $true)
    $pathText = $utf8.GetString($pathResult.Bytes)
    $stagedPaths = @($pathText.Split([char]0, [System.StringSplitOptions]::RemoveEmptyEntries))
}
catch {
    Stop-Scan "Staged secret scan could not enumerate staged paths; stop before committing."
}

# Narrative-surface detectors and their allowlist are externalized data files
# modeled on scripts/harness-security-*.txt. A missing or unreadable file fails
# the scan closed (exit 2), mirroring the Bash twin and check-harness-security.ps1.
$narrativeRulesPath = Join-Path $PSScriptRoot 'narrative-surface-rules.txt'
$narrativePathsPath = Join-Path $PSScriptRoot 'narrative-surface-paths.txt'
$narrativeRulesExtra = $env:PROMPTKIT_NARRATIVE_RULES_EXTRA
$narrativePathsExtra = $env:PROMPTKIT_NARRATIVE_PATHS_EXTRA
if (-not (Test-Path -LiteralPath $narrativeRulesPath -PathType Leaf) -or -not (Test-Path -LiteralPath $narrativePathsPath -PathType Leaf)) {
    Stop-Scan "Staged secret scan could not read its narrative-surface rules; stop before committing."
}
if ($narrativeRulesExtra -and -not (Test-Path -LiteralPath $narrativeRulesExtra -PathType Leaf)) {
    Stop-Scan "Staged secret scan could not read its narrative-surface rules extension; stop before committing."
}
if ($narrativePathsExtra -and -not (Test-Path -LiteralPath $narrativePathsExtra -PathType Leaf)) {
    Stop-Scan "Staged secret scan could not read its narrative-surface allowlist extension; stop before committing."
}

$narrativeRules = @()
foreach ($rulesFile in @($narrativeRulesPath, $narrativeRulesExtra)) {
    if (-not $rulesFile) { continue }
    foreach ($line in (Get-Content -LiteralPath $rulesFile)) {
        $line = $line.TrimEnd([char]13)
        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith('#')) { continue }
        $fields = $line -split '\|'
        if ($fields.Count -ne 3 -or [string]::IsNullOrWhiteSpace($fields[0]) -or [string]::IsNullOrWhiteSpace($fields[1]) -or [string]::IsNullOrWhiteSpace($fields[2])) {
            Stop-Scan "Staged secret scan found a malformed narrative-surface rules row; stop before committing."
        }
        $narrativeRules += [pscustomobject]@{ Rule = $fields[0]; Regex = $fields[1]; Severity = $fields[2] }
    }
}

$narrativeAllow = @()
foreach ($pathsFile in @($narrativePathsPath, $narrativePathsExtra)) {
    if (-not $pathsFile) { continue }
    foreach ($line in (Get-Content -LiteralPath $pathsFile)) {
        $line = $line.TrimEnd([char]13)
        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith('#')) { continue }
        $fields = $line -split '\|'
        if ($fields.Count -ne 2 -or [string]::IsNullOrWhiteSpace($fields[0]) -or $fields[1] -ne 'allow') {
            Stop-Scan "Staged secret scan found a malformed narrative-surface allowlist row; stop before committing."
        }
        $narrativeAllow += $fields[0]
    }
}

$detectors = @(
    [pscustomobject]@{ Pattern = 'BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY'; Category = 'private-key marker' },
    [pscustomobject]@{ Pattern = 'AKIA[0-9A-Z]+'; Category = 'AWS access-key pattern' },
    [pscustomobject]@{ Pattern = 'ghp_[A-Za-z0-9]+'; Category = 'GitHub token pattern' },
    [pscustomobject]@{ Pattern = 'github_pat_[A-Za-z0-9_]+'; Category = 'GitHub fine-grained token pattern' },
    [pscustomobject]@{ Pattern = 'sk_live_[0-9a-zA-Z]+'; Category = 'Stripe live-key pattern' },
    [pscustomobject]@{ Pattern = 'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'; Category = 'JWT-like token pattern' },
    [pscustomobject]@{ Pattern = 'gho_[A-Za-z0-9]+'; Category = 'GitHub OAuth token pattern' },
    [pscustomobject]@{ Pattern = 'ghu_[A-Za-z0-9]+'; Category = 'GitHub user token pattern' },
    [pscustomobject]@{ Pattern = 'ghs_[A-Za-z0-9]+'; Category = 'GitHub server token pattern' },
    [pscustomobject]@{ Pattern = 'ghr_[A-Za-z0-9]+'; Category = 'GitHub refresh token pattern' },
    [pscustomobject]@{ Pattern = 'xox[baprs]-[A-Za-z0-9-]+'; Category = 'Slack token pattern' },
    [pscustomobject]@{ Pattern = 'AIza[0-9A-Za-z_-]+'; Category = 'Google API key pattern' },
    [pscustomobject]@{ Pattern = 'sk-proj-[A-Za-z0-9_-]{20,}'; Category = 'OpenAI project-token pattern' },
    [pscustomobject]@{ Pattern = 'sk-ant-[A-Za-z0-9_-]{20,}'; Category = 'Anthropic API-key pattern' },
    [pscustomobject]@{ Pattern = 'npm_[A-Za-z0-9]{30,}'; Category = 'npm access-token pattern' },
    [pscustomobject]@{ Pattern = 'sk_test_[A-Za-z0-9]{24,}'; Category = 'Stripe test-key pattern' },
    [pscustomobject]@{ Pattern = 'rk_live_[A-Za-z0-9]{24,}'; Category = 'Stripe restricted-key pattern' },
    [pscustomobject]@{ Pattern = 'sk-[A-Za-z0-9]{48,}'; Category = 'OpenAI classic-key pattern' },
    [pscustomobject]@{ Pattern = 'password\s*[:=]\s*["''][^"'']+["'']'; Category = 'password-assignment pattern' }
)

# Published conformance captures carry their seeded fixture as a git bundle.
# Git classifies those blobs as binary, so the ordinary staged-diff scan cannot
# read them; a binary diff used to stop the whole scan. A bundle under the
# published evidence directory is instead verified, unpacked, and scanned as a
# tree of staged additions by this same detector set (no duplicated rules), so a
# credential inside a fixture repository is still caught. Every other binary
# diff still fails closed, and a bundle that does not verify, does not unpack,
# or contains anything this scanner cannot inspect fails exactly like a
# hand-staged blob.
function Test-ConformanceBundlePath {
    param([string]$Path)
    return $Path -like 'docs/internal/host-conformance/*/repository.bundle'
}

function Remove-BundleRoot {
    if ($script:bundleRoot -and (Test-Path -LiteralPath $script:bundleRoot)) {
        try { [System.IO.Directory]::Delete($script:bundleRoot, $true) } catch { }
    }
    $script:bundleRoot = $null
}

function Invoke-GitOrStop {
    param([string[]]$GitArguments, [string]$Failure)
    $result = Invoke-GitCapture $GitArguments
    if ($result.ExitCode -ne 0) { Stop-Scan $Failure }
    return $result
}

function Write-StagedDetection {
    param([string]$EscapedPath, [int]$LineNumber, [string]$Content, [bool]$NarrativeAllowed)

    $passwordHit = $false
    foreach ($detector in $detectors) {
        if ($Content -cmatch $detector.Pattern) {
            $script:scanFound = $true
            if ($detector.Category -eq 'password-assignment pattern') { $passwordHit = $true }
            [Console]::Out.WriteLine(('Potential {0} in staged additions: {1}:{2} (matching content suppressed).' -f $detector.Category, $EscapedPath, $LineNumber))
        }
    }
    # Bare assignments with no quotes are just as exfiltrating; bracketed
    # placeholders (e.g. <change-me>) stay silent.
    if ($Content -cmatch 'password\s*[:=]\s*([^\s''""/\\]+)') {
        if ($Matches[1] -notmatch '^[<\[]') {
            $script:scanFound = $true
            $passwordHit = $true
            [Console]::Out.WriteLine(('Potential {0} in staged additions: {1}:{2} (matching content suppressed).' -f 'password-assignment pattern', $EscapedPath, $LineNumber))
        }
    }
    # A line already reported as a password assignment is not also
    # reported as entropy — one leak, one diagnostic.
    if (-not $passwordHit -and $Content -cmatch '(api[_-]?key|secret|token|password)\s*[:=]\s*["'']?([A-Za-z0-9_/+=\.-]+)') {
        $entropyVal = $Matches[2]
        if ($entropyVal.Length -ge 20 -and $entropyVal -notmatch '^[<\[]') {
            $script:scanFound = $true
            [Console]::Out.WriteLine(('Potential {0} in staged additions: {1}:{2} (matching content suppressed).' -f 'high-entropy secret-assignment pattern', $EscapedPath, $LineNumber))
        }
    }
    if (-not $NarrativeAllowed) {
        foreach ($rule in $narrativeRules) {
            if ($Content -cmatch $rule.Regex) {
                $script:narrativeFound = $true
                [Console]::Out.WriteLine(('Narrative surface {0} ({1}) in staged additions: {2}:{3} (relativize the path to a $HOME-relative form, or untrack the file; narrative findings are not a credential detection - policy: workflows/commit.md).' -f $rule.Rule, $rule.Severity, $EscapedPath, $LineNumber))
            }
        }
    }
}

function Write-StagedBundleScan {
    param([string]$Path, [string]$EscapedPath)

    $script:bundleRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('promptkit-bundle-scan-' + [System.Guid]::NewGuid().ToString('N'))
    try { $null = New-Item -ItemType Directory -Path $script:bundleRoot -Force } catch { Stop-Scan 'Staged secret scan could not create its private bundle directory; stop before committing.' }
    $bundleFile = Join-Path $script:bundleRoot 'repository.bundle'
    $blob = Invoke-GitOrStop @('--literal-pathspecs', '-C', $resolvedRoot, 'cat-file', 'blob', (':' + $Path)) 'Staged secret scan could not read a staged conformance bundle; stop before committing.'
    [System.IO.File]::WriteAllBytes($bundleFile, $blob.Bytes)

    # Verify inside an empty repository so the check proves the bundle is
    # self-contained instead of borrowing objects from the scanned checkout.
    $verifyDir = Join-Path $script:bundleRoot 'verify'
    try { $null = New-Item -ItemType Directory -Path $verifyDir -Force } catch { Stop-Scan 'Staged secret scan could not verify a staged conformance bundle; stop before committing.' }
    $null = Invoke-GitOrStop @('init', '-q', '--bare', $verifyDir) 'Staged secret scan could not verify a staged conformance bundle; stop before committing.'
    $null = Invoke-GitOrStop @('-C', $verifyDir, 'bundle', 'verify', $bundleFile) 'Staged secret scan could not verify a staged conformance bundle; stop before committing.'

    $tree = Join-Path $script:bundleRoot 'tree'
    $null = Invoke-GitOrStop @('clone', '-q', '--no-checkout', '--', $bundleFile, $tree) 'Staged secret scan could not unpack a staged conformance bundle; stop before committing.'
    $headProbe = Invoke-GitCapture @('--literal-pathspecs', '-C', $tree, 'rev-parse', '--verify', '--quiet', 'HEAD')
    if ($headProbe.ExitCode -ne 0) {
        $refsResult = Invoke-GitOrStop @('--literal-pathspecs', '-C', $tree, 'for-each-ref', '--format=%(refname)', 'refs/remotes/origin') 'Staged secret scan could not check out a staged conformance bundle; stop before committing.'
        $firstRef = ($utf8.GetString($refsResult.Bytes)).Split([char]10) | Where-Object { $_.Trim() } | Select-Object -First 1
        if (-not $firstRef) { Stop-Scan 'Staged secret scan could not check out a staged conformance bundle; stop before committing.' }
        $null = Invoke-GitOrStop @('--literal-pathspecs', '-C', $tree, 'checkout', '-q', '--detach', $firstRef.Trim()) 'Staged secret scan could not check out a staged conformance bundle; stop before committing.'
    }
    else {
        $null = Invoke-GitOrStop @('--literal-pathspecs', '-C', $tree, 'checkout', '-q', '--detach', 'HEAD') 'Staged secret scan could not check out a staged conformance bundle; stop before committing.'
    }
    # The unpacked tree is copied into a fresh repository with no history, so
    # every file in it is a staged addition and the same added-line detectors
    # inspect it. Copying instead of reusing the clone keeps the fixture's own
    # history out of the scan: that history mirrors an already-reviewed fixture
    # repository.
    $listing = Invoke-GitOrStop @('--literal-pathspecs', '-C', $tree, 'ls-files', '-z') 'Staged secret scan could not list a staged conformance bundle; stop before committing.'
    $innerPaths = @($utf8.GetString($listing.Bytes).Split([char]0, [System.StringSplitOptions]::RemoveEmptyEntries))
    $scanRoot = Join-Path $script:bundleRoot 'scan'
    try { $null = New-Item -ItemType Directory -Path $scanRoot -Force } catch { Stop-Scan 'Staged secret scan could not stage a staged conformance bundle; stop before committing.' }
    foreach ($innerPath in $innerPaths) {
        $destination = Join-Path $scanRoot $innerPath
        $destinationDir = Split-Path -Parent $destination
        try {
            if ($destinationDir -and -not (Test-Path -LiteralPath $destinationDir)) {
                $null = New-Item -ItemType Directory -Path $destinationDir -Force
            }
            [System.IO.File]::Copy((Join-Path $tree $innerPath), $destination, $true)
        }
        catch { Stop-Scan 'Staged secret scan could not stage a staged conformance bundle; stop before committing.' }
    }
    $null = Invoke-GitOrStop @('-C', $scanRoot, 'init', '-q') 'Staged secret scan could not stage a staged conformance bundle; stop before committing.'
    $null = Invoke-GitOrStop @('--literal-pathspecs', '-C', $scanRoot, 'add', '-A', '-f', '.') 'Staged secret scan could not stage a staged conformance bundle; stop before committing.'
    foreach ($innerPath in $innerPaths) {
        $full = Join-Path $scanRoot $innerPath
        $bytes = [System.IO.File]::ReadAllBytes($full)
        # A binary payload inside a conformance bundle (including a nested
        # bundle) cannot be inspected line by line, so it fails closed exactly
        # like a binary staged diff would.
        if ([System.Array]::IndexOf($bytes, [byte]0) -ge 0) {
            Stop-Scan 'Staged secret scan could not inspect a staged conformance bundle; stop before committing.'
        }
        if (Test-ConformanceBundlePath $innerPath) {
            Stop-Scan 'Staged secret scan could not inspect a staged conformance bundle; stop before committing.'
        }
        $innerAllowed = $false
        foreach ($glob in $narrativeAllow) {
            if ($innerPath -like $glob) { $innerAllowed = $true; break }
        }
        $redactedInner = $innerPath
        foreach ($pattern in $pathPatterns) {
            $redactedInner = [System.Text.RegularExpressions.Regex]::Replace($redactedInner, $pattern, 'REDACTED')
        }
        $innerLabel = $EscapedPath + ' (inner path ' + (ConvertTo-Json -Compress -InputObject $redactedInner) + ')'
        $innerText = $utf8.GetString($bytes)
        $innerLines = [System.Text.RegularExpressions.Regex]::Split($innerText, "\r?\n")
        for ($i = 0; $i -lt $innerLines.Length; $i++) {
            Write-StagedDetection -EscapedPath $innerLabel -LineNumber ($i + 1) -Content $innerLines[$i] -NarrativeAllowed $innerAllowed
        }
    }
    Remove-BundleRoot
}

$script:scanFound = $false
$script:narrativeFound = $false
foreach ($path in $stagedPaths) {
    $narrativeAllowed = $false
    foreach ($glob in $narrativeAllow) {
        if ($path -like $glob) { $narrativeAllowed = $true; break }
    }
    $redactedPath = $path
    $pathPatterns = @($detectors.Pattern) + 'password\s*[:=]\s*[^\s/\\]+'
    foreach ($pattern in $pathPatterns) {
        $redactedPath = [System.Text.RegularExpressions.Regex]::Replace($redactedPath, $pattern, "REDACTED")
    }
    $escapedPath = ConvertTo-Json -Compress -InputObject $redactedPath

    if (-not $env:PROMPTKIT_SCAN_BUNDLE_UNPACK -and (Test-ConformanceBundlePath $path)) {
        Write-StagedBundleScan -Path $path -EscapedPath $escapedPath
        continue
    }

    try {
        $diffResult = Invoke-GitCapture @("--literal-pathspecs", "-C", $resolvedRoot, "diff", "--cached", "--no-ext-diff", "--no-textconv", "--unified=0", "--", $path)
        if ($diffResult.ExitCode -ne 0) {
            Stop-Scan "Staged secret scan could not read a staged diff; stop before committing."
        }
        $diffText = [System.Text.Encoding]::UTF8.GetString($diffResult.Bytes)
    }
    catch {
        Stop-Scan "Staged secret scan could not read a staged diff; stop before committing."
    }

    if ($diffText -match '(?m)^(?:Binary files .* differ|GIT binary patch)\r?$') {
        Stop-Scan "Staged secret scan could not inspect a binary diff; stop before committing."
    }

    $inHunk = $false
    $lineNumber = 0
    foreach ($diffLine in ($diffText -split "`n")) {
        if ($diffLine.StartsWith("@@ ")) {
            if ($diffLine -notmatch '^@@ .*\+([0-9]+)(?:,[0-9]+)? @@') {
                Stop-Scan "Staged secret scan failed while parsing a staged diff; stop before committing."
            }
            $lineNumber = [int]$Matches[1]
            $inHunk = $true
            continue
        }
        if (-not $inHunk -or -not $diffLine.StartsWith("+")) {
            continue
        }

        Write-StagedDetection -EscapedPath $escapedPath -LineNumber $lineNumber -Content ($diffLine.Substring(1)) -NarrativeAllowed $narrativeAllowed
        $lineNumber++
    }
}

Remove-BundleRoot
if ($scanFound) { exit 1 }
if ($narrativeFound) { exit 3 }
