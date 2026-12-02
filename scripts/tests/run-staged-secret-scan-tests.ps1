$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent (Split-Path -Parent $scriptDir)
$scanner = Join-Path $repoRoot "scripts\scan-staged-secrets.ps1"
$gitCommand = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $gitCommand) { $gitCommand = Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1 }
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("promptkit-scan-test-" + [guid]::NewGuid().ToString("N"))
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

function Fail([string]$Message) {
    [Console]::Error.WriteLine("FAIL: $Message")
    exit 1
}

function Invoke-GitSetup {
    param([string]$Repository, [string[]]$Arguments)
    $gitOutput = & $script:gitCommand.Source -C $Repository @Arguments 2>&1
    $gitExitCode = $LASTEXITCODE
    if ($gitExitCode -ne 0) {
        $safeOutput = ($gitOutput | ForEach-Object { "$_" }) -join " "
        $safeOutput = $safeOutput.Replace($tempRoot, "<fixture-root>").Replace($Repository, "<fixture>")
        $safeOutput = $safeOutput -replace '(?i)\b[A-Z]:\\[^\s''"]+', '<path>'
        $safeOutput = $safeOutput -replace 'AKIA[0-9A-Z]{16}', 'REDACTED'
        $safeOutput = $safeOutput -replace 'ghp_[A-Za-z0-9]{36}', 'REDACTED'
        $safeOutput = $safeOutput -replace 'github_pat_[A-Za-z0-9_]{82}', 'REDACTED'
        $safeOutput = $safeOutput -replace 'sk_live_[A-Za-z0-9]{24}', 'REDACTED'
        $safeOutput = $safeOutput -replace '(?i)password=[^ ]+', 'password=REDACTED'
        if ([string]::IsNullOrWhiteSpace($safeOutput)) { $safeOutput = "no diagnostic output" }
        if ($safeOutput.Length -gt 400) { $safeOutput = $safeOutput.Substring(0, 400) }
        $exitLabel = if ($null -eq $gitExitCode) { "unknown" } else { $gitExitCode }
        Fail ("Git fixture setup failed for operation '{0}' (exit {1}): {2}" -f $Arguments[0], $exitLabel, $safeOutput)
    }
}

function Invoke-ScannerProcess {
    param([string]$Root, [string]$ScannerPath)
    if (-not $ScannerPath) { $ScannerPath = $script:scanner }
    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $pwshCommand = Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $pwshCommand) { $pwshCommand = Get-Command pwsh.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1 }
    $startInfo.FileName = $pwshCommand.Source
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    foreach ($argument in @("-NoProfile", "-File", $ScannerPath, "-Root", $Root)) {
        $null = $startInfo.ArgumentList.Add($argument)
    }
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) { Fail "Could not start scanner process." }
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $errorTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        return [pscustomobject]@{
            ExitCode = $process.ExitCode
            Output = $outputTask.GetAwaiter().GetResult()
            ErrorText = $errorTask.GetAwaiter().GetResult()
        }
    }
    finally { $process.Dispose() }
}

try {
    $positive = Join-Path $tempRoot "positive"
    $clean = Join-Path $tempRoot "clean"
    $unscannable = Join-Path $tempRoot "unscannable"
    $null = New-Item -ItemType Directory -Path $tempRoot -Force
    $null = New-Item -ItemType Directory -Path $positive -Force
    $null = New-Item -ItemType Directory -Path $clean -Force
    $null = New-Item -ItemType Directory -Path $unscannable -Force

    foreach ($repository in @($positive, $clean, $unscannable)) {
        Invoke-GitSetup $repository @("init", "-q")
        Invoke-GitSetup $repository @("config", "user.name", "PromptKit scanner fixture")
        Invoke-GitSetup $repository @("config", "user.email", "scanner-fixture@example.invalid")
    }

    [System.IO.File]::WriteAllText((Join-Path $unscannable ".gitattributes"), "opaque.fixture -diff`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $unscannable "opaque.fixture"), "ordinary staged baseline`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $unscannable "embedded-null.fixture"), "ordinary staged baseline`n", $utf8NoBom)
    Invoke-GitSetup $unscannable @("add", "--", ".gitattributes", "opaque.fixture", "embedded-null.fixture")
    Invoke-GitSetup $unscannable @("commit", "-q", "-m", "baseline")

    [System.IO.File]::WriteAllLines((Join-Path $positive "context.txt"), @("one", "two", "three", "four", "five", "six", "seven"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive "masked.fixture"), "ordinary staged baseline`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive ".gitattributes"), "masked.fixture diff=mask`n", $utf8NoBom)
    Invoke-GitSetup $positive @("add", "--", "context.txt")
    Invoke-GitSetup $positive @("add", "--", "masked.fixture", ".gitattributes")
    Invoke-GitSetup $positive @("commit", "-q", "-m", "baseline")
    Invoke-GitSetup $positive @("config", "diff.mask.textconv", "printf masked-content")

    $privateMarker = '-----BEGIN RSA' + ' PRIVATE KEY-----'
    $awsKey = 'AKIA' + ('0' * 16)
    $invalid = Join-Path $tempRoot ("not-a-repository-" + $awsKey)
    $classicToken = 'gh' + 'p_' + ('0' * 36)
    $fineToken = 'github' + '_pat_' + ('0' * 82)
    $stripeKey = 'sk' + '_live_' + ('0' * 24)
    $jwt = 'eyJ' + 'abcdefghij.' + 'klmnopqrst.' + 'uvwxyzABCD'
    $passwordName = 'pass' + 'word'
    $passwordAssignment = $passwordName + '="synthetic-value-only"'
    $awsKeyOnLaterLine = 'AKIA' + ('1' * 16)
    $openaiProjectToken = 'sk' + '-proj-' + ('0' * 44)
    $anthropicToken = 'sk' + '-ant-' + ('0' * 50)
    $npmToken = 'npm' + '_' + ('0' * 36)
    $stripeTestKey = 'sk' + '_test_' + ('0' * 24)
    $stripeRestrictedKey = 'rk' + '_live_' + ('0' * 24)
    $openaiClassicKey = 'sk' + '-' + ('0' * 48)
    $belowThresholdClassic = 'sk' + '-' + ('0' * 47)
    [System.IO.File]::WriteAllLines((Join-Path $positive "context.txt"), @("one", "two", "three", "four", $awsKeyOnLaterLine, "six", "seven"), $utf8NoBom)
    $ordinaryLines = @($privateMarker, $awsKey, $classicToken, $fineToken, $stripeKey, $jwt, $passwordAssignment, $openaiProjectToken, $anthropicToken, $npmToken, $stripeTestKey, $stripeRestrictedKey, $openaiClassicKey)
    [System.IO.File]::WriteAllLines((Join-Path $positive "ordinary.txt"), $ordinaryLines, $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive "path[credential].txt"), ($classicToken + "`n"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive ("credential-" + $classicToken + ".txt")), ($classicToken + "`n"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive "credential-password=synthetic-value.txt"), ($classicToken + "`n"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive ("npmcred-" + $npmToken + ".txt")), ($npmToken + "`n"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $positive "masked.fixture"), ($awsKey + "`n"), $utf8NoBom)
    Invoke-GitSetup $positive @("add", "--", ".")

    [System.IO.File]::WriteAllText((Join-Path $unscannable "opaque.fixture"), ($awsKey + "`n"), $utf8NoBom)
    $nulBytes = [System.Text.Encoding]::UTF8.GetBytes("prefix`0" + $awsKey + "`n")
    [System.IO.File]::WriteAllBytes((Join-Path $unscannable "embedded-null.fixture"), $nulBytes)
    Invoke-GitSetup $unscannable @("add", "--", "opaque.fixture", "embedded-null.fixture")
    foreach ($path in @("opaque.fixture", "embedded-null.fixture")) {
        $binaryDiff = & $script:gitCommand.Source -C $unscannable diff --cached --no-ext-diff --no-textconv --unified=0 -- $path 2>$null
        if ($LASTEXITCODE -ne 0 -or ($binaryDiff -join "`n") -notmatch '(?m)^Binary files .* differ$') {
            Fail "Binary-diff regression fixture did not produce Git binary output for $path."
        }
    }

    $maskedDiff = & $script:gitCommand.Source -C $positive diff --cached --no-ext-diff --unified=0 -- masked.fixture 2>$null
    if ($LASTEXITCODE -ne 0) { Fail "Textconv regression fixture could not read the staged diff." }
    if (($maskedDiff -join "`n").Contains($awsKey)) { Fail "Textconv regression fixture did not hide the staged addition." }

    $supportsNewlinePath = [System.IO.Path]::GetInvalidFileNameChars() -notcontains [char]10
    if ($supportsNewlinePath) {
        $newlinePath = "staged`ncredential.txt"
        $newlineBlobFile = Join-Path $tempRoot "newline-blob.txt"
        [System.IO.File]::WriteAllText($newlineBlobFile, ($classicToken + "`n"), $utf8NoBom)
        $newlineBlobId = & $script:gitCommand.Source -C $positive hash-object -w -- $newlineBlobFile 2>$null
        if ($LASTEXITCODE -ne 0) { Fail "Could not prepare the NUL-delimited newline-path fixture." }
        $newlineBlobId = ($newlineBlobId | Out-String).Trim()
        Invoke-GitSetup $positive @("update-index", "--add", "--cacheinfo", "100644,$newlineBlobId,$newlinePath")
    }

    [System.IO.File]::WriteAllText((Join-Path $clean "README.md"), "ordinary staged content`n", $utf8NoBom)
    $cleanExamples = @(
        $belowThresholdClassic,
        'Set your OpenAI project key to sk-proj-<your-key> in the dashboard.',
        'Anthropic keys look like sk-ant-api03-short in the docs.',
        'sk-proj-test', 'sk-ant-short', 'npm_ci', 'sk_test_abc', 'rk_live_abc', 'sk-short',
        'task-sk-follow-up risk-management-report disk-space-summary npm_install'
    )
    [System.IO.File]::WriteAllLines((Join-Path $clean "examples.md"), $cleanExamples, $utf8NoBom)
    Invoke-GitSetup $clean @("add", "--", "README.md", "examples.md")

    $positiveResult = Invoke-ScannerProcess $positive
    if ($positiveResult.ExitCode -ne 1) { Fail "Scanner should return 1 when supported patterns are found." }
    foreach ($category in @(
        "private-key marker",
        "AWS access-key pattern",
        "GitHub token pattern",
        "GitHub fine-grained token pattern",
        "Stripe live-key pattern",
        "JWT-like token pattern",
        "OpenAI project-token pattern",
        "Anthropic API-key pattern",
        "npm access-token pattern",
        "Stripe test-key pattern",
        "Stripe restricted-key pattern",
        "OpenAI classic-key pattern",
        "password-assignment pattern"
    )) {
        if (-not $positiveResult.Output.Contains($category)) { Fail "Scanner missed the $category detector." }
    }
    $expectedGitHubTokenCount = if ($supportsNewlinePath) { 5 } else { 4 }
    if (($positiveResult.Output -split "GitHub token pattern").Count - 1 -ne $expectedGitHubTokenCount) { Fail "Scanner missed a tricky-path positive control." }
    if (-not $positiveResult.Output.Contains('"path[credential].txt":1')) { Fail "Scanner did not report the literal bracket path." }
    if ($supportsNewlinePath -and -not $positiveResult.Output.Contains('"staged\ncredential.txt":1')) { Fail "Scanner did not preserve the NUL-delimited newline path." }
    if (-not $positiveResult.Output.Contains('credential-REDACTED.txt":1')) { Fail "Scanner exposed a credential-shaped filename instead of redacting it." }
    if (-not $positiveResult.Output.Contains('credential-REDACTED":1') -or $positiveResult.Output.Contains("synthetic-value")) { Fail "Scanner exposed a password-shaped value in a staged filename." }
    if (-not $positiveResult.Output.Contains('npmcred-REDACTED.txt":1') -or $positiveResult.Output.Contains($npmToken)) { Fail "Scanner did not redact an extended-family token in a staged filename." }
    foreach ($lineNumber in 1..13) {
        if (-not $positiveResult.Output.Contains("ordinary.txt`":$lineNumber")) { Fail "Scanner reported an incorrect ordinary.txt line number." }
    }
    if (-not $positiveResult.Output.Contains('context.txt":5')) { Fail "Scanner reported an incorrect line number for a modified file." }
    if (-not $positiveResult.Output.Contains('masked.fixture":1')) { Fail "Scanner let Git textconv hide a staged credential." }
    $expectedDetectionCount = if ($supportsNewlinePath) { 20 } else { 19 }
    if (($positiveResult.Output -split "`n" | Where-Object { $_ -like "Potential *" }).Count -ne $expectedDetectionCount) {
        Fail "Scanner returned an unexpected detection count."
    }
    $secretValues = @($ordinaryLines) + @($awsKeyOnLaterLine)
    foreach ($secretValue in $secretValues) {
        if ($positiveResult.Output.Contains($secretValue)) { Fail "Scanner leaked a matching value." }
    }

    $cleanResult = Invoke-ScannerProcess $clean
    if ($cleanResult.ExitCode -ne 0 -or $cleanResult.Output.Length -ne 0) { Fail "Clean staged content should pass without output." }

    $negative = Join-Path $tempRoot "negative"
    New-Item -ItemType Directory -Path $negative -Force | Out-Null
    Invoke-GitSetup $negative @("init", "-q")
    Invoke-GitSetup $negative @("config", "user.name", "PromptKit scanner fixture")
    Invoke-GitSetup $negative @("config", "user.email", "scanner-fixture@example.invalid")
    [System.IO.File]::WriteAllText((Join-Path $negative "todelete.txt"), ($openaiClassicKey + "`n"), $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $negative "keep.txt"), "ordinary baseline`n", $utf8NoBom)
    Invoke-GitSetup $negative @("add", "--", "todelete.txt", "keep.txt")
    Invoke-GitSetup $negative @("commit", "-q", "-m", "baseline")
    [System.IO.File]::WriteAllText((Join-Path $negative "notes.md"), "harmless documentation text`n", $utf8NoBom)
    Invoke-GitSetup $negative @("add", "--", "notes.md")
    [System.IO.File]::WriteAllText((Join-Path $negative "unstaged.txt"), ($openaiProjectToken + "`n"), $utf8NoBom)
    Invoke-GitSetup $negative @("rm", "-q", "todelete.txt")
    $negativeResult = Invoke-ScannerProcess $negative
    if ($negativeResult.ExitCode -ne 0 -or $negativeResult.Output.Length -ne 0) {
        Fail "Unstaged and removed-only credential content should be ignored."
    }

    $invalidResult = Invoke-ScannerProcess $invalid
    if ($invalidResult.ExitCode -ne 2) { Fail "Scanner should fail closed when the repository cannot be scanned." }
    if (-not $invalidResult.ErrorText.Contains("stop before committing")) { Fail "Scanner did not explain that incomplete scans must stop." }

    if ($invalidResult.ErrorText.Contains($awsKey) -or $invalidResult.Output.Contains($awsKey)) {
        Fail "Scanner exposed a raw Git diagnostic for the credential-shaped repository path."
    }

    foreach ($path in @("opaque.fixture", "embedded-null.fixture")) {
        Invoke-GitSetup $unscannable @("reset", "-q", "HEAD", "--", "opaque.fixture", "embedded-null.fixture")
        Invoke-GitSetup $unscannable @("add", "--", $path)
        $unscannableResult = Invoke-ScannerProcess $unscannable
        if ($unscannableResult.ExitCode -ne 2) { Fail "Scanner should fail closed when Git classifies staged $path as binary." }
        if (-not $unscannableResult.ErrorText.Contains("could not inspect a binary diff") -or $unscannableResult.ErrorText.Contains($awsKey)) {
            Fail "Scanner did not fail closed without exposing binary staged content from $path."
        }
    }

    # --- Narrative-Surface Staged Scan Tests ---
    $slash = [string][char]47
    $backslash = [string][char]92
    $narrativePosix = $slash + "home" + $slash + "narrative-fixture" + $slash + "project"
    $narrativeMacos = $slash + "Users" + $slash + "narrative-fixture" + $slash + "project"
    $narrativeWindows = "C:" + $backslash + "Users" + $backslash + "narrative-fixture"
    $roadmapMarker = "internal" + [char]32 + "roadmap"

    $narrativeRepo = Join-Path $tempRoot "narrative"
    New-Item -ItemType Directory -Path $narrativeRepo -Force | Out-Null
    Invoke-GitSetup $narrativeRepo @("init", "-q")
    Invoke-GitSetup $narrativeRepo @("config", "user.name", "PromptKit narrative fixture")
    Invoke-GitSetup $narrativeRepo @("config", "user.email", "narrative-fixture@example.invalid")
    [System.IO.File]::WriteAllText((Join-Path $narrativeRepo "notes.md"), "ordinary baseline notes`n", $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "notes.md")
    Invoke-GitSetup $narrativeRepo @("commit", "-q", "-m", "baseline")

    # Scenario 1: clean staged content passes silently.
    [System.IO.File]::WriteAllText((Join-Path $narrativeRepo "clean.md"), "ordinary staged notes`n", $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "clean.md")
    $narrativeResult = Invoke-ScannerProcess $narrativeRepo
    if ($narrativeResult.ExitCode -ne 0 -or $narrativeResult.Output.Length -ne 0) { Fail "A clean staged tree should pass with no narrative output." }
    Invoke-GitSetup $narrativeRepo @("reset", "-q", "HEAD", "--", "clean.md")

    # Scenario 2: absolute local path and roadmap markers exit 3 with remediation.
    $narrativeContent = @("home path: $narrativePosix", "mac path: $narrativeMacos", "win path: $narrativeWindows", "plan: $roadmapMarker") -join "`n"
    [System.IO.File]::WriteAllText((Join-Path $narrativeRepo "notes.md"), ($narrativeContent + "`n"), $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "notes.md")
    $narrativeResult = Invoke-ScannerProcess $narrativeRepo
    if ($narrativeResult.ExitCode -ne 3) { Fail "A narrative finding should exit 3, got $($narrativeResult.ExitCode)." }
    foreach ($rule in @("HOME_ABSOLUTE_PATH", "MACOS_USERS_PATH", "WINDOWS_USERS_PATH", "INTERNAL_ROADMAP")) {
        if (-not $narrativeResult.Output.Contains("Narrative surface $rule")) { Fail "Narrative scan missed the $rule detector." }
    }
    if (-not ($narrativeResult.Output.Contains("notes.md`":1") -and $narrativeResult.Output.Contains("notes.md`":4"))) {
        Fail "Narrative scan reported an incorrect file:line."
    }
    if (-not $narrativeResult.Output.Contains("relativize")) { Fail "Narrative finding omitted the remediation guidance." }
    if (-not $narrativeResult.Output.Contains("not a credential")) { Fail "Narrative finding did not state it is not a credential." }
    if ($narrativeResult.Output.Contains($narrativePosix)) { Fail "Narrative scan leaked the matching absolute path." }

    # Scenario 3: an allowlisted staged path does not fire.
    Invoke-GitSetup $narrativeRepo @("reset", "-q", "HEAD", "--", "notes.md")
    Invoke-GitSetup $narrativeRepo @("checkout", "-q", "--", "notes.md")
    $reviewDir = Join-Path $narrativeRepo "docs/reviews"
    New-Item -ItemType Directory -Path $reviewDir -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $reviewDir "2026-10-02-pr495-review.md"), ("source $narrativePosix`n"), $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "docs/reviews/2026-10-02-pr495-review.md")
    $narrativeResult = Invoke-ScannerProcess $narrativeRepo
    if ($narrativeResult.ExitCode -ne 0 -or $narrativeResult.Output.Length -ne 0) { Fail "An allowlisted staged path should not raise a narrative finding." }

    # Scenario 6: pre-existing absolute paths outside the staged diff are not re-flagged.
    Invoke-GitSetup $narrativeRepo @("reset", "-q", "HEAD", "--", "docs")
    Remove-Item -LiteralPath (Join-Path $narrativeRepo "docs") -Recurse -Force
    [System.IO.File]::WriteAllText((Join-Path $narrativeRepo "history.md"), ("preexisting $narrativePosix`nsecond line`n"), $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "history.md")
    Invoke-GitSetup $narrativeRepo @("commit", "-q", "-m", "record narrative")
    [System.IO.File]::WriteAllText((Join-Path $narrativeRepo "history.md"), ("preexisting $narrativePosix`nsecond line edited`n"), $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "history.md")
    $narrativeResult = Invoke-ScannerProcess $narrativeRepo
    if ($narrativeResult.ExitCode -ne 0 -or $narrativeResult.Output.Length -ne 0) {
        Fail "An untouched pre-existing absolute path must not be re-flagged by a later edit."
    }

    # Scenario 4: secrets keep precedence at exit 1 when a narrative finding co-occurs.
    Invoke-GitSetup $narrativeRepo @("reset", "-q", "HEAD", "--", "history.md")
    Invoke-GitSetup $narrativeRepo @("checkout", "-q", "--", "history.md")
    $mixedSecret = "AKIA" + ("0" * 16)
    [System.IO.File]::WriteAllText((Join-Path $narrativeRepo "mixed.md"), ("leak $narrativePosix`nkey $mixedSecret`n"), $utf8NoBom)
    Invoke-GitSetup $narrativeRepo @("add", "--", "mixed.md")
    $narrativeResult = Invoke-ScannerProcess $narrativeRepo
    if ($narrativeResult.ExitCode -ne 1) { Fail "A secret must keep precedence at exit 1 over a narrative finding." }
    if (-not ($narrativeResult.Output.Contains("Narrative surface") -and $narrativeResult.Output.Contains("AWS access-key pattern"))) {
        Fail "A co-occurring secret and narrative finding should both be reported."
    }

    # Scenario 5: a missing shipped or overridden rules file is fail-closed at exit 2.
    $previousRulesExtra = $env:PROMPTKIT_NARRATIVE_RULES_EXTRA
    try {
        $env:PROMPTKIT_NARRATIVE_RULES_EXTRA = (Join-Path $tempRoot "absent-rules.txt")
        $narrativeResult = Invoke-ScannerProcess $narrativeRepo
        if ($narrativeResult.ExitCode -ne 2) { Fail "A missing narrative rules extension should fail closed at exit 2." }
        if (-not $narrativeResult.ErrorText.Contains("narrative-surface rules extension")) {
            Fail "The missing-extension failure did not name the unreadable rules file."
        }
    } finally {
        $env:PROMPTKIT_NARRATIVE_RULES_EXTRA = $previousRulesExtra
    }

    $isolated = Join-Path $tempRoot "isolated-scripts"
    New-Item -ItemType Directory -Path $isolated -Force | Out-Null
    Copy-Item -LiteralPath $scanner -Destination (Join-Path $isolated "scan-staged-secrets.ps1")
    $narrativeResult = Invoke-ScannerProcess $narrativeRepo (Join-Path $isolated "scan-staged-secrets.ps1")
    if ($narrativeResult.ExitCode -ne 2) { Fail "A scanner without its shipped rules files should fail closed at exit 2." }

    # Scenario 5b: malformed rules or allowlist rows fail closed, never silently narrow coverage.
    $malformedRules = Join-Path $tempRoot "malformed-rules.txt"
    [System.IO.File]::WriteAllText($malformedRules, "MALFORMED NO PIPES`n", $utf8NoBom)
    try {
        $env:PROMPTKIT_NARRATIVE_RULES_EXTRA = $malformedRules
        $narrativeResult = Invoke-ScannerProcess $narrativeRepo
        if ($narrativeResult.ExitCode -ne 2) { Fail "A malformed extra rules row should fail closed at exit 2." }
        if (-not $narrativeResult.ErrorText.Contains("malformed narrative-surface rules row")) { Fail "The malformed-rule failure did not name the row violation." }
    } finally {
        $env:PROMPTKIT_NARRATIVE_RULES_EXTRA = $previousRulesExtra
    }

    $pipedRules = Join-Path $tempRoot "piped-rules.txt"
    [System.IO.File]::WriteAllText($pipedRules, "HOSTNAME|foo|bar|high`n", $utf8NoBom)
    try {
        $env:PROMPTKIT_NARRATIVE_RULES_EXTRA = $pipedRules
        $narrativeResult = Invoke-ScannerProcess $narrativeRepo
        if ($narrativeResult.ExitCode -ne 2) { Fail "A rules row whose regex contains a pipe should fail closed at exit 2." }
    } finally {
        $env:PROMPTKIT_NARRATIVE_RULES_EXTRA = $previousRulesExtra
    }

    $malformedPaths = Join-Path $tempRoot "malformed-paths.txt"
    [System.IO.File]::WriteAllText($malformedPaths, "docs/**`n", $utf8NoBom)
    $previousPathsExtra = $env:PROMPTKIT_NARRATIVE_PATHS_EXTRA
    try {
        $env:PROMPTKIT_NARRATIVE_PATHS_EXTRA = $malformedPaths
        $narrativeResult = Invoke-ScannerProcess $narrativeRepo
        if ($narrativeResult.ExitCode -ne 2) { Fail "A malformed extra allowlist row should fail closed at exit 2." }
        if (-not $narrativeResult.ErrorText.Contains("malformed narrative-surface allowlist row")) { Fail "The malformed-allowlist failure did not name the row violation." }
    } finally {
        $env:PROMPTKIT_NARRATIVE_PATHS_EXTRA = $previousPathsExtra
    }

    # --- Probe Purge & Credential Filename Gate Tests ---
    $hygieneRepo = Join-Path $tempRoot "hygiene_repo"
    New-Item -ItemType Directory -Path $hygieneRepo -Force | Out-Null
    & git -C $hygieneRepo init -q
    & git -C $hygieneRepo config user.name "PromptKit hygiene fixture"
    & git -C $hygieneRepo config user.email "hygiene-fixture@example.invalid"

    # Baseline commit with an existing debug statement and a secret
    [System.IO.File]::WriteAllText((Join-Path $hygieneRepo "app.js"), "console.log(`"DEBUG: existing_secret_token=abcd1234efgh`");`n", $utf8NoBom)
    & git -C $hygieneRepo add app.js
    & git -C $hygieneRepo commit -q -m "initial commit with debug"

    # Case 1: Removing the debug statement (deleted line only)
    [System.IO.File]::WriteAllText((Join-Path $hygieneRepo "app.js"), "console.log(`"clean app`");`n", $utf8NoBom)
    & git -C $hygieneRepo add app.js

    $diffOutput = & git -C $hygieneRepo diff --cached -U0 --no-ext-diff --no-textconv
    $addedProbe = @($diffOutput | Where-Object { $_ -match '^\+[^+]' -and $_ -match '\[DEBUG-|console\.log\("DEBUG|dbg!\(' })
    if ($addedProbe.Count -ne 0) {
        Fail "Deleting a debug probe must not trigger probe addition detection."
    }

    # Case 2: Adding a new debug statement
    [System.IO.File]::AppendAllText((Join-Path $hygieneRepo "app.js"), "console.log(`"DEBUG: new probe`");`n", $utf8NoBom)
    & git -C $hygieneRepo add app.js

    $diffOutput = & git -C $hygieneRepo diff --cached -U0 --no-ext-diff --no-textconv
    $inHunk = $false
    $addedProbe = @($diffOutput | Where-Object {
        if ($_ -match '^@@ ') { $inHunk = $true; return $false }
        if ($inHunk -and $_ -match '^\+' -and $_.Substring(1) -match '\[DEBUG-|console\.log\("DEBUG|dbg!\(') { return $true }
        return $false
    })
    if ($addedProbe.Count -eq 0) {
        Fail "Adding a debug probe must be detected in added lines."
    }

    # Case 3: Adding a debug probe with leading plus (e.g. ++counter)
    [System.IO.File]::WriteAllText((Join-Path $hygieneRepo "app.js"), "++counter; console.log(`"DEBUG: leading plus`");`n", $utf8NoBom)
    & git -C $hygieneRepo add app.js

    $diffOutput = & git -C $hygieneRepo diff --cached -U0 --no-ext-diff --no-textconv
    $inHunk = $false
    $addedProbe = @($diffOutput | Where-Object {
        if ($_ -match '^@@ ') { $inHunk = $true; return $false }
        if ($inHunk -and $_ -match '^\+' -and $_.Substring(1) -match '\[DEBUG-|console\.log\("DEBUG|dbg!\(') { return $true }
        return $false
    })
    if ($addedProbe.Count -eq 0) {
        Fail "Adding a leading-plus debug probe must be detected in added lines."
    }

    # Case 4: Credential filename gate exact template exclusions and quoted paths with spaces
    $hygieneSubdir = Join-Path $hygieneRepo "subdir"
    New-Item -ItemType Directory -Path $hygieneSubdir -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env.example") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneSubdir ".env.template") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env.sample") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env.dist") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env.test") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env.example.production") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneSubdir ".env.sample-secret") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo "id_rsa") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo "cert.pem") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo ".env.local backup") -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $hygieneRepo "private key.pem") -Force | Out-Null

    $statusOutput = & git -C $hygieneRepo status --porcelain -z -uall
    # Split by NUL byte
    $rawEntries = $statusOutput -split "`0"
    $flagged = @()
    foreach ($entry in $rawEntries) {
        if ([string]::IsNullOrWhiteSpace($entry)) { continue }
        $path = $entry -replace '^[MADRCU?! ][MADRCU?! ] ', ''
        $filename = [System.IO.Path]::GetFileName($path)
        if ($filename -match '(\.pem|\.key)$|id_rsa|credentials\.json|^\.env') {
            if ($filename -notmatch '^\.env\.(example|template|sample|dist)$') {
                $flagged += $path
            }
        }
    }

    if (-not ($flagged -contains ".env.test")) { Fail ".env.test was not flagged" }
    if (-not ($flagged -contains ".env.example.production")) { Fail ".env.example.production was not flagged" }
    if (-not ($flagged -contains "subdir/.env.sample-secret")) { Fail "subdir/.env.sample-secret was not flagged" }
    if (-not ($flagged -contains ".env.local backup")) { Fail ".env.local backup was not flagged" }
    if (-not ($flagged -contains "private key.pem")) { Fail "private key.pem was not flagged" }
    if (-not ($flagged -contains "id_rsa")) { Fail "id_rsa was not flagged" }
    if (-not ($flagged -contains "cert.pem")) { Fail "cert.pem was not flagged" }
    if (-not ($flagged -contains ".env")) { Fail ".env was not flagged" }

    if ($flagged -contains ".env.example") { Fail ".env.example should be exempted" }
    if ($flagged -contains "subdir/.env.template") { Fail "subdir/.env.template should be exempted" }
    if ($flagged -contains ".env.sample") { Fail ".env.sample should be exempted" }
    if ($flagged -contains ".env.dist") { Fail ".env.dist should be exempted" }

    # Bundle fixtures: a published conformance capture carries its seeded fixture
    # as a git bundle, which Git classifies as binary. A bundle under
    # docs/internal/host-conformance/ is verified, unpacked, and scanned as
    # staged additions; every other binary diff still fails closed.
    function New-BundleRepository {
        param([string]$Repository, [string]$BundleDirectory, [string]$Seed)
        $target = Join-Path $Repository $BundleDirectory
        $null = New-Item -ItemType Directory -Path $target -Force
        Invoke-GitSetup $Repository @("init", "-q")
        Invoke-GitSetup $Repository @("config", "user.name", "PromptKit scanner fixture")
        Invoke-GitSetup $Repository @("config", "user.email", "scanner-fixture@example.invalid")
        $bundlePath = Join-Path $target "repository.bundle"
        Invoke-GitSetup $Seed @("bundle", "create", $bundlePath, "--all")
        Invoke-GitSetup $Repository @("add", "--", ($BundleDirectory + "/repository.bundle"))
    }

    $bundleSeed = Join-Path $tempRoot "bundle-seed"
    $null = New-Item -ItemType Directory -Path $bundleSeed -Force
    Invoke-GitSetup $bundleSeed @("init", "-q")
    Invoke-GitSetup $bundleSeed @("config", "user.name", "PromptKit scanner fixture")
    Invoke-GitSetup $bundleSeed @("config", "user.email", "scanner-fixture@example.invalid")
    [System.IO.File]::WriteAllText((Join-Path $bundleSeed "README.md"), "fixture readme" + [Environment]::NewLine, $utf8NoBom)
    Invoke-GitSetup $bundleSeed @("add", "--", "README.md")
    Invoke-GitSetup $bundleSeed @("commit", "-q", "-m", "baseline")

    $bundleClean = Join-Path $tempRoot "bundle-clean"
    New-BundleRepository $bundleClean "docs/internal/host-conformance/clean" $bundleSeed
    $bundleCleanResult = Invoke-ScannerProcess $bundleClean
    if ($bundleCleanResult.ExitCode -ne 0) { Fail "A clean conformance bundle must scan clean, got exit $($bundleCleanResult.ExitCode)." }
    if ($bundleCleanResult.Output -match 'Potential ') { Fail "A clean conformance bundle produced a false positive." }

    $bundleSecretSeed = Join-Path $tempRoot "bundle-secret-seed"
    $null = New-Item -ItemType Directory -Path $bundleSecretSeed -Force
    Invoke-GitSetup $bundleSecretSeed @("init", "-q")
    Invoke-GitSetup $bundleSecretSeed @("config", "user.name", "PromptKit scanner fixture")
    Invoke-GitSetup $bundleSecretSeed @("config", "user.email", "scanner-fixture@example.invalid")
    [System.IO.File]::WriteAllText((Join-Path $bundleSecretSeed "secret.txt"), "token = " + $awsKey + [Environment]::NewLine, $utf8NoBom)
    Invoke-GitSetup $bundleSecretSeed @("add", "--", "secret.txt")
    Invoke-GitSetup $bundleSecretSeed @("commit", "-q", "-m", "baseline")

    $bundleSecret = Join-Path $tempRoot "bundle-secret"
    New-BundleRepository $bundleSecret "docs/internal/host-conformance/secret" $bundleSecretSeed
    $bundleSecretResult = Invoke-ScannerProcess $bundleSecret
    if ($bundleSecretResult.ExitCode -ne 1) { Fail "A secret-bearing conformance bundle must be detected, got exit $($bundleSecretResult.ExitCode)." }
    if (-not $bundleSecretResult.Output.Contains("AWS access-key pattern")) { Fail "A secret-bearing conformance bundle did not report the AWS access-key pattern." }
    if (-not $bundleSecretResult.Output.Contains("inner path")) { Fail "A secret-bearing conformance bundle did not name the bundled path." }
    if ($bundleSecretResult.Output.Contains($awsKey)) { Fail "A secret-bearing conformance bundle leaked the matched content." }

    $bundleCorrupt = Join-Path $tempRoot "bundle-corrupt"
    $null = New-Item -ItemType Directory -Path (Join-Path $bundleCorrupt "docs/internal/host-conformance/corrupt") -Force
    Invoke-GitSetup $bundleCorrupt @("init", "-q")
    Invoke-GitSetup $bundleCorrupt @("config", "user.name", "PromptKit scanner fixture")
    Invoke-GitSetup $bundleCorrupt @("config", "user.email", "scanner-fixture@example.invalid")
    [System.IO.File]::WriteAllText((Join-Path $bundleCorrupt "docs/internal/host-conformance/corrupt/repository.bundle"), "not a git bundle" + [Environment]::NewLine, $utf8NoBom)
    Invoke-GitSetup $bundleCorrupt @("add", "--", "docs/internal/host-conformance/corrupt/repository.bundle")
    $bundleCorruptResult = Invoke-ScannerProcess $bundleCorrupt
    if ($bundleCorruptResult.ExitCode -ne 2) { Fail "A corrupt conformance bundle must fail closed, got exit $($bundleCorruptResult.ExitCode)." }
    if (-not $bundleCorruptResult.ErrorText.Contains("could not verify a staged conformance bundle")) { Fail "A corrupt conformance bundle did not fail closed with a verification diagnostic." }

    $bundleOutside = Join-Path $tempRoot "bundle-outside"
    New-BundleRepository $bundleOutside "assets" $bundleSeed
    $bundleOutsideResult = Invoke-ScannerProcess $bundleOutside
    if ($bundleOutsideResult.ExitCode -ne 2) { Fail "A bundle outside the published evidence directory must fail closed, got exit $($bundleOutsideResult.ExitCode)." }
    if (-not $bundleOutsideResult.ErrorText.Contains("could not inspect a binary diff")) { Fail "A bundle outside the published evidence directory did not fail closed as a binary diff." }

    $bundleNestedSeed = Join-Path $tempRoot "bundle-nested-seed"
    $null = New-Item -ItemType Directory -Path (Join-Path $bundleNestedSeed "docs/internal/host-conformance/inner") -Force
    Invoke-GitSetup $bundleNestedSeed @("init", "-q")
    Invoke-GitSetup $bundleNestedSeed @("config", "user.name", "PromptKit scanner fixture")
    Invoke-GitSetup $bundleNestedSeed @("config", "user.email", "scanner-fixture@example.invalid")
    Invoke-GitSetup $bundleSeed @("bundle", "create", (Join-Path $bundleNestedSeed "docs/internal/host-conformance/inner/repository.bundle"), "--all")
    Invoke-GitSetup $bundleNestedSeed @("add", "--", "docs/internal/host-conformance/inner/repository.bundle")
    Invoke-GitSetup $bundleNestedSeed @("commit", "-q", "-m", "baseline")

    $bundleNested = Join-Path $tempRoot "bundle-nested"
    New-BundleRepository $bundleNested "docs/internal/host-conformance/nested" $bundleNestedSeed
    $bundleNestedResult = Invoke-ScannerProcess $bundleNested
    if ($bundleNestedResult.ExitCode -ne 2) { Fail "A bundle nested inside a conformance bundle must fail closed, got exit $($bundleNestedResult.ExitCode)." }
    if (-not $bundleNestedResult.ErrorText.Contains("could not inspect a staged conformance bundle")) { Fail "A nested conformance bundle did not fail closed with an inspection diagnostic." }

    Write-Host "PASS: conformance bundle scanning verified clean, secret-bearing, corrupt, out-of-scope and nested bundles."
    Write-Host "PASS: PowerShell scanner detected twenty redacted matches, ignored textconv, handled NUL-delimited/tricky paths and line numbers, passed clean and unstaged/removed-only input, and failed closed on scan errors and binary-classified diffs."
}
finally {
    if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
}
