# Classify changed repository paths for PromptKit OS CI into two top-level lanes
# (docs | full) plus targeted governance flags for docs/tasks/**, docs/STATE.md,
# and docs/releases/*.json, and resolve an event-appropriate authorization baseline.
#
# Authorization assurance tiers emitted via auth_baseline + baseline_mode:
#   - baseline_mode=exact (auth_baseline=<resolved base SHA>):
#       Used for pull_request and push with a reachable non-zero before SHA.
#       Audits differential authorization across the complete identified change range.
#   - baseline_mode=fallback with non-empty auth_baseline (<HEAD~1>):
#       Used for schedule, workflow_dispatch, or zero/empty push when HEAD~1 exists.
#       Audits differential authorization across the latest commit (HEAD~1..HEAD) only.
#   - baseline_mode=fallback with empty auth_baseline (structural-only fallback):
#       Used for shallow/single-commit fallback where HEAD~1 is unavailable.
#       Enforces strict structural invariants repo-wide with no differential auth check.
#
# Optional release manifest deletion policy:
#   docs/releases/*.json is an optional active release manifest (historical
#   docs/releases/*.md dossiers are governed separately by validate-release-records).
#   Removing the final .json manifest sets gov_release_manifest=true and
#   release_manifest_present=false so CI skips live manifest validation cleanly,
#   while any existing or malformed docs/releases/*.json sets
#   release_manifest_present=true so live validation always runs and fails closed.
#
# Usage:
#   pwsh -NoProfile -File scripts/classify-ci-changes.ps1 [-Root PATH] [-Event EVENT]
#     [-Base REF] [-Head REF] [-GithubOutput PATH]
#
# Exit codes:
#   0  classification succeeded
#   1  empty diff between two resolved endpoints (refuses to guess)
#   2  usage error, unrecognized event, or unavailable required baseline

param(
    [string]$Root = '.',
    [string]$Event = $env:GITHUB_EVENT_NAME,
    [string]$Base = '',
    [string]$Head = '',
    [string]$GithubOutput = ''
)

$ErrorActionPreference = 'Stop'

function Exit-ClassifierError {
    param([string]$Message, [int]$Code = 2)
    [Console]::Error.WriteLine("CI_CLASSIFIER|ERROR|$Message")
    exit $Code
}

if ([string]::IsNullOrWhiteSpace($Event)) {
    Exit-ClassifierError 'Event name is required (-Event or GITHUB_EVENT_NAME).' 2
}

& git -C $Root rev-parse --git-dir 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Exit-ClassifierError "Not a git repository: $Root" 2
}

if ([string]::IsNullOrWhiteSpace($Head)) {
    $Head = if (-not [string]::IsNullOrWhiteSpace($env:HEAD_SHA)) { $env:HEAD_SHA } else { 'HEAD' }
}

$ZeroSha = '0000000000000000000000000000000000000000'
$ReleaseDir = Join-Path $Root 'docs/releases'
$ReleaseManifestPresent = 'false'
if (Test-Path -LiteralPath $ReleaseDir -PathType Container) {
    $jsonFiles = @(Get-ChildItem -LiteralPath $ReleaseDir -Filter '*.json' -ErrorAction SilentlyContinue | Where-Object { (-not $_.PSIsContainer) -or ($null -ne $_.LinkType) })
    if ($jsonFiles.Count -gt 0) {
        $ReleaseManifestPresent = 'true'
    }
}

function Write-ClassifierOutputs {
    param(
        [string]$Lane,
        [string]$GovExecControl,
        [string]$GovState,
        [string]$GovReleaseManifest,
        [string]$ReleaseManifestPresentVal,
        [string]$AuthBaseline,
        [string]$BaselineMode
    )
    if ($Lane -cnotin @('docs', 'full')) {
        Exit-ClassifierError "Invalid classified lane '$Lane'." 2
    }
    foreach ($pair in @(
        @('gov_exec_control', $GovExecControl),
        @('gov_state', $GovState),
        @('gov_release_manifest', $GovReleaseManifest),
        @('release_manifest_present', $ReleaseManifestPresentVal)
    )) {
        if ($pair[1] -cnotin @('true', 'false')) {
            Exit-ClassifierError "Invalid $($pair[0]) output '$($pair[1])'." 2
        }
    }
    if ($BaselineMode -ceq 'exact') {
        if ([string]::IsNullOrWhiteSpace($AuthBaseline)) {
            Exit-ClassifierError 'Exact baseline mode requires a resolved non-empty auth_baseline.' 2
        }
    } elseif ($BaselineMode -cne 'fallback') {
        Exit-ClassifierError "Invalid baseline_mode output '$BaselineMode'." 2
    }

    $lines = @(
        "lane=$Lane"
        "gov_exec_control=$GovExecControl"
        "gov_state=$GovState"
        "gov_release_manifest=$GovReleaseManifest"
        "release_manifest_present=$ReleaseManifestPresentVal"
        "auth_baseline=$AuthBaseline"
        "baseline_mode=$BaselineMode"
    )
    foreach ($line in $lines) {
        Write-Output $line
    }
    if (-not [string]::IsNullOrWhiteSpace($GithubOutput)) {
        Add-Content -LiteralPath $GithubOutput -Value $lines -Encoding UTF8
    }
}

function Resolve-FallbackParent {
    $headCheck = & git -C $Root rev-parse --verify --quiet "$Head^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($headCheck)) {
        return ''
    }
    $parentRef = & git -C $Root rev-parse --verify --quiet "$Head~1^{commit}" 2>$null
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($parentRef)) {
        return $parentRef.Trim()
    }
    return ''
}

$EffectiveBase = $Base
$FallbackReason = ''

switch ($Event) {
    'pull_request' {
        if ([string]::IsNullOrWhiteSpace($EffectiveBase)) {
            $EffectiveBase = $env:BASE_SHA
        }
        if ([string]::IsNullOrWhiteSpace($EffectiveBase)) {
            Exit-ClassifierError 'Unavailable pull_request base SHA; fetch base ref and re-run.' 2
        }
        if ($EffectiveBase -eq $ZeroSha) {
            Exit-ClassifierError 'Invalid all-zero base SHA on pull_request event.' 2
        }
    }
    'push' {
        if ([string]::IsNullOrWhiteSpace($EffectiveBase)) {
            $EffectiveBase = $env:BEFORE_SHA
        }
        if ([string]::IsNullOrWhiteSpace($EffectiveBase) -or $EffectiveBase -eq $ZeroSha) {
            $FallbackReason = 'No usable push before SHA; defaulting to conservative full lane.'
        }
    }
    { $_ -eq 'schedule' -or $_ -eq 'workflow_dispatch' } {
        $FallbackReason = "Scheduled or manual ($Event) run: conservative full lane."
    }
    default {
        Exit-ClassifierError "Unrecognised event '$Event'; refusing to guess a lane." 2
    }
}

if (-not [string]::IsNullOrWhiteSpace($FallbackReason)) {
    $fallbackParent = Resolve-FallbackParent
    Write-ClassifierOutputs 'full' 'true' 'true' 'true' $ReleaseManifestPresent $fallbackParent 'fallback'
    [Console]::Error.WriteLine($FallbackReason)
    exit 0
}

$resolvedBase = (& git -C $Root rev-parse --verify --quiet "$EffectiveBase^{commit}" 2>$null | Select-Object -First 1)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($resolvedBase)) {
    Exit-ClassifierError "Comparison baseline '$EffectiveBase' is unavailable or shallow; fetch full history before classifying." 2
}
$resolvedBase = $resolvedBase.Trim()

$resolvedHead = (& git -C $Root rev-parse --verify --quiet "$Head^{commit}" 2>$null | Select-Object -First 1)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($resolvedHead)) {
    Exit-ClassifierError "Head revision '$Head' is unavailable." 2
}
$resolvedHead = $resolvedHead.Trim()

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = 'git'
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
$psi.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
$psi.ArgumentList.Add('-C')
$psi.ArgumentList.Add($Root)
$psi.ArgumentList.Add('diff')
$psi.ArgumentList.Add('--name-only')
$psi.ArgumentList.Add('-z')
$psi.ArgumentList.Add('--no-renames')
$psi.ArgumentList.Add('--no-ext-diff')
$psi.ArgumentList.Add($resolvedBase)
$psi.ArgumentList.Add($resolvedHead)

$proc = [System.Diagnostics.Process]::Start($psi)
$stdoutTask = $proc.StandardOutput.ReadToEndAsync()
$stderrTask = $proc.StandardError.ReadToEndAsync()
$proc.WaitForExit()
$rawDiffBytes = $stdoutTask.GetAwaiter().GetResult()
$errText = $stderrTask.GetAwaiter().GetResult()

if ($proc.ExitCode -ne 0) {
    $detail = if ([string]::IsNullOrWhiteSpace($errText)) { '' } else { " ($($errText.Trim()))" }
    Exit-ClassifierError "Failed to compute diff between $resolvedBase and $resolvedHead.$detail" 2
}

$changed = @($rawDiffBytes.Split([char]0) | Where-Object { $_ -ne '' })
if ($changed.Count -eq 0) {
    Exit-ClassifierError "Empty diff between $resolvedBase and $resolvedHead; refusing to guess a lane." 1
}

$lane = 'docs'
$govExecControl = 'false'
$govState = 'false'
$govReleaseManifest = 'false'

foreach ($rawPath in $changed) {
    $normPath = $rawPath -replace '\\', '/'
    if ($normPath.StartsWith('docs/tasks/', [System.StringComparison]::Ordinal)) {
        $govExecControl = 'true'
        continue
    }
    if ($normPath -ceq 'docs/STATE.md') {
        $govExecControl = 'true'
        $govState = 'true'
        continue
    }
    if ($normPath -cmatch '^docs/releases/.*\.json$') {
        $govReleaseManifest = 'true'
        continue
    }
    if ($normPath -cmatch '^(templates|workflows|protocols|examples|package|\.github|scripts/tests)/' -or $normPath -ceq 'PROMPTKIT.md') {
        $lane = 'full'
        continue
    }
    if ($normPath.EndsWith('.md', [System.StringComparison]::Ordinal) -or $normPath.StartsWith('docs/', [System.StringComparison]::Ordinal)) {
        continue
    }
    if ($normPath.StartsWith('benchmarks/runs/', [System.StringComparison]::Ordinal)) {
        continue
    }
    if ($normPath -cmatch '^benchmarks/[^/]+\.(tsv|diff|txt|json|log)$') {
        continue
    }
    $lane = 'full'
}

Write-ClassifierOutputs $lane $govExecControl $govState $govReleaseManifest $ReleaseManifestPresent $resolvedBase 'exact'
