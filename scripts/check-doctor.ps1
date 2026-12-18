# Read-only pk:doctor health detector for a PromptKit OS install (#547, #886).
#
# Usage: scripts/check-doctor.ps1 [-KitRoot <path>] [-Fix] [-Strict] [-Release] [-Offline] [-Manifest <path>] [-Json]
#
# Reports host directive blocks, engine version/drift, managed-path ignore
# state, docs state-store drift and freshness/size guard, intake record-path
# health, invocation adapters, and (under -Release) the #886 release-consistency
# verdict consuming the #884 consumer release manifest. Issue #901: on a courier
# install (no engine .git), doctor also reads the installer-owned
# .promptkit/engine.json record and reports its exact version and
# tarball_sha256, or clearly reports missing/malformed/mismatched identity.
# tarball_sha256 is recorded install-time archive provenance: a release tarball
# cannot carry its own digest, so an offline doctor run cannot independently
# verify it without an external pin. OK therefore means the record is readable,
# complete, syntactically valid, and internally consistent with
# .promptkit/VERSION (when that file exists) and the host Engine stamp. Only
# PK_DOCTOR_ENGINE_ID_EXPECTED_SHA turns the row into an independent archive
# cross-check (mismatch => DIVERGED); the record does not prove the extracted
# files on disk are unchanged, and this wording says so. It is a different
# signal from manifest asset_sha256, which verifies the consumer project's own
# release artifact under -Release. Zero network
# calls: the record is a local file read in every mode. Read-only by default: it
# never stages, commits, edits, or runs an upgrade. The only permitted write is
# -Fix (never combined with -Release), which re-emits a MISSING managed
# directive block into an installed host file (the profile-appropriate template
# with $ENGINE_VERSION/$ENGINE_SHA substituted exactly as init.ps1 does). No
# other write ever happens.
#
# -Offline (issue #899) implies -Release and runs every local release surface
# (release-local, release-tag, release-assets) without invoking gh. The
# github_release surface reports SKIP(network) and the verdict is forced to
# INCOMPLETE (exit 1), so an offline run never certifies a release.
# $env:PK_DOCTOR_OFFLINE=1 applies offline mode when -Release is active; it
# does not imply -Release. Every gh api call is bounded by
# $env:PK_DOCTOR_GH_TIMEOUT seconds (default 30, max 600); a timeout or
# unparseable response fails the release-github stage closed as UNAVAILABLE.
# Four timed stages print one stderr progress line each in human mode and are
# reported in -Json under release.stages with release.gh status/call count.
#
# Machine-readable output: exactly one TAB-separated row per check, stable field
# order `<scope>\t<STATUS>\t<detail>\t<remediation>` (or a single JSON object
# when -Json is passed). STATUS is the base token, optionally qualified in
# parentheses: OK(n/N) | MATCH | PARTIAL(n/N) | WARN(near guard) | STALE(+n) |
# MISSING | IGNORED(<rule source>) | DIVERGED(n/N: <fields>) | SKIP(<reason>) |
# INCOMPLETE | UNAVAILABLE. Coverage rows carry a coverage=n/N token in the
# detail.
#
# Exit codes (contract):
#   0  every row is OK, MATCH, WARN (advisory), IGNORED(...), or SKIP(...)
#      (plus advisory PARTIAL without -Strict/-Release)
#   1  at least one STALE(...), MISSING, DIVERGED(...), INCOMPLETE, or
#      UNAVAILABLE; also PARTIAL coverage when -Strict or -Release is passed
#   2  doctor could not run at all (no PROMPTKIT.md at KIT_ROOT, -Fix combined
#      with -Release, or -Fix requested while no directive template exists)
# IGNORED never contributes to exit 1. PARTIAL is advisory by default (exit 0)
# and fails closed under -Strict/-Release. INCOMPLETE and UNAVAILABLE always
# fail closed (exit 1, never 0 and never 2). Precedence: 2 only when no check
# could run.

[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$KitRoot = '.',
    [switch]$Fix,
    [switch]$Strict,
    [switch]$Release,
    [switch]$Offline,
    [string]$Manifest = '',
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($Offline) { $Release = $true }
# Keep a real Boolean: a [switch] value serializes as {"IsPresent":true} in JSON.
$script:offlineMode = ([bool]$Offline -or $env:PK_DOCTOR_OFFLINE -eq '1')
$script:fail = $false
$script:gitStatus = 0
$script:strict = ($Strict -or $Release)
$script:checks = [System.Collections.Generic.List[object]]::new()
$script:releaseData = $null
$script:branchFreshnessStatus = ''
$script:courierInstall = $false
$script:releaseStages = [System.Collections.Generic.List[object]]::new()
foreach ($stageName in @('release-local', 'release-tag', 'release-github', 'release-assets')) {
    $script:releaseStages.Add([ordered]@{ name = $stageName; elapsed_ms = [long]0; status = 'skipped' })
}
$script:releaseStageTimer = $null
$script:ghCallCount = 0
$script:ghTimeoutSec = 30
$script:ghCache = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
$script:pwshBin = ''
try { $script:pwshBin = (Get-Process -Id $PID -ErrorAction Stop).Path } catch { $script:pwshBin = '' }
if ([string]::IsNullOrWhiteSpace($script:pwshBin)) { $script:pwshBin = 'pwsh' }

function ConvertTo-Sanitized {
    param([string]$Value)
    return ($Value -replace '[\r\n\t]', ' ')
}

function Set-ReleaseStage {
    param([string]$Name, [long]$ElapsedMs, [string]$Status)
    foreach ($stage in $script:releaseStages) {
        if ($stage.name -eq $Name) {
            $stage.elapsed_ms = $ElapsedMs
            $stage.status = $Status
        }
    }
    # In -Json mode the structured release.stages array is the progress surface;
    # keep stdout a single JSON object and stderr quiet.
    if (-not $Json) {
        [Console]::Error.WriteLine(('stage {0}: {1} ({2}ms)' -f $Name, $Status, $ElapsedMs))
    }
}

function Start-ReleaseStage {
    $script:releaseStageTimer = [Diagnostics.Stopwatch]::StartNew()
}

function Complete-ReleaseStage {
    param([string]$Name, [string]$Status)
    $elapsed = [long]$script:releaseStageTimer.ElapsedMilliseconds
    if ($elapsed -lt 0) { $elapsed = [long]0 }
    Set-ReleaseStage -Name $Name -ElapsedMs $elapsed -Status $Status
}

function Skip-ReleaseStage {
    param([string]$Name)
    Set-ReleaseStage -Name $Name -ElapsedMs ([long]0) -Status 'skipped'
}

function Get-ReleaseStageStatus {
    param([string]$Status)
    if ($Status -eq 'MATCH') { return 'match' }
    if ($Status -like 'STALE*') { return 'stale' }
    if ($Status -like 'UNAVAILABLE*') { return 'unavailable' }
    if ($Status -like 'SKIP*') { return 'skipped' }
    return 'incomplete'
}

function Get-ReleaseGhTimeoutSec {
    $t = 0
    if ([int]::TryParse([string]$env:PK_DOCTOR_GH_TIMEOUT, [ref]$t) -and $t -ge 1 -and $t -le 600) {
        return $t
    }
    return 30
}

function Complete-Doctor {
    param([int]$Code)
    if ($Json) {
        $mode = if ($Release) { 'release' } elseif ($Strict) { 'strict' } else { 'default' }
        $payload = [ordered]@{
            schema_version = '1'
            mode           = $mode
            exit_code      = $Code
            ok             = ($Code -eq 0)
            checks         = @($script:checks)
            release        = $script:releaseData
        }
        Write-Output ($payload | ConvertTo-Json -Depth 10 -Compress)
    }
    exit $Code
}

# Rows are emitted as they are computed. `fail` tracks only statuses that make
# the overall verdict unhealthy; IGNORED, SKIP, OK, MATCH, and WARN never set
# it. WARN is advisory by design (exit 0 unless another row fails) and passes
# through -Json verbatim.
function Emit {
    param([string]$Scope, [string]$Status, [string]$Detail, [string]$Remediation)
    $sanDetail = ConvertTo-Sanitized $Detail
    $sanRem = ConvertTo-Sanitized $Remediation
    $script:checks.Add([ordered]@{
        scope       = $Scope
        status      = $Status
        detail      = $sanDetail
        remediation = $sanRem
    })
    if ($Scope -eq 'branch-freshness') { $script:branchFreshnessStatus = $Status }
    if (-not $Json) {
        Write-Output ("$Scope`t$Status`t$sanDetail`t$sanRem")
    }
    $base = $Status
    $idx = $Status.IndexOf('(')
    if ($idx -ge 0) { $base = $Status.Substring(0, $idx) }
    if ($base -in @('STALE', 'MISSING', 'DIVERGED', 'INCOMPLETE', 'UNAVAILABLE')) { $script:fail = $true }
    if ($base -eq 'PARTIAL' -and $script:strict) { $script:fail = $true }
    # WARN is advisory: never sets fail, even under -Strict/-Release.
}

if ($Fix -and $Release) {
    Emit 'prereq' 'INCOMPLETE' '--fix cannot be combined with --release' 'Run pk:doctor --release read-only without --fix'
    Complete-Doctor 2
}

# Known host -> directive file map. Most ids mirror init.ps1 host_file(); cline
# and cursor resolve to the variant the installer actually writes (its
# ensure_target/probe logic), so a healthy directory-form cline
# (.clinerules/promptkit.md) or mdc-form cursor (.cursor/rules/promptkit.mdc)
# install is not misread as an unreadable directory or a missing host.
$hostIds = @('agents', 'claude', 'opencode', 'cursor', 'gemini', 'windsurf', 'copilot', 'cline', 'trae', 'aider')
# Cursor can read both the legacy .cursorrules file and the modern
# .cursor/rules/promptkit.mdc file. The installer writes one target, but doctor
# audits both when both exist so a stale secondary block is never invisible.
$cursorMdcRel = '.cursor/rules/promptkit.mdc'
function Get-HostRelpath {
    param([string]$Id)
    switch ($Id) {
        'agents' { return 'AGENTS.md' }
        'claude' { return 'CLAUDE.md' }
        'opencode' { return '.opencode/rules.md' }
        'cursor' {
            if (Test-Path -LiteralPath (Join-Path $KitRoot '.cursorrules') -PathType Leaf) { return '.cursorrules' }
            if (Test-Path -LiteralPath (Join-Path $KitRoot '.cursor/rules/promptkit.mdc') -PathType Leaf) { return '.cursor/rules/promptkit.mdc' }
            return '.cursorrules'
        }
        # gemini resolves to AGENTS.md (issue #764): agy discovers both files and
        # dedupes by resolved path, so the installer writes only AGENTS.md.
        'gemini' { return 'AGENTS.md' }
        'windsurf' { return '.windsurfrules' }
        'copilot' { return '.github/copilot-instructions.md' }
        'cline' {
            if (Test-Path -LiteralPath (Join-Path $KitRoot '.clinerules') -PathType Leaf) { return '.clinerules' }
            if ((Test-Path -LiteralPath (Join-Path $KitRoot '.clinerules') -PathType Container) -or
                (Test-Path -LiteralPath (Join-Path $KitRoot '.clinerules/promptkit.md') -PathType Leaf)) { return '.clinerules/promptkit.md' }
            return '.clinerules'
        }
        'trae' { return '.traerules' }
        'aider' { return 'CONVENTIONS.md' }
        default { return '' }
    }
}

function Test-Block {
    param([string]$Path)
    try { $content = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop } catch { return $false }
    if ($null -eq $content) { return $false }
    return [bool]([regex]::IsMatch($content, '(?m)^[ \t]*<!-- PROMPTKIT_START -->[ \t\r]*$'))
}

# Engine stamp extraction is scoped to the managed block. Host prose can carry
# an unrelated "Engine:" line; only the line between PROMPTKIT_START and
# PROMPTKIT_END is authoritative for the version row and the stamp audit.
function Get-HostBlockEngineLine {
    param([string]$Path)
    try { $lines = @(Get-Content -LiteralPath $Path -ErrorAction Stop) } catch { return '' }
    $inBlock = $false
    foreach ($line in $lines) {
        if (-not $inBlock) {
            if ($line -match '^[ \t]*<!-- PROMPTKIT_START -->[ \t\r]*$') { $inBlock = $true }
            continue
        }
        if ($line -match '^[ \t]*<!-- PROMPTKIT_END -->[ \t\r]*$') { break }
        if ($line -match '^[ \t]*Engine:') { return $line }
    }
    return ''
}

function Get-SedReplacementEscape {
    param([string]$Value)
    return ($Value -replace '([\\&|])', '\$1' -replace "`n", ' ')
}

if (-not (Test-Path -LiteralPath $KitRoot)) {
    Emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    Complete-Doctor 2
}
try {
    $rootItem = Get-Item -LiteralPath $KitRoot -Force -ErrorAction Stop
} catch {
    Emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    Complete-Doctor 2
}
if (-not $rootItem.PSIsContainer -or ($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    Emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    Complete-Doctor 2
}
$kitRoot = $rootItem.FullName

# Project root vs engine directory (Issue #547 FIX 1). KIT_ROOT is the project
# root: PROMPTKIT.md, the host files, and docs/ live there. The installed engine
# is the directory containing the running script's parent (e.g. <project>/.promptkit).
# Version/ignore-rich git operations and path rendering must target the right one.
$projectRoot = $kitRoot
$scriptDir = $PSScriptRoot
$engineDir = Split-Path -Parent $scriptDir
$engineRelpath = '.'
$engineOutsideProject = $false
if ($engineDir -eq $projectRoot) {
    $engineRelpath = '.'
} elseif ($engineDir.StartsWith($projectRoot + [IO.Path]::DirectorySeparatorChar) -or $engineDir.StartsWith($projectRoot + [IO.Path]::AltDirectorySeparatorChar)) {
    $engineRelpath = $engineDir.Substring($projectRoot.Length).TrimStart([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
} else {
    # Engine is neither the project root nor under it: engineRelpath is only a
    # display fallback. The basename does not exist under the project, so the
    # ignore-state check must not run git check-ignore on this phantom path.
    $engineRelpath = Split-Path -Leaf $engineDir
    $engineOutsideProject = $true
}
$profilePath = Join-Path $kitRoot 'PROMPTKIT.md'

# Readability probe shared by the exit-2 prerequisite and the provenance check.
# The bash twin requires `-f && -r`, so an existing but unreadable file must not
# reach the checks: they would otherwise read empty content and report a
# misleading verdict. Never throws.
function Test-FileReadable {
    param([string]$Path)
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        $stream.Dispose()
        return $true
    } catch {
        return $false
    }
}

# The kit root must carry a readable PROMPTKIT.md; without it no check has a
# scope to run against, so this is the exit-2 "could not run at all" prerequisite.
# Readability is part of the prerequisite because the bash twin gates on it.
if (-not (Test-Path -LiteralPath $profilePath -PathType Leaf) -or -not (Test-FileReadable $profilePath)) {
    Emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    Complete-Doctor 2
}

# Declared profile: mirror the installer's exact parse.
$profile = 'balanced'
try {
    $profileLines = @(Get-Content -LiteralPath $profilePath | Where-Object { $_ -match '^profile:' })
} catch {
    $profileLines = @()
}
if ($profileLines.Count -gt 0) {
    $parts = [regex]::Split([string]$profileLines[-1], '\s+') | Where-Object { $_ -ne '' }
    if ($parts.Count -ge 2) { $profile = [string]$parts[1] }
}

# Engine stamp: first installed host directive carrying an `Engine: <ver> (<sha>)`
# line. This is the reporting authority for the version row.
$stampVer = ''
$stampSha = ''
foreach ($id in $hostIds) {
    $rel = Get-HostRelpath $id
    if ([string]::IsNullOrEmpty($rel)) { continue }
    $path = Join-Path $kitRoot $rel
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $stampLine = Get-HostBlockEngineLine $path
    if ([string]::IsNullOrEmpty($stampLine)) { continue }
    if ($stampLine -match '^\s*Engine:\s*(\S+)\s*\(([^)]*)\)') {
        if (-not [string]::IsNullOrWhiteSpace([string]$Matches[2])) {
            $stampVer = $Matches[1]
            $stampSha = $Matches[2]
            break
        }
    }
}

# STATE.md engine stamp (fallback identity source for -Fix; never authoritative).
$stateVer = ''
$stateSha = ''
$statePath = Join-Path $kitRoot 'docs/STATE.md'
if (Test-Path -LiteralPath $statePath -PathType Leaf) {
    try { $stateLines = Get-Content -LiteralPath $statePath } catch { $stateLines = @() }
    foreach ($line in $stateLines) {
        if ($line -match '^- \*\*Engine Version\*\*:\s*(.+?)\s*@\s*(\S+)' -and $line -notmatch '\[') {
            $stateVer = $Matches[1]
            $stateSha = $Matches[2]
            break
        }
    }
}

# -Fix template resolution, mirroring init.ps1's lite-fallback behavior.
$template = ''
if ($Fix) {
    if ($profile -eq 'lite') {
        $template = Join-Path $engineDir 'templates/agent-directive-lite-template.md'
        if (-not (Test-Path -LiteralPath $template -PathType Leaf)) {
            $template = Join-Path $engineDir 'templates/agent-directive-template.md'
        }
    } else {
        $template = Join-Path $engineDir 'templates/agent-directive-template.md'
    }
    if (-not (Test-Path -LiteralPath $template -PathType Leaf)) {
        Emit 'fix' 'INCOMPLETE' 'directive template unavailable' 'Restore templates/agent-directive-template.md from the kit'
        Complete-Doctor 2
    }
}

# Render the managed directive block exactly as init.ps1 does.
function Render-Directive {
    $kitDirRel = $engineRelpath
    $ver = $stampVer
    if ([string]::IsNullOrEmpty($ver)) { $ver = $stateVer }
    $sha = $stampSha
    if ([string]::IsNullOrEmpty($sha)) { $sha = $stateSha }
    if ([string]::IsNullOrEmpty($ver) -or [string]::IsNullOrEmpty($sha)) {
        $described = ''
        $shortSha = ''
        try {
            $described = ((& git -C $engineDir describe --tags --match 'v[0-9]*' 2>$null | Out-String)).Trim()
            $shortSha = ((& git -C $engineDir rev-parse --short HEAD 2>$null | Out-String)).Trim()
        } catch {
            $described = ''
            $shortSha = ''
        }
        if ([string]::IsNullOrEmpty($ver)) { $ver = if ([string]::IsNullOrEmpty($described)) { 'unknown' } else { $described } }
        if ([string]::IsNullOrEmpty($sha)) { $sha = if ([string]::IsNullOrEmpty($shortSha)) { 'unknown' } else { $shortSha } }
    }
    $sedKit = Get-SedReplacementEscape $kitDirRel
    $sedVer = Get-SedReplacementEscape $ver
    $sedSha = Get-SedReplacementEscape $sha
    $rendered = Get-Content -LiteralPath $template -Raw
    $rendered = $rendered -replace '\$KIT_DIR_REL', $sedKit
    $rendered = $rendered -replace '\$ENGINE_VERSION', $sedVer
    $rendered = $rendered -replace '\$ENGINE_SHA', $sedSha
    return $rendered
}

function Repair-HostBlock {
    param([string]$Path)
    $rendered = Render-Directive
    $existing = ''
    try { $existing = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop } catch { $existing = '' }
    if ([string]::IsNullOrEmpty($existing)) {
        [IO.File]::WriteAllText($Path, "$rendered`n", [Text.UTF8Encoding]::new($false))
    } else {
        $combined = $existing.TrimEnd("`r", "`n") + "`n`n" + $rendered + "`n"
        [IO.File]::WriteAllText($Path, $combined, [Text.UTF8Encoding]::new($false))
    }
}

# A re-emitted block is only usable if the engine path it embeds actually
# resolves on disk; otherwise the host row is MISSING rather than OK.
function Test-EngineDirectiveUsable {
    $routePath = Join-Path $projectRoot (Join-Path $engineRelpath 'workflows/route.md')
    return (Test-Path -LiteralPath $routePath -PathType Leaf)
}
# A host path that is, or is reached through, a reparse point is never
# repaired: -Fix writes through the resolved target, so a link anywhere on the
# path can land the managed block outside the project root (#848). Rejecting
# every linked component, not only one that provably escapes, keeps the check
# decidable for a dangling link whose target cannot be resolved.
function Test-HostPathSymlinked {
    param([string]$RelativePath)
    $prefix = ''
    foreach ($component in ($RelativePath -split '[\\/]')) {
        if ([string]::IsNullOrEmpty($component)) { continue }
        if ([string]::IsNullOrEmpty($prefix)) { $prefix = $component } else { $prefix = "$prefix/$component" }
        $candidate = Join-Path $kitRoot $prefix
        try {
            $item = Get-Item -LiteralPath $candidate -Force -ErrorAction Stop
        } catch {
            continue
        }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $true }
    }
    return $false
}

# Defence in depth: even a link-free path must canonicalize under the project
# root before -Fix is allowed to append to it.
function Test-HostPathInRoot {
    param([string]$Path)
    $rootFull = [IO.Path]::GetFullPath($kitRoot)
    try {
        $full = [IO.Path]::GetFullPath($Path)
    } catch {
        return $false
    }
    if ($full -eq $rootFull) { return $true }
    $sep = [string][IO.Path]::DirectorySeparatorChar
    if (-not $rootFull.EndsWith($sep)) { $rootFull = $rootFull + $sep }
    return $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)
}

function Invoke-LocalGit {
    param([string]$Dir, [string[]]$GitArgs)
    try {
        $out = & git --no-optional-locks -C $Dir -c core.fsmonitor=false @GitArgs 2>$null
        $script:gitStatus = $LASTEXITCODE
        return $out
    } catch {
        $script:gitStatus = 127
        return $null
    }
}

# Issue #880 split rule: GEMINI.md is a legitimate second host directive when
# PROMPTKIT.md declares it with gemini-directive: GEMINI.md, or when adding the
# managed block to AGENTS.md would exceed the documented 24,000-byte host cap.
# The declaration is doctor-only: init still writes AGENTS.md and never
# double-injects. -Fix never creates or rewrites GEMINI.md.
$HostFileCapBytes = 24000
$geminiRel = 'GEMINI.md'
$geminiPath = Join-Path $kitRoot $geminiRel
$geminiPresent = $false
$geminiHasBlock = $false
$geminiDeclared = $false
$geminiSplitValid = $false
try { $geminiItem = Get-Item -LiteralPath $geminiPath -Force -ErrorAction Stop } catch { $geminiItem = $null }
if ($null -ne $geminiItem) { $geminiPresent = $true }
if ($geminiPresent -and (Test-Path -LiteralPath $geminiPath -PathType Leaf) -and (Test-FileReadable $geminiPath) -and
    (-not (Test-HostPathSymlinked $geminiRel)) -and (Test-HostPathInRoot $geminiPath) -and (Test-Block $geminiPath)) {
    $geminiHasBlock = $true
}
$geminiDecl = ''
try {
    foreach ($line in @(Get-Content -LiteralPath $profilePath)) {
        if ($line -match '^\s*gemini-directive:\s*(.+?)\s*$') {
            $geminiDecl = ([string]$Matches[1]).Trim().Trim([char]0x60)
        }
    }
} catch { $geminiDecl = '' }
if ($geminiDecl -ieq 'GEMINI.md') { $geminiDeclared = $true }

$agentsPath = Join-Path $kitRoot 'AGENTS.md'
$agentsBytes = 0
$agentsHasBlock = $false
if ((Test-Path -LiteralPath $agentsPath -PathType Leaf) -and (Test-FileReadable $agentsPath)) {
    try { $agentsBytes = [long](Get-Item -LiteralPath $agentsPath -Force).Length } catch { $agentsBytes = 0 }
    if (Test-Block $agentsPath) { $agentsHasBlock = $true }
}
$geminiBlockBytes = 0
if ($geminiHasBlock) {
    try {
        $geminiContent = Get-Content -LiteralPath $geminiPath -Raw -ErrorAction Stop
        if ($geminiContent -match '(?ms)^[ \t]*<!-- PROMPTKIT_START -->[ \t\r]*$.*?^[ \t]*<!-- PROMPTKIT_END -->[ \t\r]*$') {
            $geminiBlockBytes = [Text.Encoding]::UTF8.GetByteCount([string]$Matches[0])
        }
    } catch { $geminiBlockBytes = 0 }
}
$geminiSplitSize = $geminiHasBlock -and (-not $agentsHasBlock) -and (($agentsBytes + $geminiBlockBytes) -gt $HostFileCapBytes)
$geminiSplitValid = $geminiHasBlock -and ($geminiDeclared -or $geminiSplitSize)

# On-disk engine identity for the per-host stamp audit. This is read-only and
# never changes the version row's reporting authority above.
$script:diskSha = ''
$script:diskVer = ''
if (Test-Path -LiteralPath (Join-Path $engineDir '.git')) {
    # A .git file marks a linked worktree, so accept either shape.
    $script:diskSha = (([string]((Invoke-LocalGit -Dir $engineDir @('rev-parse', '--short', 'HEAD')) | Out-String))).Trim()
    $script:diskVer = (([string]((Invoke-LocalGit -Dir $engineDir @('describe', '--tags', '--match', 'v[0-9]*')) | Out-String))).Trim()
}
if ([string]::IsNullOrEmpty($script:diskVer)) { $script:diskVer = $script:diskSha }

function Invoke-HostStampAudit {
    param([string]$Rel, [string]$Path)
    $line = Get-HostBlockEngineLine $Path
    if ([string]::IsNullOrEmpty($line) -or $line -notmatch '^\s*Engine:\s*(\S+)\s*\(([^)]*)\)') {
        Emit "host:$Rel" 'INCOMPLETE' 'managed directive block has no Engine: <ver> (<sha>) stamp' 'Re-run the installer to refresh and stamp this host directive block'
        return
    }
    $ver = [string]$Matches[1]
    $sha = [string]$Matches[2]
    if ([string]::IsNullOrWhiteSpace($sha)) {
        Emit "host:$Rel" 'INCOMPLETE' 'managed directive block has no Engine: <ver> (<sha>) stamp' 'Re-run the installer to refresh and stamp this host directive block'
        return
    }
    $diskDetail = if ([string]::IsNullOrEmpty($script:diskVer)) { "unknown ($($script:diskSha))" } else { "$($script:diskVer) ($($script:diskSha))" }
    if (-not [string]::IsNullOrEmpty($script:diskSha)) {
        if ($sha.StartsWith($script:diskSha, [StringComparison]::Ordinal) -or $script:diskSha.StartsWith($sha, [StringComparison]::Ordinal)) {
            Emit "host:$Rel" 'OK' "managed directive block present; Engine stamp $ver ($sha) matches on-disk $diskDetail" '-'
        } else {
            $null = Invoke-LocalGit -Dir $engineDir @('rev-parse', '--verify', '--quiet', "$sha^{commit}")
            if ($script:gitStatus -ne 0) {
                Emit "host:$Rel" 'DIVERGED' "host Engine stamp $ver ($sha) does not resolve to a commit in the engine repository (on-disk $diskDetail)" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
            } else {
                $null = Invoke-LocalGit -Dir $engineDir @('merge-base', '--is-ancestor', $sha, 'HEAD')
                if ($script:gitStatus -eq 0) {
                    Emit "host:$Rel" 'STALE' "host Engine stamp $ver ($sha) is behind on-disk engine $diskDetail" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
                } else {
                    Emit "host:$Rel" 'DIVERGED' "host Engine stamp $ver ($sha) is not an ancestor of on-disk engine $diskDetail" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
                }
            }
        }
    } elseif (-not [string]::IsNullOrEmpty($stampSha)) {
        if ($sha.StartsWith($stampSha, [StringComparison]::Ordinal) -or $stampSha.StartsWith($sha, [StringComparison]::Ordinal)) {
            Emit "host:$Rel" 'OK' "managed directive block present; Engine stamp $ver ($sha) matches the first installed host stamp" '-'
        } else {
            Emit "host:$Rel" 'DIVERGED' "host Engine stamp $ver ($sha) differs from the first installed host stamp ($stampSha) and no git engine is available to compare" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
        }
    } else {
        Emit "host:$Rel" 'OK' "managed directive block present; Engine stamp $ver ($sha) (engine identity unavailable)" '-'
    }
}

function Invoke-HostRelCheck {
    param([string]$Rel)
    $path = Join-Path $kitRoot $Rel
    # Never write through a link (#848): a linked host file, a dangling link, or
    # a linked parent directory is INCOMPLETE and stays byte-identical.
    if (Test-HostPathSymlinked $Rel) {
        Emit "host:$Rel" 'INCOMPLETE' 'host path is or contains a symlink' 'Replace the symlink with a regular directory and file inside the project root'
        $installedHosts.Add($Rel)
        return
    }
    if ($Rel -eq 'AGENTS.md' -and $geminiHasBlock) {
        $agentsExists = Test-Path -LiteralPath $path
        if ($agentsExists -and (Test-Path -LiteralPath $path -PathType Leaf) -and (Test-FileReadable $path) -and (Test-Block $path)) {
            Emit "host:$Rel" 'DIVERGED' 'GEMINI.md and AGENTS.md both carry the managed directive block' 'Remove the duplicate block from GEMINI.md, or remove the AGENTS.md block when a split is intended'
            $installedHosts.Add($Rel)
            return
        }
    }
    if ($Rel -eq 'AGENTS.md' -and $geminiSplitValid) {
        $agentsExists = Test-Path -LiteralPath $path
        if ($agentsExists -and -not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Emit "host:$Rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
        } elseif ($agentsExists -and -not (Test-FileReadable $path)) {
            Emit "host:$Rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
        } else {
            Emit "host:$Rel" 'SKIP(intentional host split)' 'managed directive block lives in GEMINI.md (split declared or host cap reached)' '-'
        }
        $installedHosts.Add($Rel)
        return
    }
    # -Fix must not append a second directive block when an unqualified
    # GEMINI.md block already exists beside an AGENTS.md that has none. Report
    # the conflict and leave AGENTS.md byte-identical.
    if ($Rel -eq 'AGENTS.md' -and $Fix -and $geminiHasBlock -and -not $geminiSplitValid) {
        $agentsExists = Test-Path -LiteralPath $path
        if ($agentsExists -and (Test-Path -LiteralPath $path -PathType Leaf) -and (Test-FileReadable $path) -and -not (Test-Block $path)) {
            Emit "host:$Rel" 'DIVERGED' 'GEMINI.md carries a managed directive block but no valid split is declared; refusing to append a second block to AGENTS.md' 'Declare gemini-directive: GEMINI.md, remove the GEMINI.md block, or move the managed block to AGENTS.md manually'
            $installedHosts.Add($Rel)
            return
        }
    }
    if ($Rel -eq 'GEMINI.md') {
        $geminiExists = Test-Path -LiteralPath $path
        if (-not $geminiExists) {
            if ($geminiDeclared) {
                Emit "host:$Rel" 'MISSING' 'declared host split file absent' 'Create GEMINI.md with the managed directive block, or remove the gemini-directive declaration'
            }
            return
        }
        if (-not (Test-HostPathInRoot $path)) {
            Emit "host:$Rel" 'INCOMPLETE' 'host path resolves outside the project root' 'Restore a regular host directive file inside the project root'
            $installedHosts.Add($Rel)
            return
        }
        $geminiFile = Get-Item -LiteralPath $path -Force
        if ($geminiFile.PSIsContainer -or ($geminiFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not (Test-FileReadable $path)) {
            Emit "host:$Rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
            $installedHosts.Add($Rel)
            return
        }
        if (Test-Block $path) {
            Invoke-HostStampAudit -Rel $Rel -Path $path
        } elseif ($geminiDeclared) {
            Emit "host:$Rel" 'MISSING' 'declared host split has no managed directive block' 'Add the managed directive block to GEMINI.md, or remove the gemini-directive declaration'
        } else {
            Emit "host:$Rel" 'SKIP(no managed block)' 'host file present without a managed directive block' '-'
        }
        $installedHosts.Add($Rel)
        return
    }
    if (-not (Test-Path -LiteralPath $path)) {
        if ($Rel -eq 'AGENTS.md') {
            Emit "host:$Rel" 'MISSING' 'universal host file absent' 'Re-run the installer to create AGENTS.md'
        } else {
            Emit "host:$Rel" 'SKIP(not installed)' 'host file not present' '-'
        }
        return
    }
    # Defence in depth: even a link-free path must canonicalize under the
    # project root before -Fix is allowed to append to it.
    if (-not (Test-HostPathInRoot $path)) {
        Emit "host:$Rel" 'INCOMPLETE' 'host path resolves outside the project root' 'Restore a regular host directive file inside the project root'
        $installedHosts.Add($Rel)
        return
    }
    $fileItem = Get-Item -LiteralPath $path -Force
    if ($fileItem.PSIsContainer -or ($fileItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not (Test-FileReadable $path)) {
        Emit "host:$Rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
        $installedHosts.Add($Rel)
        return
    }
    if (Test-Block $path) {
        Invoke-HostStampAudit -Rel $Rel -Path $path
    } elseif ($Fix) {
        # The rendered block embeds the engine path, so a repair that cannot
        # resolve it would write an unusable block. Verify first, write second.
        if (-not (Test-EngineDirectiveUsable)) {
            Emit "host:$Rel" 'MISSING' "repaired block would reference a missing engine path ($engineRelpath/workflows/route.md)" 'Restore the engine workflows/ directory or re-run the installer'
        } else {
            try { Repair-HostBlock $path } catch { }
            if (-not (Test-Block $path)) {
                Emit "host:$Rel" 'MISSING' 'no PROMPTKIT_START block' 'Run the installer or pk:doctor --fix to re-emit the managed directive block'
            } else {
                Emit "host:$Rel" 'OK' 'managed directive block re-emitted by --fix' '-'
            }
        }
    } else {
        Emit "host:$Rel" 'MISSING' 'no PROMPTKIT_START block' 'Run the installer or pk:doctor --fix to re-emit the managed directive block'
    }
    $installedHosts.Add($Rel)
}

$installedHosts = [System.Collections.Generic.List[string]]::new()
$auditRels = [System.Collections.Generic.List[string]]::new()
$seenRels = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($id in $hostIds) {
    $rel = Get-HostRelpath $id
    if ([string]::IsNullOrEmpty($rel)) { continue }
    # Several host ids can resolve to the same file (gemini -> AGENTS.md, issue
    # #764). Report each target file once so the row list stays one row per file.
    if (-not $seenRels.Add($rel)) { continue }
    $auditRels.Add($rel)
}
if (($geminiPresent -or $geminiDeclared) -and $seenRels.Add('GEMINI.md')) {
    $auditRels.Add('GEMINI.md')
}
$cursorMdcPath = Join-Path $kitRoot $cursorMdcRel
$cursorMdcPresent = $false
try {
    $null = Get-Item -LiteralPath $cursorMdcPath -Force -ErrorAction Stop
    $cursorMdcPresent = $true
} catch { $cursorMdcPresent = $false }
if ($cursorMdcPresent -and $seenRels.Add($cursorMdcRel)) {
    $auditRels.Add($cursorMdcRel)
}
foreach ($rel in $auditRels) {
    Invoke-HostRelCheck -Rel $rel
}

# --- Check 2: version -----------------------------------------------------
# Issue #545's six-state table (workflows/sync.md, Engine Version & Drift
# Audit), implemented as read-only git comparisons. Map: ok->OK (covers a
# current engine and one strictly ahead of upstream), behind(+n)->STALE(+n),
# diverged->DIVERGED (neither side is an ancestor of the other), unknown->
# SKIP(no engine stamp), shallow-or-offline->SKIP(shallow-or-offline),
# not-a-git-install->SKIP(not-a-git-install). Tests run top-to-bottom, first
# match wins.
function Resolve-Upstream {
    $null = Invoke-LocalGit -Dir $engineDir @('symbolic-ref', '-q', 'refs/remotes/origin/HEAD')
    if ($script:gitStatus -eq 0) {
        $sym = ((Invoke-LocalGit -Dir $engineDir @('symbolic-ref', '-q', 'refs/remotes/origin/HEAD')) | Out-String).Trim()
        if (-not [string]::IsNullOrEmpty($sym)) {
            $null = Invoke-LocalGit -Dir $engineDir @('rev-parse', '--verify', '--quiet', "$sym^{commit}")
            if ($script:gitStatus -eq 0) { return $sym }
        }
    }
    foreach ($candidate in @('refs/remotes/origin/main', 'refs/remotes/origin/master', 'refs/remotes/upstream/main', 'origin/main', 'origin/master')) {
        $null = Invoke-LocalGit -Dir $engineDir @('rev-parse', '--verify', '--quiet', "$candidate^{commit}")
        if ($script:gitStatus -eq 0) { return $candidate }
    }
    return ''
}

function Resolve-ReleaseManifestPath {
    if (-not [string]::IsNullOrWhiteSpace($Manifest)) {
        if ($Manifest.StartsWith('/') -or $Manifest.Contains([char]92) -or $Manifest.Contains('..') -or $Manifest.Contains('|')) {
            return [ordered]@{ Rel = $Manifest; Full = ''; Error = "invalid manifest path: $Manifest" }
        }
        $rel = $Manifest
        if ($rel.StartsWith('./')) { $rel = $rel.Substring(2) }
        $full = Join-Path $kitRoot $rel
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
            return [ordered]@{ Rel = $rel; Full = ''; Error = "manifest not found: $rel" }
        }
        return [ordered]@{ Rel = $rel; Full = $full; Error = '' }
    }
    $releaseDir = Join-Path $kitRoot 'docs/releases'
    $found = @()
    if (Test-Path -LiteralPath $releaseDir -PathType Container) {
        $found = @(Get-ChildItem -LiteralPath $releaseDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    }
    if ($found.Count -eq 0) {
        return [ordered]@{ Rel = ''; Full = ''; Error = 'no docs/releases/*.json manifest found' }
    }
    if ($found.Count -gt 1) {
        return [ordered]@{ Rel = ''; Full = ''; Error = 'multiple docs/releases/*.json manifests found; pass -Manifest' }
    }
    $relPath = "docs/releases/$($found[0].Name)"
    return [ordered]@{ Rel = $relPath; Full = $found[0].FullName; Error = '' }
}

function Read-ReleaseManifestFields {
    param([string]$ManifestFullPath)
    if ([string]::IsNullOrWhiteSpace($ManifestFullPath)) { return $null }
    if (-not (Test-Path -LiteralPath $ManifestFullPath -PathType Leaf)) { return $null }
    try {
        $item = Get-Item -LiteralPath $ManifestFullPath -Force -ErrorAction Stop
        if ($item.LinkType -or (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) { return $null }
        $raw = Get-Content -LiteralPath $ManifestFullPath -Raw -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        $doc = [System.Text.Json.JsonDocument]::Parse($raw)
        try {
            $rootEl = $doc.RootElement
            if ($rootEl.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { return $null }
            $fields = @{
                repository       = ''
                version          = ''
                tag              = ''
                commit_sha       = ''
                status           = ''
                asset_path       = ''
                asset_size_bytes = [int64]0
                asset_sha256     = ''
            }
            foreach ($prop in $rootEl.EnumerateObject()) {
                if ($prop.Name -eq 'asset_size_bytes' -and $prop.Value.ValueKind -eq [System.Text.Json.JsonValueKind]::Number) {
                    $lv = [int64]0
                    if ($prop.Value.TryGetInt64([ref]$lv)) { $fields['asset_size_bytes'] = $lv }
                } elseif ($fields.ContainsKey($prop.Name) -and $prop.Value.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                    $fields[$prop.Name] = $prop.Value.GetString()
                }
            }
            return $fields
        } finally {
            $doc.Dispose()
        }
    } catch {
        return $null
    }
}

# Issue #898: read structured waivers for a distinct WAIVED signal. Waived
# gates are never counted as passed gates.
function Read-ReleaseWaivers {
    param([string]$ManifestFullPath)
    $result = New-Object System.Collections.Generic.List[object]
    if ([string]::IsNullOrWhiteSpace($ManifestFullPath)) { return $result }
    if (-not (Test-Path -LiteralPath $ManifestFullPath -PathType Leaf)) { return $result }
    try {
        $item = Get-Item -LiteralPath $ManifestFullPath -Force -ErrorAction Stop
        if ($item.LinkType -or (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) { return $result }
        $raw = Get-Content -LiteralPath $ManifestFullPath -Raw -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) { return $result }
        $doc = [System.Text.Json.JsonDocument]::Parse($raw)
        try {
            $rootEl = $doc.RootElement
            if ($rootEl.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { return $result }
            $waiverProp = [System.Text.Json.JsonElement]::new()
            if (-not $rootEl.TryGetProperty('waivers', [ref]$waiverProp)) { return $result }
            if ($waiverProp.ValueKind -ne [System.Text.Json.JsonValueKind]::Array) { return $result }
            foreach ($el in $waiverProp.EnumerateArray()) {
                if ($el.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { continue }
                $gate = ''
                $deferTo = ''
                $wStatus = ''
                $p = [System.Text.Json.JsonElement]::new()
                if ($el.TryGetProperty('status', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { $wStatus = $p.GetString() }
                if ($wStatus -cne 'waived') { continue }
                if ($el.TryGetProperty('gate', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { $gate = $p.GetString() }
                if ($el.TryGetProperty('defer_to', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { $deferTo = $p.GetString() }
                if ([string]::IsNullOrWhiteSpace($gate)) { continue }
                $result.Add([ordered]@{ gate = $gate; defer_to = $deferTo })
            }
        } finally {
            $doc.Dispose()
        }
    } catch { }
    return $result
}

function Test-LocalManifestAssetHash {
    if ($env:PK_DOCTOR_JSON_PARSER -eq 'none') {
        return [ordered]@{ Verified = $false; AssetPath = ''; Reason = 'JSON parser unavailable' }
    }
    $resolved = Resolve-ReleaseManifestPath
    if (-not [string]::IsNullOrEmpty($resolved.Error)) {
        return [ordered]@{ Verified = $false; AssetPath = ''; Reason = $resolved.Error }
    }
    $mf = Read-ReleaseManifestFields $resolved.Full
    if ($null -eq $mf) {
        return [ordered]@{ Verified = $false; AssetPath = ''; Reason = 'manifest unreadable or invalid JSON' }
    }
    $assetRel = [string]$mf['asset_path']
    $expectedSha = ([string]$mf['asset_sha256']).ToLowerInvariant()
    $expectedSize = [int64]$mf['asset_size_bytes']
    if ([string]::IsNullOrWhiteSpace($assetRel) -or [string]::IsNullOrWhiteSpace($expectedSha)) {
        return [ordered]@{ Verified = $false; AssetPath = $assetRel; Reason = 'manifest has no asset_path/asset_sha256' }
    }
    if ($assetRel.StartsWith('/') -or $assetRel.Contains([char]92) -or $assetRel.Contains('..') -or (Test-HostPathSymlinked $assetRel)) {
        return [ordered]@{ Verified = $false; AssetPath = $assetRel; Reason = 'asset_path is invalid or symlinked' }
    }
    $assetFull = Join-Path $kitRoot $assetRel
    if (-not (Test-HostPathInRoot $assetFull) -or -not (Test-Path -LiteralPath $assetFull -PathType Leaf)) {
        return [ordered]@{ Verified = $false; AssetPath = $assetRel; Reason = "local asset not found at $assetRel" }
    }
    try {
        $actualSha = (Get-FileHash -LiteralPath $assetFull -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
        $actualSize = [int64](Get-Item -LiteralPath $assetFull -Force -ErrorAction Stop).Length
    } catch {
        return [ordered]@{ Verified = $false; AssetPath = $assetRel; Reason = "failed to hash $assetRel" }
    }
    if ($actualSha -ne $expectedSha) {
        return [ordered]@{ Verified = $false; AssetPath = $assetRel; Reason = "local asset SHA-256 mismatch at $assetRel" }
    }
    if ($expectedSize -gt 0 -and $actualSize -ne $expectedSize) {
        return [ordered]@{ Verified = $false; AssetPath = $assetRel; Reason = "local asset size mismatch at $assetRel" }
    }
    return [ordered]@{ Verified = $true; AssetPath = $assetRel; Reason = 'verified' }
}

# --- Courier engine identity record (issue #901, Option A: archive
# provenance only) ---------------------------------------------------------
# .promptkit/engine.json is written atomically by package/bin/promptkit-os.js
# at install and --update time. It carries version, channel, release_tag,
# tarball_sha256 (the verified digest of the downloaded release tarball), and
# installed_at. Doctor checks schema/completeness, the 64-hex digest shape,
# and consistency with the host Engine stamp, .promptkit/VERSION when present,
# and the PK_DOCTOR_ENGINE_ID_EXPECTED_SHA pin when set; only the pin is an
# independent archive cross-check, because a tarball cannot carry its own
# digest. It NEVER claims tarball_sha256 proves the extracted .promptkit/ files
# on disk are unmodified: installed-tree drift stays unmeasured and every
# verdict wording says so. Manifest asset_sha256 (consumer project release
# artifact) is a separate signal, consumed only under -Release.
$script:engineIdStatus = ''
$script:engineIdVersion = ''
$script:engineIdTag = ''
$script:engineIdSha = ''

function Read-EngineIdentity {
    # Sets the $script:engineId* globals. Pure local file read: no network, no
    # writes. Mirrors the bash twin's targeted string reader so verdicts match
    # in every mode (normal, -Release, -Json).
    $script:engineIdStatus = ''
    $script:engineIdVersion = ''
    $script:engineIdTag = ''
    $script:engineIdSha = ''
    $rec = Join-Path $engineDir 'engine.json'
    if (-not (Test-Path -LiteralPath $rec)) {
        $script:engineIdStatus = 'missing'
        return
    }
    try {
        $item = Get-Item -LiteralPath $rec -Force -ErrorAction Stop
        if ($item.LinkType -or (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) -or $item.PSIsContainer) {
            $script:engineIdStatus = 'incomplete'
            return
        }
        if (-not (Test-FileReadable $rec)) {
            $script:engineIdStatus = 'incomplete'
            return
        }
        $raw = [IO.File]::ReadAllText($rec)
    } catch {
        $script:engineIdStatus = 'incomplete'
        return
    }
    if ([string]::IsNullOrWhiteSpace($raw)) {
        $script:engineIdStatus = 'malformed'
        return
    }
    $ver = ''
    $chan = ''
    $tag = ''
    $sha = ''
    $at = ''
    $m = [regex]::Match($raw, '"version"\s*:\s*"([^"]*)"')
    if ($m.Success) { $ver = $m.Groups[1].Value }
    $m = [regex]::Match($raw, '"channel"\s*:\s*"([^"]*)"')
    if ($m.Success) { $chan = $m.Groups[1].Value }
    $m = [regex]::Match($raw, '"release_tag"\s*:\s*"([^"]*)"')
    if ($m.Success) { $tag = $m.Groups[1].Value }
    $m = [regex]::Match($raw, '"tarball_sha256"\s*:\s*"([^"]*)"')
    if ($m.Success) { $sha = $m.Groups[1].Value }
    $m = [regex]::Match($raw, '"installed_at"\s*:\s*"([^"]*)"')
    if ($m.Success) { $at = $m.Groups[1].Value }
    $script:engineIdVersion = $ver
    $script:engineIdTag = $tag
    $script:engineIdSha = $sha
    # Syntax gate before the field checks: regex extraction can pull all five
    # fields out of syntactically broken JSON, which must still be INCOMPLETE.
    # ConvertFrom-Json is too lenient for twins parity (it accepts trailing
    # commas and a leading BOM, which the bash gate rejects), so parse strictly
    # with System.Text.Json. ReadAllText strips a UTF-8 preamble by itself, so
    # the BOM is detected on the raw bytes to match the bash framing check.
    try {
        $engineIdBytes = [IO.File]::ReadAllBytes($rec)
    } catch {
        $script:engineIdStatus = 'incomplete'
        return
    }
    if ($engineIdBytes.Length -ge 3 -and $engineIdBytes[0] -eq 0xEF -and $engineIdBytes[1] -eq 0xBB -and $engineIdBytes[2] -eq 0xBF) {
        $script:engineIdStatus = 'malformed'
        return
    }
    try {
        $engineIdDoc = [System.Text.Json.JsonDocument]::Parse($raw)
        try {
            if ($engineIdDoc.RootElement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
                $script:engineIdStatus = 'malformed'
                return
            }
        } finally {
            $engineIdDoc.Dispose()
        }
    } catch {
        $script:engineIdStatus = 'malformed'
        return
    }
    if ([string]::IsNullOrEmpty($ver) -or [string]::IsNullOrEmpty($chan) -or [string]::IsNullOrEmpty($tag) -or [string]::IsNullOrEmpty($sha) -or [string]::IsNullOrEmpty($at) -or
        $sha -notmatch '^[0-9a-f]{64}$' -or $chan -cne 'courier' -or $tag -cne "v$ver") {
        $script:engineIdStatus = 'malformed'
        return
    }
    # External pin: the only independent archive cross-check. A release tarball
    # cannot carry its own SHA-256, so the recorded digest is trusted as
    # install-time provenance unless a caller supplies the expected digest. A
    # mismatch is DIVERGED, never OK.
    if (-not [string]::IsNullOrEmpty($env:PK_DOCTOR_ENGINE_ID_EXPECTED_SHA) -and $sha -cne $env:PK_DOCTOR_ENGINE_ID_EXPECTED_SHA) {
        $script:engineIdStatus = 'mismatched'
        return
    }
    if (-not [string]::IsNullOrEmpty($stampVer) -and $stampVer.StartsWith('v') -and $stampVer -cne $tag) {
        $script:engineIdStatus = 'mismatched'
        return
    }
    # Extended cross-check when the extracted tree ships .promptkit/VERSION
    # (first token is the version, optionally prefixed with v; a short sha may
    # follow). The record must agree with the tree it describes, which catches
    # a stale or hand-edited record. It is still not an archive check: both
    # files are local and neither measures extracted-file drift.
    $verFile = Join-Path $engineDir 'VERSION'
    if (Test-Path -LiteralPath $verFile -PathType Leaf) {
        try {
            $verItem = Get-Item -LiteralPath $verFile -Force -ErrorAction Stop
            if (-not $verItem.LinkType -and -not $verItem.PSIsContainer -and (Test-FileReadable $verFile)) {
                $verRaw = ''
                foreach ($verLine in [IO.File]::ReadAllLines($verFile)) {
                    if (-not [string]::IsNullOrWhiteSpace($verLine)) { $verRaw = $verLine.Trim(); break }
                }
                $verToken = ($verRaw -split '\s+')[0]
                if ($verToken.StartsWith('v')) { $verToken = $verToken.Substring(1) }
                if (-not [string]::IsNullOrEmpty($verToken) -and $verToken -cne $ver) {
                    $script:engineIdStatus = 'mismatched'
                    return
                }
            }
        } catch {
            # An unreadable VERSION is not itself an identity failure; the
            # record checks above already passed.
        }
    }
    $script:engineIdStatus = 'ok'
}

function Check-EngineIdentity {
    # Only courier installs carry engine.json. Git installs keep the version
    # row's git drift verdict; no extra row is emitted for them.
    if (-not $script:courierInstall) { return }
    Read-EngineIdentity
    switch ($script:engineIdStatus) {
        'ok' {
            Emit 'engine-identity' 'OK' "courier archive provenance: version $($script:engineIdVersion), release_tag $($script:engineIdTag), tarball_sha256 $($script:engineIdSha) (recorded install-time digest of the verified release tarball; a tarball cannot carry its own hash, so OK is not an independent archive check unless PK_DOCTOR_ENGINE_ID_EXPECTED_SHA pins it; extracted-file drift inside .promptkit is unmeasured)" '-'
        }
        'missing' {
            Emit 'engine-identity' 'MISSING' 'courier install (.promptkit/engine.json absent): archive provenance unmeasured; tarball identity unknown' 'Reinstall or update with the courier (npx promptkit-os@latest --update) to write .promptkit/engine.json'
        }
        'malformed' {
            $dispVer = if ([string]::IsNullOrEmpty($script:engineIdVersion)) { '<missing>' } else { $script:engineIdVersion }
            $dispSha = if ([string]::IsNullOrEmpty($script:engineIdSha)) { '<missing>' } else { $script:engineIdSha }
            Emit 'engine-identity' 'INCOMPLETE' "courier identity record malformed (version '$dispVer', tarball_sha256 '$dispSha'): archive provenance unverified" 'Reinstall or update with the courier to rewrite .promptkit/engine.json'
        }
        'mismatched' {
            Emit 'engine-identity' 'DIVERGED' "courier identity mismatch: engine.json version $($script:engineIdVersion) release_tag $($script:engineIdTag) tarball_sha256 $($script:engineIdSha) disagrees with the installed stamp, .promptkit/VERSION, or PK_DOCTOR_ENGINE_ID_EXPECTED_SHA; archive provenance unverified" 'Reinstall or update with the courier to rewrite .promptkit/engine.json'
        }
        default {
            Emit 'engine-identity' 'INCOMPLETE' 'courier identity record unreadable: archive provenance unverified' 'Reinstall or update with the courier to rewrite .promptkit/engine.json'
        }
    }
}

function Check-Version {
    if (-not (Test-Path -LiteralPath (Join-Path $engineDir '.git'))) {
        $script:courierInstall = $true
    }
    if ([string]::IsNullOrEmpty($stampVer) -or [string]::IsNullOrEmpty($stampSha)) {
        if ($script:courierInstall -and $Release) {
            $assetCheck = Test-LocalManifestAssetHash
            Emit 'version' 'PARTIAL(not-a-git-install)' "no .git in engine dir (courier install) and no Engine: <ver> (<sha>) stamp in any installed host directive; git drift and engine identity are unverified ($($assetCheck.Reason))" 'Re-run the installer to stamp the engine identity and use a git-backed install or provide a verified release asset'
            return
        }
        Emit 'version' 'SKIP(no engine stamp)' 'no Engine: <ver> (<sha>) stamp in any installed host directive' 'Re-run the installer to stamp the engine identity'
        return
    }
    if ($script:courierInstall) {
        if ($Release) {
            $assetCheck = Test-LocalManifestAssetHash
            if ($assetCheck.Verified) {
                # Issue #901 wording clarity: manifest-hash-verified checks the
                # CONSUMER PROJECT's release artifact (asset_sha256 in the
                # project's release manifest). It is not engine provenance;
                # the engine identity is the engine-identity row above.
                Emit 'version' 'SKIP(not-a-git-install: manifest-hash-verified)' "no .git in engine dir (courier install); git drift is unmeasured, but local release asset $($assetCheck.AssetPath) matches manifest asset_sha256 (consumer release asset verified; engine archive provenance is reported separately in the engine-identity row)" 'Git version drift cannot be measured on a courier install; verify consumer releases via manifest and asset SHA-256 (not engine provenance)'
            } else {
                Emit 'version' 'PARTIAL(not-a-git-install)' "no .git in engine dir (courier install); git drift is unmeasured and no local manifest asset hash was verified ($($assetCheck.Reason))" 'Provide the local release asset matching docs/releases/<version>.json asset_path/asset_sha256 or run from a git checkout'
            }
            return
        }
        Emit 'version' 'SKIP(not-a-git-install)' 'no .git in engine dir (courier install)' 'Version comes from the release tarball; no git drift to measure'
        return
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Emit 'version' 'SKIP(shallow-or-offline)' 'git unavailable' 'Install git to enable engine drift checks'
        return
    }
    $shallowRaw = ((Invoke-LocalGit -Dir $engineDir @('rev-parse', '--is-shallow-repository')) | Out-String).Trim()
    if ($script:gitStatus -ne 0 -or $shallowRaw -ne 'false') {
        Emit 'version' 'SKIP(shallow-or-offline)' 'shallow or offline checkout' 'Fetch full history (git fetch --unshallow) to check drift'
        return
    }
    $upstream = Resolve-Upstream
    if ([string]::IsNullOrEmpty($upstream)) {
        Emit 'version' 'SKIP(shallow-or-offline)' 'upstream ref unresolved' 'Resolve origin/main (or the engine default branch) to enable drift checks'
        return
    }
    $null = Invoke-LocalGit -Dir $engineDir @('merge-base', '--is-ancestor', 'HEAD', $upstream)
    $mb = $script:gitStatus
    if ($mb -eq 1) {
        # HEAD is not an ancestor of upstream. That is either an engine strictly
        # AHEAD of upstream (every PR branch) or one that has genuinely diverged,
        # and a single is-ancestor call cannot tell them apart. Probe the reverse
        # direction: when upstream IS an ancestor of HEAD the engine is strictly
        # ahead, has nothing to reconcile, and is not drift.
        $null = Invoke-LocalGit -Dir $engineDir @('merge-base', '--is-ancestor', $upstream, 'HEAD')
        $rev = $script:gitStatus
        if ($rev -eq 0) {
            Emit 'version' 'OK' "engine $stampVer ($stampSha) current" '-'
            return
        }
        if ($rev -ne 1) {
            Emit 'version' 'SKIP(shallow-or-offline)' "merge-base returned unexpected status $rev" 'Resolve the upstream ref and re-run'
            return
        }
        Emit 'version' 'DIVERGED' "engine $stampVer diverged from $upstream" 'Reconcile the engine checkout with upstream manually; doctor never fetches or resets'
        return
    }
    if ($mb -ne 0) {
        Emit 'version' 'SKIP(shallow-or-offline)' "merge-base returned unexpected status $mb" 'Resolve the upstream ref and re-run'
        return
    }
    $countRaw = ((Invoke-LocalGit -Dir $engineDir @('rev-list', '--count', "HEAD..$upstream")) | Out-String).Trim()
    if ($script:gitStatus -ne 0 -or [string]::IsNullOrEmpty($countRaw)) {
        Emit 'version' 'SKIP(shallow-or-offline)' 'rev-list failed' 'Resolve the upstream ref and re-run'
        return
    }
    $count = [int]$countRaw
    if ($count -gt 0) {
        Emit 'version' "STALE(+$count)" "engine $stampVer is $count commit(s) behind $upstream" 'Offer pk:sync upgrade (read-only doctor never upgrades)'
    } else {
        Emit 'version' 'OK' "engine $stampVer ($stampSha) current" '-'
    }
}

# --- Check 2b: branch freshness (Issue #834) ------------------------------
# Read-only staleness of the project checkout's current branch against its
# configured upstream, using only `rev-parse` and `rev-list` (the doctor
# allowlist). This reads the local tracking ref and never fetches: a stale
# tracking ref can under-report behindness, never invent it. The row exists so
# pk:checkpoint can refuse to write docs/STATE.md from a stale base.
function Resolve-ProjectRemoteDefaultBranch {
    $sym = ((Invoke-LocalGit -Dir $KitRoot @('symbolic-ref', '-q', 'refs/remotes/origin/HEAD')) | Out-String).Trim()
    if ($script:gitStatus -eq 0 -and -not [string]::IsNullOrEmpty($sym)) {
        $null = Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--verify', '--quiet', "$sym^{commit}")
        if ($script:gitStatus -eq 0) {
            if ($sym.StartsWith('refs/remotes/')) { return $sym.Substring('refs/remotes/'.Length) }
            return $sym
        }
    }
    foreach ($candidate in @('origin/main', 'origin/master', 'upstream/main', 'upstream/master')) {
        $null = Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--verify', '--quiet', "$candidate^{commit}")
        if ($script:gitStatus -eq 0) { return $candidate }
    }
    return ''
}

function Check-BranchFreshness {
    $null = Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--git-dir')
    if ($script:gitStatus -ne 0) {
        if ($Release) {
            Emit 'branch-freshness' 'INCOMPLETE(no-upstream)' 'not a git checkout, so there is no upstream or remote default branch to compare' 'Run pk:doctor --release inside a git checkout with a configured upstream or remote default branch'
        } else {
            Emit 'branch-freshness' 'SKIP(no-upstream)' 'not a git checkout, so there is no upstream to compare' 'Run pk:checkpoint from the project checkout or work inside git'
        }
        return
    }
    $null = Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--verify', '--quiet', 'HEAD')
    if ($script:gitStatus -ne 0) {
        if ($Release) {
            Emit 'branch-freshness' 'INCOMPLETE(no-upstream)' 'the project branch has no commits yet, so it has no upstream or remote default branch' 'Commit the initial project state and configure an upstream before running --release'
        } else {
            Emit 'branch-freshness' 'SKIP(no-upstream)' 'the project branch has no commits yet, so it has no upstream' 'Commit the initial project state before comparing against an upstream'
        }
        return
    }
    $branch = ((Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--abbrev-ref', 'HEAD')) | Out-String).Trim()
    if ($script:gitStatus -ne 0 -or [string]::IsNullOrEmpty($branch) -or $branch -eq 'HEAD') {
        if ($Release) {
            Emit 'branch-freshness' 'INCOMPLETE(detached)' 'HEAD is detached, so there is no branch to compare in release mode' 'Check out a branch with a configured upstream (git checkout <branch>) before running --release'
        } else {
            Emit 'branch-freshness' 'SKIP(detached)' 'HEAD is detached, so there is no branch to compare' 'Check out a branch with a configured upstream before a state write'
        }
        return
    }
    $upstream = ((Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{upstream}')) | Out-String).Trim()
    $compareRef = $upstream
    $usedFallback = $false
    if ($script:gitStatus -ne 0 -or [string]::IsNullOrEmpty($upstream)) {
        if (-not $Release) {
            Emit 'branch-freshness' 'SKIP(no-upstream)' "branch $branch has no configured upstream" 'Configure an upstream (git branch --set-upstream-to=<remote>/<branch>) before a state write'
            return
        }
        $fallbackRef = Resolve-ProjectRemoteDefaultBranch
        if ([string]::IsNullOrEmpty($fallbackRef)) {
            Emit 'branch-freshness' 'INCOMPLETE(no-upstream)' "branch $branch has no configured upstream and no remote default branch (origin/HEAD, origin/main, origin/master, upstream/main, upstream/master) was found" 'Configure an upstream (git branch --set-upstream-to=<remote>/<branch>) or fetch the remote default branch before running --release'
            return
        }
        $compareRef = $fallbackRef
        $usedFallback = $true
    }
    $counts = ((Invoke-LocalGit -Dir $KitRoot @('rev-list', '--left-right', '--count', "HEAD...$compareRef")) | Out-String).Trim()
    $parts = $counts -split '\s+'
    if ($script:gitStatus -ne 0 -or $parts.Count -lt 2 -or $parts[0] -notmatch '^[0-9]+$' -or $parts[1] -notmatch '^[0-9]+$') {
        Emit 'branch-freshness' 'INCOMPLETE' "could not compare $branch with $compareRef" 'Re-run pk:doctor and verify the upstream ref exists'
        return
    }
    $ahead = [int]$parts[0]
    $behind = [int]$parts[1]
    if ($behind -gt 0) {
        if ($usedFallback) {
            $detail = "branch $branch has no configured upstream; compared against remote default ${compareRef}: $behind commit(s) behind (remote default fallback; local tracking ref; no fetch was performed)"
            if ($ahead -gt 0) { $detail = "$detail and $ahead commit(s) ahead (diverged)" }
            Emit 'branch-freshness' "STALE(+$behind)" $detail "Merge or rebase onto $compareRef and configure an upstream (git branch --set-upstream-to=$compareRef)"
        } else {
            $detail = "branch $branch is $behind commit(s) behind $compareRef (local tracking ref; no fetch was performed)"
            if ($ahead -gt 0) { $detail = "$detail and $ahead commit(s) ahead (diverged)" }
            Emit 'branch-freshness' "STALE(+$behind)" $detail 'Merge or rebase onto the upstream before writing or archiving docs/STATE.md'
        }
        return
    }
    if ($usedFallback) {
        $detail = "branch $branch has no configured upstream; level with remote default $compareRef (remote default fallback; local tracking ref; no fetch was performed)"
        if ($ahead -gt 0) { $detail = "branch $branch has no configured upstream; $ahead commit(s) ahead of remote default $compareRef (remote default fallback; local tracking ref; no fetch was performed)" }
    } else {
        $detail = "branch $branch is level with $compareRef (local tracking ref; no fetch was performed)"
        if ($ahead -gt 0) { $detail = "branch $branch is $ahead commit(s) ahead of $compareRef (local tracking ref; no fetch was performed)" }
    }
    Emit 'branch-freshness' 'OK' $detail '-'
}

Check-Version
Check-EngineIdentity

Check-BranchFreshness

# --- Check 3: ignore-state ------------------------------------------------
# Three-way status branch from check-harness-security.sh:58-72. `--no-index`
# matches that precedent: it classifies managed paths by the ignore rules that
# apply to them even when they are tracked, which is the question doctor asks.
# exit 0 -> IGNORED(<rule source>); exit 1 -> OK; anything else -> INCOMPLETE.
function Test-IgnoreOne {
    param([string]$Rel)
    $out = @(Invoke-LocalGit -Dir $projectRoot @('check-ignore', '--no-index', '-v', '--', $Rel))
    if ($script:gitStatus -eq 0) {
        $line = if ($out.Count -gt 0) { [string]$out[0] } else { '' }
        $rule = ($line -split "`t")[0]
        if ([string]::IsNullOrEmpty($rule)) { $rule = '(unknown rule)' }
        Emit "ignore:$Rel" "IGNORED($rule)" 'managed path is matched by an ignore rule' 'Un-ignore the managed path if it must be tracked, or keep the intentional ignore'
    } elseif ($script:gitStatus -eq 1) {
        Emit "ignore:$Rel" 'OK' 'not ignored' '-'
    } else {
        Emit "ignore:$Rel" 'INCOMPLETE' "git check-ignore returned unexpected status $($script:gitStatus)" 'Investigate why git could not classify the path'
    }
}

function Check-IgnoreState {
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot '.git'))) {
        if ($engineOutsideProject) {
            Emit "ignore:$engineRelpath" 'SKIP(engine outside project root)' '-' '-'
        } else {
            Emit "ignore:$engineRelpath" 'SKIP(not-a-git-install)' 'no .git in project root (courier install)' 'Ignore state is not measurable without a git repository'
        }
        Emit 'ignore:PROMPTKIT.md' 'SKIP(not-a-git-install)' 'no .git in project root (courier install)' '-'
        Emit 'ignore:docs' 'SKIP(not-a-git-install)' 'no .git in project root (courier install)' '-'
        return
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        if ($engineOutsideProject) {
            Emit "ignore:$engineRelpath" 'SKIP(engine outside project root)' '-' '-'
        } else {
            Emit "ignore:$engineRelpath" 'SKIP(git unavailable)' 'git unavailable' 'Install git to inspect ignore state'
        }
        return
    }
    if ($engineOutsideProject) {
        Emit "ignore:$engineRelpath" 'SKIP(engine outside project root)' '-' '-'
    } else {
        Test-IgnoreOne $engineRelpath
    }
    Test-IgnoreOne 'PROMPTKIT.md'
    Test-IgnoreOne 'docs'
    foreach ($hrel in $installedHosts) { Test-IgnoreOne $hrel }
}

function Check-Submodule {
    # Issue #667: a `.promptkit` installed as a git submodule is recorded in the
    # index as a gitlink (mode 160000). Without a matching `.gitmodules` mapping
    # a fresh `git clone` materializes an EMPTY `.promptkit/` (its scripts are
    # absent), so a CI gate that runs kit scripts fails unreproducibly while the
    # original checkout keeps working. Recovery is non-obvious (`git submodule
    # add` refuses the existing path), so the doctor names the exact repair.
    # Purely read-only: `git rev-parse` and `git ls-files` plus a file read.
    if ($engineOutsideProject) {
        Emit 'submodule' 'SKIP(engine outside project)' 'the engine directory is not tracked under the project root' '-'
        return
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Emit 'submodule' 'SKIP(git unavailable)' 'git is not on PATH' 'Install git to enable submodule registration checks'
        return
    }
    $toplevel = $null
    $probe = Invoke-LocalGit -Dir $projectRoot -GitArgs @('rev-parse', '--show-toplevel')
    if ($script:gitStatus -eq 0 -and $probe) { $toplevel = ($probe | Select-Object -First 1) }
    if ([string]::IsNullOrWhiteSpace($toplevel)) {
        Emit 'submodule' 'SKIP(no git repo)' 'the project root is not inside a git work tree' '-'
        return
    }
    $toplevel = $toplevel.Trim()
    # git prints Windows toplevels with forward slashes and a runner TEMP path may
    # hold 8.3 short names, so a string StartsWith against a backslash-joined
    # prefix is always false on Windows (every N8 became SKIP(engine outside
    # repo)). Resolve both sides through the filesystem and derive the engine
    # path with GetRelativePath so separator or short-name forms cannot skew it.
    $engineFromTop = $null
    try {
        $engineFull = [System.IO.Path]::GetFullPath((Resolve-Path -LiteralPath $engineDir -ErrorAction Stop).ProviderPath)
        $topFull = [System.IO.Path]::GetFullPath((Resolve-Path -LiteralPath $toplevel -ErrorAction Stop).ProviderPath)
        $rel = [System.IO.Path]::GetRelativePath($topFull, $engineFull)
        if ($rel -eq '.') {
            $engineFromTop = '.'
        } elseif ($rel -ne '' -and -not $rel.StartsWith('..')) {
            $engineFromTop = $rel -replace '\\', '/'
        }
    } catch { $engineFromTop = $null }
    if (-not $engineFromTop) {
        Emit 'submodule' 'SKIP(engine outside repo)' 'the engine directory is outside this git work tree' '-'
        return
    }
    $entry = $null
    $probe = Invoke-LocalGit -Dir $toplevel -GitArgs @('ls-files', '-s', '--', $engineFromTop)
    if ($script:gitStatus -eq 0 -and $probe) { $entry = ($probe | Select-Object -First 1) }
    $mode = if ($entry) { ($entry -split '\s+')[0] } else { '' }
    if ($mode -ne '160000') {
        Emit 'submodule' 'SKIP(not a submodule install)' 'the engine directory is not recorded as a gitlink (mode 160000)' '-'
        return
    }
    $gitmodules = Join-Path $toplevel '.gitmodules'
    $mapped = $false
    if (Test-Path -LiteralPath $gitmodules -PathType Leaf) {
        # Split on the first '=' and trim both sides so every valid git syntax
        # (path=.promptkit, tab indentation, extra spaces) maps like the .sh twin.
        foreach ($line in (Get-Content -LiteralPath $gitmodules)) {
            $eq = $line.IndexOf('=')
            if ($eq -lt 0) { continue }
            $key = $line.Substring(0, $eq).Trim()
            $val = $line.Substring($eq + 1).Trim()
            if ($key -eq 'path' -and $val -eq $engineFromTop) { $mapped = $true; break }
        }
    }
    if ($mapped) {
        Emit 'submodule' 'OK' "gitlink $engineFromTop is mapped in .gitmodules" '-'
        return
    }
    Emit 'submodule' 'MISSING(.gitmodules)' "gitlink $engineFromTop has no .gitmodules mapping; a fresh clone materializes an empty engine" "Run: git rm --cached $engineFromTop && git submodule add <repo-url> $engineFromTop, then commit the .gitmodules mapping"
}

Check-IgnoreState
Check-Submodule

# --- Check 4: docs-drift --------------------------------------------------
# Three-store precedence (protocols/context-sync.md §3.2): the Task Record at
# docs/tasks/<task-id>.md is canonical, STATE.md §3A is a synchronized
# projection that must not override it, and a harness handoff store is
# reference-only and can NEVER introduce a DIVERGED verdict. Every required
# shared field is accounted for: concrete matches count toward coverage,
# missing or placeholder values are named as gaps, and concrete disagreements
# are DIVERGED. OK(N/N) requires every required shared field to be concrete
# and matching; fewer matches report PARTIAL(n/N), which is advisory by
# default and fails closed under -Strict/-Release (#885). Any absent store
# degrades to SKIP(<reason>) and never fails the run.
# Shared fields derived from the shipped state-tracker-template.md section 3A
# and the shipped execution-task-record-template.md. Each entry is
# "<3A label>|<Task Record label>|<class>". Owner is projected as "Owner /
# Current Actor" in 3A and "Current Actor" in the Task Record (the live-actor
# field; the record's "Owner / Actor" header field is the assignment, not the
# projection). No invented fields. The pair list AND the class assignment are
# identical in check-doctor.sh, validate-execution-control.sh, and
# validate-execution-control.ps1 — enforced by
# scripts/tests/run-projection-parity-tests.sh / .ps1 (#669).
# Classes (#671): machine = byte-exact after extraction; prose = normalized
# (all leading/trailing backticks stripped, internal whitespace runs collapsed)
# so 3A prose may reflow without diverging.
# Asymmetric labels (#824): when a 3A label maps to a differently named Task
# Record label, the detail and remediation name both sides so an operator does
# not hunt for a field that is spelled differently in the other store. The
# DIVERGED status token itself is unchanged.
$sharedProjectionFields = @(
    'Task ID|Task ID|machine',
    'Execution State|Execution State|machine',
    'Active Task Pointer|Active Task Pointer|machine',
    'Next Action|Next Action|prose',
    'Owner / Current Actor|Current Actor|machine',
    'Ceremony Level|Ceremony Level|level',
    'Specification|Specification|prose',
    'Execution Scope|Execution Scope|prose',
    'Start Time|Start Time|machine',
    'Mapped `pk:tasks` Status|Mapped `pk:tasks` Status|machine'
)

function Get-ProjectionField {
    param([string]$Text, [string]$Label)
    $m = [regex]::Match($Text, "(?m)^- \*\*$([regex]::Escape($Label))\*\*:[ \t]*(.*)$")
    if (-not $m.Success) { return '' }
    return $m.Groups[1].Value.Trim().Trim('`').Trim()
}

function Get-FieldLabelPair {
    # Prints "<3A label><TAB><Task Record label>" when the two names differ.
    param([string]$Label)
    foreach ($pair in $sharedProjectionFields) {
        $parts = $pair.Split('|')
        if ($parts[0] -ne $Label) { continue }
        if ($parts[0] -eq $parts[1]) { return $null }
        return "$($parts[0])`t$($parts[1])"
    }
    return $null
}

function ConvertTo-NormalizedProse {
    # Prose-class normalization (#671): strip every leading/trailing backtick,
    # collapse internal whitespace runs to single spaces, then trim.
    param([string]$Value)
    $v = $Value.Trim('`')
    $v = [regex]::Replace($v, '\s+', ' ')
    return $v.Trim()
}

function Get-ParsedCeremonyLevel {
    # Level-class normalization (#668): records and projections may name the
    # same ceremony level with different vocabularies ("Level 2 (Controlled)"
    # vs "Level 2 (Controlled Work)" vs "L2" vs "2"); compare the parsed digit,
    # with the raw strings kept as the fallback when either side is not
    # parseable. Same token grammar as validate-execution-control.ps1's
    # Get-ParsedCeremonyLevel (PowerShell -match is case-insensitive).
    param([AllowEmptyString()][string]$Value)
    $v = [regex]::Replace($Value, '\s+', ' ').Trim()
    if ($v -eq '') { return '' }
    if ($v -match '^(0|level\s*0|l0)([^0-9]|$)') { return '0' }
    if ($v -match '^(1|level\s*1|l1)([^0-9]|$)') { return '1' }
    if ($v -match '^(2|level\s*2|l2)([^0-9]|$)') { return '2' }
    if ($v -match '^(3|level\s*3|l3)([^0-9]|$)') { return '3' }
    return 'invalid'
}

function Test-Placeholder {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $true }
    if ($Value -eq '-' -or $Value -eq 'not tracked') { return $true }
    if ($Value.Contains('<task-id>')) { return $true }
    $first = $Value.Substring(0, 1)
    if ($first -eq '[' -or $first -eq '<') { return $true }
    return $false
}

# A Task ID may only become a path segment when it matches the canonical
# grammar validate-execution-control.ps1 enforces: the legacy date-prefixed
# form or the modern slug form. Template prose and free text must never reach
# docs/tasks/<id>.md even when they do not read as placeholders. -cmatch keeps
# the comparison case-sensitive like the bash twin's =~.
function Test-CanonicalTaskId {
    param([string]$Value)
    if ($Value -cmatch '^TASK-[0-9]{4}-[0-9]{2}-[0-9]{2}-[a-z0-9][a-z0-9-]*$') { return $true }
    if ($Value -cmatch '^TASK-[a-z0-9]+(-[a-z0-9]+)*$') { return $true }
    return $false
}

function Check-DocsDrift {
    $totalFields = $sharedProjectionFields.Count
    $stateFile = Join-Path $kitRoot 'docs/STATE.md'
    if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf)) {
        Emit 'docs-drift' 'SKIP(no STATE.md)' "no docs/STATE.md (coverage=0/$totalFields)" 'Create docs/STATE.md to enable the projection comparison'
        return
    }
    $stateText = Get-Content -LiteralPath $stateFile -Raw
    $sectionMatch = [regex]::Match($stateText, '(?ms)^##\s+3A\.(.*?)(?=^##\s|\z)')
    $section = if ($sectionMatch.Success) { $sectionMatch.Groups[1].Value } else { '' }
    if ([string]::IsNullOrWhiteSpace($section)) {
        Emit 'docs-drift' 'SKIP(no execution-control projection)' "docs/STATE.md has no section 3A (coverage=0/$totalFields)" 'Populate 3A when using Controlled Work'
        return
    }
    $taskId = Get-ProjectionField $section 'Task ID'
    $taskRecord = Get-ProjectionField $section 'Task Record'
    if ((Test-Placeholder $taskRecord) -and (Test-Placeholder $taskId)) {
        Emit 'docs-drift' 'SKIP(no task record)' "no canonical Task Record referenced (no handoff.md and no Task Record) (coverage=0/$totalFields)" 'Create docs/tasks/<task-id>.md for Controlled Work'
        return
    }
    $recRel = $taskRecord
    if ((Test-Placeholder $recRel) -and -not (Test-Placeholder $taskId)) {
        if (Test-CanonicalTaskId $taskId) {
            $recRel = "docs/tasks/$taskId.md"
        } else {
            Emit 'docs-drift' 'SKIP(no task record)' "no canonical Task Record referenced (Task ID is not a canonical task identifier) (coverage=0/$totalFields)" 'Create docs/tasks/<task-id>.md for Controlled Work'
            return
        }
    }
    if ((Test-Placeholder $recRel) -or $recRel.StartsWith('/') -or $recRel.Contains('..')) {
        Emit 'docs-drift' 'SKIP(no task record)' "canonical Task Record path is absent or unusable (coverage=0/$totalFields)" 'Create docs/tasks/<task-id>.md for Controlled Work'
        return
    }
    $recPath = Join-Path $kitRoot $recRel
    if (-not (Test-Path -LiteralPath $recPath -PathType Leaf) -or -not (Test-FileReadable $recPath)) {
        Emit 'docs-drift' 'SKIP(no task record)' "canonical Task Record not found at $recRel (coverage=0/$totalFields)" 'Create the referenced Task Record or fix its path'
        return
    }
    $recText = Get-Content -LiteralPath $recPath -Raw
    $diffCount = 0
    $diffJoined = ''
    $gapJoined = ''
    $recordConcrete = $false
    $hints = ''
    $remedies = ''
    $compared = 0
    $matched = 0
    $concrete3a = $false
    $missingLabels = @()
    $missingDetail = ''
    foreach ($pair in $sharedProjectionFields) {
        $parts = $pair.Split('|')
        $pLabel = $parts[0]
        $rLabel = $parts[1]
        $class = $parts[2]
        $pVal = Get-ProjectionField $section $pLabel
        $rVal = Get-ProjectionField $recText $rLabel
        if ($class -eq 'prose') {
            $pVal = ConvertTo-NormalizedProse $pVal
            $rVal = ConvertTo-NormalizedProse $rVal
        } elseif ($class -eq 'level') {
            $pParse = Get-ParsedCeremonyLevel $pVal
            $rParse = Get-ParsedCeremonyLevel $rVal
            if ($pParse -ne '' -and $rParse -ne '' -and $pParse -ne 'invalid' -and $rParse -ne 'invalid') {
                $pVal = $pParse
                $rVal = $rParse
            }
        }
        if (-not (Test-Placeholder $pVal)) { $concrete3a = $true }
        if (-not (Test-Placeholder $rVal)) { $recordConcrete = $true }
        if ((Test-Placeholder $pVal) -or (Test-Placeholder $rVal)) {
            if ([string]::IsNullOrEmpty($pVal) -and [string]::IsNullOrEmpty($rVal)) {
                $gapItem = "$pLabel (missing in both stores)"
            } elseif ([string]::IsNullOrEmpty($pVal)) {
                $gapItem = "$pLabel (missing in STATE 3A)"
            } elseif ([string]::IsNullOrEmpty($rVal)) {
                $gapItem = "$rLabel (missing in Task Record)"
            } elseif (Test-Placeholder $pVal) {
                $gapItem = "$pLabel (placeholder in STATE 3A)"
            } else {
                $gapItem = "$rLabel (placeholder in Task Record)"
            }
            if ($gapJoined) { $gapJoined += '; ' }
            $gapJoined += $gapItem
            if (Test-Placeholder $rVal) {
                $missingLabels += $rLabel
                if ($missingDetail) { $missingDetail += ', ' }
                $missingDetail += '`' + $rLabel + '`'
            }
            continue
        }
        $compared++
        if ($pVal -ne $rVal) {
            $diffCount++
            if ($diffJoined) { $diffJoined += '; ' }
            $diffJoined += $pLabel
            $pairLabels = Get-FieldLabelPair $pLabel
            if ($pairLabels) {
                $labelParts = $pairLabels.Split("`t")
                $pLabelName = $labelParts[0]
                $rLabelName = $labelParts[1]
                if ($hints) { $hints += '; ' }
                $hints += "STATE 3A `"$pLabelName`" maps to Task Record `"$rLabelName`""
                if ($remedies) { $remedies += ' ' }
                $remedies += "Copy the record's `"$rLabelName`" value into 3A's `"$pLabelName`"."
            }
        } else {
            $matched++
        }
    }
    if ($diffCount -gt 0) {
        $detail = "projection disagrees with the canonical Task Record on $diffJoined (coverage=$compared/$totalFields matched=$matched/$totalFields diverged=$diffCount)"
        if ($gapJoined) { $detail += "; gaps: $gapJoined" }
        if ($hints) { $detail += " — $hints" }
        $remediation = 'Reconcile 3A to the Task Record (the Task Record is authoritative).'
        if ($remedies) { $remediation += " $remedies" }
        Emit 'docs-drift' "DIVERGED($compared/${totalFields}: $diffJoined)" $detail $remediation
    } elseif ($compared -eq $totalFields) {
        Emit 'docs-drift' "OK($compared/$totalFields)" "projection agrees with the canonical Task Record on all $totalFields required shared fields (coverage=$compared/$totalFields)" '-'
    } elseif ($concrete3a -and -not $recordConcrete) {
        if (-not $missingDetail) { $missingDetail = 'no canonical label is present' }
        Emit 'docs-drift' 'INCOMPLETE(no comparable labels)' "STATE 3A carries concrete projection values but the Task Record exposes none of the canonical headers: $missingDetail (coverage=$compared/$totalFields)" "Align the Task Record headers to the canonical labels ($missingDetail); label aliases are not supported."
    } elseif (-not $concrete3a) {
        Emit 'docs-drift' 'SKIP(no comparable field)' "no shared field has concrete values in STATE 3A (coverage=$compared/$totalFields)" 'Populate the 3A projection and the Task Record with concrete, aligned values'
    } else {
        Emit 'docs-drift' "PARTIAL($compared/$totalFields)" "projection covers $compared of $totalFields required shared fields; gaps: $gapJoined (coverage=$compared/$totalFields)" "Populate the missing or placeholder shared fields in both stores so coverage reaches $totalFields/$totalFields; -Strict/-Release fails closed on partial coverage."
    }
}

Check-DocsDrift

# --- Check 4b: state freshness & size guard (Issue #791) -------------------
# Bounded live-projection guard. Measures docs/STATE.md in lines and in the
# repository's token convention ((bytes + 2) / 4), then compares against the
# optional `state-guard: lines=.. tokens=.. commits=..` declaration in
# PROMPTKIT.md (defaults 500 / 6000 / 25; `off` disables the row). Staleness is
# the number of commits since the last commit that touched docs/STATE.md,
# computed with rev-list only. A half that cannot be measured degrades to SKIP,
# never to OK.
function Get-StateGuardNumber {
    param([string]$Key, [int]$Fallback)
    $pattern = '(^|\s)' + [regex]::Escape($Key) + '=([0-9]+)(\s|$)'
    $m = [regex]::Match($script:stateGuardLine, $pattern)
    if ($m.Success) { return [int]$m.Groups[2].Value }
    return $Fallback
}

# Deterministic eligibility for the checkpoint rollover contract (#835, #926):
# counts both eligible entries and maximal contiguous archival blocks across:
#   - Section 2: checked tasks (- [x] / - [X])
#   - Section 5: explicitly checked resolved blockers (- [x] / - [X] only)
#   - Section 8: valid Gregorian YYYY-MM-DD rows (0001-9999) beyond the 10
#     newest individual rows ordered by (date DESC, line DESC), with
#     case-insensitive [ACTIVE] rows protected additionally
#   - Section 9: valid Gregorian YYYY-MM-DD date-prefix rows (followed by
#     end-of-cell or whitespace) with (newest_ord - ord) > 30, anchored to
#     Section 9's newest valid date (independent of Section 8 and wall clock)
# HTML comments and fenced code blocks are ignored while preserving physical
# line numbers for contiguous-block detection.
function ConvertTo-GregorianOrdinal {
    param([string]$IsoDate)
    if ($IsoDate -notmatch '^([0-9]{4})-([0-9]{2})-([0-9]{2})$') { return $null }
    $y = [int]$matches[1]; $m = [int]$matches[2]; $d = [int]$matches[3]
    if ($y -lt 1 -or $y -gt 9999 -or $m -lt 1 -or $m -gt 12 -or $d -lt 1) { return $null }
    $isLeap = (($y % 4 -eq 0) -and (($y % 100 -ne 0) -or ($y % 400 -eq 0)))
    $dim = if ($m -eq 2) { if ($isLeap) { 29 } else { 28 } } elseif ($m -in @(4, 6, 9, 11)) { 30 } else { 31 }
    if ($d -gt $dim) { return $null }
    $yy = $y; $mm = $m
    if ($mm -le 2) { $yy--; $mm += 12 }
    $era = [int][math]::Floor($yy / 400)
    $yoe = $yy - $era * 400
    $doy = [int][math]::Floor((153 * ($mm - 3) + 2) / 5) + $d - 1
    $doe = $yoe * 365 + [int][math]::Floor($yoe / 4) - [int][math]::Floor($yoe / 100) + $doy
    return [int]($era * 146097 + $doe - 719468)
}

function Split-StateTableRow {
    param([string]$RawLine)
    $t = $RawLine.Trim(" `t")
    if ($t.Length -lt 2 -or $t[0] -ne '|') { return $null }
    $cells = [System.Collections.Generic.List[string]]::new()
    $sb = [System.Text.StringBuilder]::new()
    $bs = 0; $started = $false; $ended = $false
    for ($i = 0; $i -lt $t.Length; $i++) {
        $ch = $t[$i]
        if ($ch -eq '\') {
            [void]$sb.Append($ch)
            $bs++
        } elseif ($ch -eq '|' -and ($bs % 2) -eq 0) {
            if (-not $started) {
                $started = $true
            } else {
                $cells.Add($sb.ToString())
                [void]$sb.Clear()
            }
            $bs = 0
            if ($i -eq ($t.Length - 1)) { $ended = $true }
        } else {
            [void]$sb.Append($ch)
            $bs = 0
        }
    }
    if (-not $ended -or $sb.Length -gt 0) { return $null }
    return ,$cells.ToArray()
}

function Remove-InlineCommentsToSpace {
    param([string]$Text)
    $out = $Text
    while ($true) {
        $sp = $out.IndexOf('<!--')
        if ($sp -lt 0) { break }
        $after = $out.Substring($sp + 4)
        $ep = $after.IndexOf('-->')
        if ($ep -lt 0) { break }
        $out = $out.Substring(0, $sp) + ' ' + $after.Substring($ep + 3)
    }
    return $out
}

function Measure-ContiguousBlocks {
    param([int[]]$LineNumbers)
    if ($null -eq $LineNumbers -or $LineNumbers.Count -eq 0) { return 0 }
    $blks = 0; $prev = -1
    foreach ($ln in $LineNumbers) {
        if ($blks -eq 0 -or $ln -ne ($prev + 1)) { $blks++ }
        $prev = $ln
    }
    return $blks
}

function Get-StateArchivableStats {
    param([string]$Text)
    $inFence = $false; $fenceChar = ''; $fenceLen = 0
    $inComment = $false
    $sec = 0
    $s2Lines = [System.Collections.Generic.List[int]]::new()
    $s5Lines = [System.Collections.Generic.List[int]]::new()
    $s8Rows = [System.Collections.Generic.List[object]]::new()
    $s9Rows = [System.Collections.Generic.List[object]]::new()

    $lines = $Text -split "\r?\n"
    for ($idx = 0; $idx -lt $lines.Count; $idx++) {
        $lineNum = $idx + 1
        $raw = $lines[$idx]
        if ($inFence) {
            $t = $raw.Trim(" `t")
            if ($t.Length -ge $fenceLen -and $t[0] -eq $fenceChar) {
                $allMatch = $true
                for ($ci = 0; $ci -lt $t.Length; $ci++) {
                    if ($t[$ci] -ne $fenceChar) { $allMatch = $false; break }
                }
                if ($allMatch) { $inFence = $false; $fenceChar = ''; $fenceLen = 0 }
            }
            continue
        }
        if (-not $inComment) {
            $t = $raw.TrimStart(" `t")
            if ($t.StartsWith('```') -or $t.StartsWith('~~~')) {
                $fc = $t[0]
                $fl = 0
                while ($fl -lt $t.Length -and $t[$fl] -eq $fc) { $fl++ }
                $rest = $t.Substring($fl)
                if ($fc -ne '`' -or $rest.IndexOf('`') -lt 0) {
                    $inFence = $true; $fenceChar = $fc; $fenceLen = $fl
                    continue
                }
            }
        }
        # Track multiline HTML comments without concatenating fragments across
        # removed inline comments. Any physical line touched by a multiline
        # comment is skipped conservatively.
        $touchedMl = $false
        $scan = $raw
        if ($inComment) {
            $touchedMl = $true
            $ep = $scan.IndexOf('-->')
            if ($ep -lt 0) { continue }
            $scan = $scan.Substring($ep + 3)
            $inComment = $false
        }
        while ($true) {
            $sp = $scan.IndexOf('<!--')
            if ($sp -lt 0) { break }
            $after = $scan.Substring($sp + 4)
            $ep = $after.IndexOf('-->')
            if ($ep -lt 0) {
                $inComment = $true
                $touchedMl = $true
                break
            }
            $scan = $after.Substring($ep + 3)
        }
        if ($touchedMl) { continue }

        # Match headings and eligibility directly on the raw physical line.
        if ($raw -match '^##[ \t]+2\.') { $sec = 2; continue }
        if ($raw -match '^##[ \t]+5\.') { $sec = 5; continue }
        if ($raw -match '^##[ \t]+8\.') { $sec = 8; continue }
        if ($raw -match '^##[ \t]+9\.') { $sec = 9; continue }
        if ($raw -match '^##[ \t]+')    { $sec = 0; continue }

        if ($sec -eq 2) {
            if ($raw -match '^[ \t]*-[ \t]*\[[xX]\]') { $s2Lines.Add($lineNum) }
        } elseif ($sec -eq 5) {
            if ($raw -match '^[ \t]*-[ \t]*\[[xX]\]') { $s5Lines.Add($lineNum) }
        } elseif ($sec -eq 8) {
            $rowCells = Split-StateTableRow $raw
            if ($null -ne $rowCells -and $rowCells.Count -eq 4) {
                $c1 = $rowCells[0].Trim(" `t")
                $ord = ConvertTo-GregorianOrdinal $c1
                if ($null -ne $ord) {
                    $nonDate = Remove-InlineCommentsToSpace ($rowCells[1] + ' ' + $rowCells[2] + ' ' + $rowCells[3])
                    $isAct = ($nonDate.IndexOf('[active]', [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
                    $s8Rows.Add([pscustomobject]@{ Ord = $ord; Line = $lineNum; Active = $isAct })
                }
            }
        } elseif ($sec -eq 9) {
            $rowCells = Split-StateTableRow $raw
            if ($null -ne $rowCells -and $rowCells.Count -eq 5) {
                $c1 = $rowCells[0].Trim(" `t")
                if ($c1 -match '^([0-9]{4}-[0-9]{2}-[0-9]{2})($|[ \t])') {
                    $ord = ConvertTo-GregorianOrdinal $matches[1]
                    if ($null -ne $ord) {
                        $s9Rows.Add([pscustomobject]@{ Ord = $ord; Line = $lineNum })
                    }
                }
            }
        }
    }

    $entries = $s2Lines.Count + $s5Lines.Count
    $blocks = (Measure-ContiguousBlocks $s2Lines.ToArray()) + (Measure-ContiguousBlocks $s5Lines.ToArray())

    if ($s8Rows.Count -gt 0) {
        $sortedS8 = @($s8Rows | Sort-Object -Property @{ Expression = 'Ord'; Descending = $true }, @{ Expression = 'Line'; Descending = $true })
        $s8Elig = [System.Collections.Generic.List[int]]::new()
        for ($r = 10; $r -lt $sortedS8.Count; $r++) {
            if (-not $sortedS8[$r].Active) { $s8Elig.Add([int]$sortedS8[$r].Line) }
        }
        $s8Elig.Sort()
        $entries += $s8Elig.Count
        $blocks += (Measure-ContiguousBlocks $s8Elig.ToArray())
    }

    if ($s9Rows.Count -gt 0) {
        $newestOrd = $s9Rows[0].Ord
        for ($i = 1; $i -lt $s9Rows.Count; $i++) {
            if ($s9Rows[$i].Ord -gt $newestOrd) { $newestOrd = $s9Rows[$i].Ord }
        }
        $s9Elig = [System.Collections.Generic.List[int]]::new()
        foreach ($row in $s9Rows) {
            if (($newestOrd - $row.Ord) -gt 30) { $s9Elig.Add([int]$row.Line) }
        }
        $entries += $s9Elig.Count
        $blocks += (Measure-ContiguousBlocks $s9Elig.ToArray())
    }

    return [pscustomobject]@{ Entries = $entries; Blocks = $blocks }
}

function Get-StateBloatRemediation {
    param([int]$Eligible)
    if ($Eligible -gt 0) {
        return 'Archive eligible entries to docs/STATE-ARCHIVE.md (pk:checkpoint archival flow; re-measure afterward - if still over guard with 0 eligible, use bounded Section 1 compaction)'
    }
    return 'No archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'
}

function Get-StateWarnRemediation {
    param([int]$Eligible)
    if ($Eligible -gt 0) {
        return 'Run pk:checkpoint to archive eligible entries to docs/STATE-ARCHIVE.md (advisory; only STALE on this row blocks release closeout)'
    }
    return 'No archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'
}

function Get-StateSectionSummary {
    param([byte[]]$RawBytes)
    if ($null -eq $RawBytes -or $RawBytes.Length -eq 0) { return '' }
    $fb = [int64]$RawBytes.Length
    $inFence = $false; $fenceChar = ''; $fenceLen = 0
    $inComment = $false
    $curSec = 0
    $sections = [System.Collections.Generic.List[object]]::new()
    $sections.Add([pscustomobject]@{ Idx = 0; Label = '(preamble)'; Bytes = [int64]0; Lines = [int64]0 })

    $pos = 0
    while ($pos -lt $RawBytes.Length) {
        $start = $pos
        $nlIdx = [Array]::IndexOf($RawBytes, [byte]10, $pos)
        if ($nlIdx -ge 0) {
            $lineBytes = [int64]($nlIdx - $start + 1)
            $textLen = $nlIdx - $start
            $pos = $nlIdx + 1
        } else {
            $lineBytes = [int64]($RawBytes.Length - $start)
            $textLen = [int]$lineBytes
            $pos = $RawBytes.Length
        }
        if ($textLen -gt 0 -and $RawBytes[$start + $textLen - 1] -eq 13) { $textLen-- }
        $raw = if ($textLen -gt 0) { [System.Text.Encoding]::UTF8.GetString($RawBytes, $start, $textLen) } else { '' }
        $canSplit = $true

        $sp = 0
        while ($sp -lt 3 -and $sp -lt $raw.Length -and $raw[$sp] -eq ' ') { $sp++ }
        $t = $raw.Substring($sp)

        if ($inFence) {
            $canSplit = $false
            $t = $t.TrimEnd(" `t")
            if ($t.Length -ge $fenceLen -and $t[0] -eq $fenceChar) {
                $allMatch = $true
                for ($ci = 0; $ci -lt $t.Length; $ci++) {
                    if ($t[$ci] -ne $fenceChar) { $allMatch = $false; break }
                }
                if ($allMatch) { $inFence = $false; $fenceChar = ''; $fenceLen = 0 }
            }
        } else {
            if (-not $inComment) {
                if ($t.StartsWith('```') -or $t.StartsWith('~~~')) {
                    $fc = $t[0]
                    $fl = 0
                    while ($fl -lt $t.Length -and $t[$fl] -eq $fc) { $fl++ }
                    $rest = $t.Substring($fl)
                    if ($fc -ne '`' -or $rest.IndexOf('`') -lt 0) {
                        $inFence = $true; $fenceChar = $fc; $fenceLen = $fl
                        $canSplit = $false
                    }
                }
            }
            if ($canSplit) {
                $touchedMl = $false
                $scan = $raw
                if ($inComment) {
                    $touchedMl = $true
                    $ep = $scan.IndexOf('-->')
                    if ($ep -lt 0) {
                        $canSplit = $false
                    } else {
                        $scan = $scan.Substring($ep + 3)
                        $inComment = $false
                    }
                }
                if ($canSplit) {
                    while ($true) {
                        $sp = $scan.IndexOf('<!--')
                        if ($sp -lt 0) { break }
                        $after = $scan.Substring($sp + 4)
                        $ep = $after.IndexOf('-->')
                        if ($ep -lt 0) {
                            $inComment = $true
                            $touchedMl = $true
                            break
                        }
                        $scan = $after.Substring($ep + 3)
                    }
                    if ($touchedMl) { $canSplit = $false }
                }
            }
        }

        if ($canSplit -and $raw -match '^##[ \t]+([\s\S]*)$') {
            $rawTail = $matches[1]
            $stripped = Remove-InlineCommentsToSpace $rawTail
            $sanitized = [regex]::Replace($stripped, '[\x00-\x1F\x7F]', ' ')
            $lbl = ([regex]::Replace($sanitized, ' +', ' ')).Trim(' ')
            if ([string]::IsNullOrEmpty($lbl)) { $lbl = '(untitled)' }
            $curSec = $sections.Count
            $sections.Add([pscustomobject]@{ Idx = $curSec; Label = $lbl; Bytes = [int64]0; Lines = [int64]0 })
        }

        $sections[$curSec].Bytes += $lineBytes
        $sections[$curSec].Lines += 1
    }

    $nonEmpty = @($sections | Where-Object { $_.Bytes -gt 0 -or $_.Lines -gt 0 } | Sort-Object -Property @{ Expression = 'Bytes'; Descending = $true }, @{ Expression = 'Lines'; Descending = $true }, @{ Expression = 'Idx'; Descending = $false })
    $top = if ($nonEmpty.Count -lt 3) { $nonEmpty.Count } else { 3 }
    $items = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $top; $i++) {
        $s = $nonEmpty[$i]
        $st = [int64][math]::Floor(($s.Bytes + 2) / 4)
        $tenths = [int64][math]::Floor(($s.Bytes * 1000 + [int64][math]::Floor($fb / 2)) / $fb)
        $pct = "{0}.{1}%" -f [int64][math]::Floor($tenths / 10), ($tenths % 10)
        $lword = if ($s.Lines -eq 1) { 'line' } else { 'lines' }
        $items.Add(("{0}: {1} tok ({2}, {3} {4})" -f $s.Label, $st, $pct, $s.Lines, $lword))
    }
    return ($items -join ', ')
}

function Check-StateFreshness {
    $stateFile = Join-Path $kitRoot 'docs/STATE.md'
    if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf)) {
        Emit 'state-freshness' 'SKIP(no STATE.md)' 'no readable docs/STATE.md' 'Create docs/STATE.md to enable the freshness guard'
        return
    }
    if ($script:stateGuardLine -match '^state-guard:\s*(off|disabled)(\s|$)') {
        Emit 'state-freshness' 'SKIP(guard off)' 'state-guard is off in PROMPTKIT.md' 'Remove the off setting to re-enable the freshness guard'
        return
    }
    $maxLines = Get-StateGuardNumber 'lines' 500
    $maxTokens = Get-StateGuardNumber 'tokens' 6000
    $maxCommits = Get-StateGuardNumber 'commits' 25
    try {
        $rawBytes = [System.IO.File]::ReadAllBytes($stateFile)
        $bytes = [int64]$rawBytes.Length
        $stateText = Get-Content -LiteralPath $stateFile -Raw -ErrorAction Stop
    } catch {
        Emit 'state-freshness' 'INCOMPLETE' 'docs/STATE.md could not be measured (read failed)' 'Check file permissions and re-run pk:doctor'
        return
    }
    if ($null -eq $stateText) { $stateText = '' }
    $lineCount = 0
    if ($bytes -gt 0) {
        for ($bi = 0; $bi -lt $rawBytes.Length; $bi++) {
            if ($rawBytes[$bi] -eq 10) { $lineCount++ }
        }
        if ($rawBytes[$rawBytes.Length - 1] -ne 10) { $lineCount++ }
    }
    $tokens = [int64][math]::Floor(($bytes + 2) / 4)
    $commitsSince = $null
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $shaRaw = (Invoke-LocalGit -Dir $kitRoot @('rev-list', '-1', 'HEAD', '--', 'docs/STATE.md') | Out-String).Trim()
        if ($script:gitStatus -eq 0 -and -not [string]::IsNullOrEmpty($shaRaw)) {
            $stateSha = ($shaRaw -split "`n")[0].Trim()
            $countRaw = (Invoke-LocalGit -Dir $kitRoot @('rev-list', '--count', ($stateSha + '..HEAD')) | Out-String).Trim()
            if ($script:gitStatus -eq 0 -and $countRaw -match '^[0-9]+$') { $commitsSince = [int]$countRaw }
        }
    }
    $over = @()
    if ($lineCount -gt $maxLines) { $over += "lines $lineCount > $maxLines" }
    if ($tokens -gt $maxTokens) { $over += "tokens $tokens > $maxTokens" }
    $overText = $over -join '; '
    # Near-guard band (#902): 90%-100% inclusive of either size guard is an
    # advisory WARN. The strict -gt above keeps >100% as the sole blocking
    # bloat verdict, so exactly-at-guard stays WARN, never STALE.
    $near = (($lineCount -le $maxLines -and $lineCount * 10 -ge $maxLines * 9) -or
             ($tokens -le $maxTokens -and $tokens * 10 -ge $maxTokens * 9))
    $tokHeadroom = $maxTokens - $tokens
    $lineHeadroom = $maxLines - $lineCount
    $eligible = 0
    $eligibleBlocks = 0
    $bloatKind = 'irreducible'
    $secSuffix = ''
    $needSizeDiag = ($overText -ne '') -or ($near -and ($null -eq $commitsSince -or $commitsSince -lt $maxCommits))
    if ($needSizeDiag) {
        $stats = Get-StateArchivableStats $stateText
        $eligible = [int]$stats.Entries
        $eligibleBlocks = [int]$stats.Blocks
        if ($eligible -gt 0) { $bloatKind = 'eligible' }
        $secSummary = Get-StateSectionSummary $rawBytes
        if (-not [string]::IsNullOrEmpty($secSummary)) { $secSuffix = "; top section(s): $secSummary" }
    }
    $warnRemediation = Get-StateWarnRemediation $eligible
    if ($null -eq $commitsSince) {
        if ($overText -eq '') {
            if ($near) {
                Emit 'state-freshness' 'WARN(near guard)' "near guard: tokens=$tokens guard=$maxTokens headroom=$tokHeadroom; lines=$lineCount guard=$maxLines headroom=$lineHeadroom; commit staleness unverified (git history unavailable); $eligible archivable entry(ies) in $eligibleBlocks contiguous block(s)$secSuffix; run pk:checkpoint before the guard is exceeded" $warnRemediation
            } else {
                Emit 'state-freshness' 'SKIP(staleness unverified)' "within the size guard ($lineCount lines, $tokens tok); docs/STATE.md has no readable commit history" 'Commit docs/STATE.md or run pk:doctor inside a git repository with history'
            }
        } else {
            Emit 'state-freshness' "STALE(bloat: $bloatKind)" "docs/STATE.md is over the guard: $overText; $eligible archivable entry(ies) in $eligibleBlocks contiguous block(s) under the checkpoint rollover contract$secSuffix; commit history was unavailable for the staleness half" (Get-StateBloatRemediation $eligible)
        }
        return
    }
    if ($commitsSince -ge $maxCommits) {
        $status = if ($overText -ne '') { "STALE(bloat: $bloatKind+$commitsSince)" } else { "STALE(+$commitsSince)" }
        $detail = "docs/STATE.md: $lineCount lines (guard $maxLines), $tokens tok (guard $maxTokens), $commitsSince commits since its last update (guard $maxCommits)"
        if ($overText -ne '') {
            $detail = $detail + " - over: $overText; $eligible archivable entry(ies) in $eligibleBlocks contiguous block(s) under the checkpoint rollover contract$secSuffix"
            Emit 'state-freshness' $status $detail ("Refresh docs/STATE.md with pk:checkpoint. " + (Get-StateBloatRemediation $eligible))
        } else {
            Emit 'state-freshness' $status $detail 'Refresh docs/STATE.md with pk:checkpoint and archive completed entries to docs/STATE-ARCHIVE.md'
        }
        return
    }
    if ($overText -ne '') {
        Emit 'state-freshness' "STALE(bloat: $bloatKind)" "docs/STATE.md is over the guard: $overText ($lineCount lines / $tokens tok; $commitsSince commits since its last update; $eligible archivable entry(ies) in $eligibleBlocks contiguous block(s) under the checkpoint rollover contract$secSuffix)" (Get-StateBloatRemediation $eligible)
        return
    }
    if ($near) {
        Emit 'state-freshness' 'WARN(near guard)' "near guard: tokens=$tokens guard=$maxTokens headroom=$tokHeadroom; lines=$lineCount guard=$maxLines headroom=$lineHeadroom; $commitsSince commits since docs/STATE.md last changed; $eligible archivable entry(ies) in $eligibleBlocks contiguous block(s)$secSuffix; run pk:checkpoint before the guard is exceeded" $warnRemediation
        return
    }
    Emit 'state-freshness' 'OK' "within guard: $lineCount lines / $tokens tok; $commitsSince commits since docs/STATE.md last changed" '-'
}

$script:stateGuardLine = ''
$profilePath = Join-Path $kitRoot 'PROMPTKIT.md'
if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
    try {
        $profileGuardText = Get-Content -LiteralPath $profilePath -Raw -ErrorAction Stop
        $guardMatch = [regex]::Match($profileGuardText, '(?m)^state-guard:[^\n\r]*')
        if ($guardMatch.Success) { $script:stateGuardLine = $guardMatch.Value }
    } catch { }
}
Check-StateFreshness

# --- Check 5: intake provenance (record-path health only, Issue #641) ------
# Deliberately narrow: it verifies that a completed intake names a resolvable
# project-relative Intake Record. It does not verify human approval, assumption
# transitions, or default scope; those remain manual review obligations in
# protocols/discovery-intake.md.
function Get-MachineField {
    param([string]$Text, [string]$Key)
    $found = [regex]::Matches($Text, "(?m)^$([regex]::Escape($Key)):[ \t]*(.*?)[ \t\r]*$")
    if ($found.Count -eq 0) { return '' }
    return $found[$found.Count - 1].Groups[1].Value
}

function Test-IntakePlaceholder {
    param([string]$Value)
    if (Test-Placeholder $Value) { return $true }
    return $Value -in @('N/A', 'n/a', 'None', 'none', 'Not applicable', 'not applicable')
}

# Containment probe. Never throws: an unparseable path is not inside the root,
# and callers must fail closed rather than abort the report.
function Test-PathInsideRoot {
    param([string]$Path)
    try {
        $rootFull = [IO.Path]::GetFullPath($kitRoot).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $full = [IO.Path]::GetFullPath($Path)
        $cmp = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
        return $full.Equals($rootFull, $cmp) -or
            $full.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, $cmp) -or
            $full.StartsWith($rootFull + [IO.Path]::AltDirectorySeparatorChar, $cmp)
    } catch {
        return $false
    }
}

# Filesystem probes that never abort the doctor. A path that cannot be inspected
# is not healthy: callers classify these as not-verified rather than OK.
function Get-ItemSafe {
    param([string]$Path)
    try {
        return (Get-Item -LiteralPath $Path -Force -ErrorAction Stop)
    } catch {
        return $null
    }
}

function Test-LeafSafe {
    param([string]$Path)
    try {
        return (Test-Path -LiteralPath $Path -PathType Leaf -ErrorAction Stop)
    } catch {
        return $false
    }
}

function Test-ContainerSafe {
    param([string]$Path)
    try {
        return (Test-Path -LiteralPath $Path -PathType Container -ErrorAction Stop)
    } catch {
        return $false
    }
}

# Resolve an existing path to its physical location, following parent-directory
# links and final-file reparse points. Throws when a component cannot be
# resolved so callers fail closed instead of treating an unverifiable path as
# inside the project root.
function Resolve-PhysicalItemPath {
    param([string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    $rootPart = [IO.Path]::GetPathRoot($full)
    $separators = [char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $segments = $full.Substring($rootPart.Length).Split($separators, [StringSplitOptions]::RemoveEmptyEntries)
    $current = $rootPart
    foreach ($segment in $segments) {
        $current = Join-Path $current $segment
        $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            $linkTarget = $item.ResolveLinkTarget($true)
            if ($null -eq $linkTarget) { throw "unresolvable reparse point: $current" }
            $current = [IO.Path]::GetFullPath($linkTarget.FullName)
        }
    }
    return [IO.Path]::GetFullPath($current)
}

function Check-Provenance {
    $profilePath = Join-Path $kitRoot 'PROMPTKIT.md'
    try {
        $profileText = [IO.File]::ReadAllText($profilePath)
    } catch {
        # The exit-2 prerequisite normally rejects an unreadable profile first.
        # If it becomes unreadable between that check and this read, fail closed
        # rather than reporting a verdict derived from missing content.
        Emit 'provenance' 'INCOMPLETE' 'intake profile could not be read' 'Make PROMPTKIT.md readable and re-run pk:doctor'
        return
    }
    $statusRaw = Get-MachineField $profileText 'intake-status'
    if ([string]::IsNullOrWhiteSpace($statusRaw)) {
        Emit 'provenance' 'SKIP(no intake-status line)' 'no intake-status declared; resolves to legacy-partial and is never re-interviewed' '-'
        return
    }
    if (Test-IntakePlaceholder $statusRaw) {
        Emit 'provenance' 'SKIP(placeholder intake-status)' 'intake-status is an unfilled placeholder; treated as incomplete' 'Replace the placeholder with a confirmed status'
        return
    }
    $status = $statusRaw.ToLowerInvariant()
    if ($status -eq 'complete') {
        # proceed
    } elseif ($status -in @('unanswered', 'partial', 'legacy-partial')) {
        Emit 'provenance' "SKIP(intake-status: $status)" "intake is $status; not a completed intake" '-'
        return
    } else {
        Emit 'provenance' "SKIP(unrecognized intake-status: $status)" 'unrecognized intake-status resolves to legacy-partial; nothing to verify' 'Use unanswered, partial, legacy-partial, or complete'
        return
    }
    $recRaw = Get-MachineField $profileText 'intake-record'
    if ([string]::IsNullOrWhiteSpace($recRaw)) {
        Emit 'provenance' 'SKIP(no intake-record line)' 'intake-status is complete but intake-record is absent; compatibility advisory for pre-#641 profiles' 'Add intake-record: <project-relative path> and point it at the Intake Record'
        return
    }
    if (Test-IntakePlaceholder $recRaw) {
        Emit 'provenance' 'SKIP(placeholder intake-record)' 'intake-record is an unfilled placeholder' 'Replace it with the project-relative path to the Intake Record'
        return
    }
    # Canonical wrapping: strip exactly one backtick pair. Any other backtick
    # usage is left intact and fails resolution, matching the bash twin.
    $rel = $recRaw.Replace('\', '/')
    if ($rel.Length -ge 2 -and $rel.StartsWith('`') -and $rel.EndsWith('`')) {
        $rel = $rel.Substring(1, $rel.Length - 2)
    }
    # Absolute, drive-qualified, and traversal forms are rejected before the
    # trailing-separator normalization so `/` stays INCOMPLETE instead of
    # degrading to an empty, "not found" value.
    if ($rel.StartsWith('/') -or $rel -match '^[A-Za-z]:' -or $rel.Contains('..')) {
        Emit 'provenance' 'INCOMPLETE' "intake-record is not a project-relative path: $recRaw" 'Use a project-relative path such as docs/specs/YYYY-MM-DD-intake-<project>.md'
        return
    }
    # Trailing separators are not part of a canonical record path; normalize
    # them so `docs/specs/x.md/` and `docs/specs/x.md` classify identically.
    $rel = $rel.TrimEnd('/')
    if ([string]::IsNullOrEmpty($rel)) {
        Emit 'provenance' 'MISSING' "intake-record not found at $rel" 'Create the Intake Record or fix the intake-record path'
        return
    }
    $candidate = $null
    try {
        $candidate = [IO.Path]::GetFullPath((Join-Path $kitRoot $rel))
    } catch {
        $candidate = $null
    }
    if ($null -eq $candidate) {
        Emit 'provenance' 'MISSING' "intake-record not found at $rel" 'Create the Intake Record or fix the intake-record path'
        return
    }
    if (-not (Test-PathInsideRoot $candidate)) {
        Emit 'provenance' 'INCOMPLETE' "intake-record resolves outside the project root: $recRaw" 'Use a project-relative path inside the project root'
        return
    }
    $candidateItem = Get-ItemSafe $candidate
    $resolvedCandidate = $candidate
    if ($null -ne $candidateItem) {
        try {
            $resolvedCandidate = Resolve-PhysicalItemPath $candidate
        } catch {
            Emit 'provenance' 'INCOMPLETE' "intake-record could not be resolved: $recRaw" 'Use a project-relative path that resolves inside the project root'
            return
        }
        if (-not (Test-PathInsideRoot $resolvedCandidate)) {
            Emit 'provenance' 'INCOMPLETE' "intake-record resolves outside the project root: $recRaw" 'Use a project-relative path inside the project root'
            return
        }
        $resolvedParent = Split-Path -Parent $resolvedCandidate
        if ([string]::IsNullOrEmpty($resolvedParent) -or -not (Test-ContainerSafe $resolvedParent)) {
            Emit 'provenance' 'INCOMPLETE' "intake-record could not be resolved: $recRaw" 'Use a project-relative path that resolves inside the project root'
            return
        }
    }
    # An uninspectable path (permission denial, component beyond the platform
    # limit) cannot be verified, so it must never be OK. It classifies as
    # MISSING to match the bash twin's -e/-f outcome.
    if (-not (Test-LeafSafe $resolvedCandidate)) {
        Emit 'provenance' 'MISSING' "intake-record not found at $rel" 'Create the Intake Record or fix the intake-record path'
        return
    }
    # Readability is part of record-path health: a record no tool can read is
    # not a usable provenance link. Bash gates on -r, so this mirrors it.
    if (-not (Test-FileReadable $resolvedCandidate)) {
        Emit 'provenance' 'MISSING' "intake-record is not readable at $rel" 'Make the Intake Record readable or fix the intake-record path'
        return
    }
    Emit 'provenance' 'OK' "intake-record resolves to $rel" '-'
}

Check-Provenance

# --- Check 6: invocation adapters (opt-in, Issue #857) ---------------------
# Read-only, and silent-green on a default install: a clone that never opted in
# has no adapters and this check reports the opt-in as absent rather than failing.
# When adapters are present it verifies the four things a hand edit can break --
# symlink containment, the managed marker, the host's own gate, and that only a
# user-only workflow got an adapter. Byte-exact drift is the installer's job
# (install-invocation-adapters.ps1 -Check), which re-renders from the manifest;
# this check must not duplicate that rendering or it would drift from it.
$script:invocationMarker = '<!-- >>> PROMPTKIT_INVOCATION_ADAPTER >>> -->'

function Get-InvocationManifestRel {
    foreach ($candidate in @('scripts/workflow-invocation-classes.txt', '.promptkit/scripts/workflow-invocation-classes.txt')) {
        if (Test-Path -LiteralPath (Join-Path $kitRoot $candidate) -PathType Leaf) { return $candidate }
    }
    return $null
}

# Returns the user-only workflow names, LC_ALL=C-equivalent sorted. A malformed row
# is ignored here on purpose: scripts/validate-workflow-invocation.mjs is the
# authority that fails closed on a bad manifest, and doctor must not become a
# second, divergent parser.
function Get-InvocationUserOnlyNames {
    param([string]$ManifestPath)
    $names = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) { return @() }
    foreach ($raw in (Get-Content -LiteralPath $ManifestPath -ErrorAction SilentlyContinue)) {
        $line = $raw.Trim()
        if ($line.Length -eq 0) { continue }
        if ($line.StartsWith('#')) { continue }
        $parts = $line.Split('|')
        if ($parts.Length -ne 2) { continue }
        $name = $parts[0].Trim()
        $klass = $parts[1].Trim()
        if ($klass -eq 'user-only') { $names.Add($name) }
    }
    $sorted = $names.ToArray()
    [Array]::Sort($sorted, [StringComparer]::Ordinal)
    return $sorted
}

function Test-InvocationAdapter {
    param([string]$RelativePath, [string]$HostId, [string]$Name, [string]$ManifestRel)
    if (Test-HostPathSymlinked $RelativePath) {
        Emit "invocation:$RelativePath" 'DIVERGED' 'adapter path is or contains a symlink' 'Replace the symlink with a regular directory and file inside the project root'
        return
    }
    $full = Join-Path $kitRoot $RelativePath
    if (-not (Test-HostPathInRoot $full)) {
        Emit "invocation:$RelativePath" 'DIVERGED' 'adapter resolves outside the project root' 'Move the adapter back inside the project root'
        return
    }
    $text = $null
    try { $text = Get-Content -LiteralPath $full -Raw -ErrorAction Stop } catch { $text = $null }
    if ($null -eq $text -or -not $text.Contains($script:invocationMarker)) {
        Emit "invocation:$RelativePath" 'DIVERGED' 'managed marker missing; the file was hand-edited or is not ours' 'Re-run install-invocation-adapters.ps1 -Install, or delete the file if it is yours'
        return
    }
    if ($HostId -eq 'claude' -or $HostId -eq 'cursor') {
        if ($text -notmatch '(?m)^disable-model-invocation:[ \t]*true[ \t]*$') {
            Emit "invocation:$RelativePath" 'DIVERGED' 'disable-model-invocation: true is missing from the frontmatter' 'Re-run install-invocation-adapters.ps1 -Install to restore the host gate'
            return
        }
    } elseif ($HostId -eq 'codex') {
        $policyRel = ($RelativePath -replace '/SKILL\.md$', '') + '/agents/openai.yaml'
        $policyFull = Join-Path $kitRoot $policyRel
        if (-not (Test-Path -LiteralPath $policyFull -PathType Leaf)) {
            Emit "invocation:$RelativePath" 'DIVERGED' 'agents/openai.yaml is missing; the codex gate is not installed' 'Re-run install-invocation-adapters.ps1 -Install to restore the host gate'
            return
        }
        $policyText = $null
        try { $policyText = Get-Content -LiteralPath $policyFull -Raw -ErrorAction Stop } catch { $policyText = $null }
        if ($null -eq $policyText -or $policyText -notmatch '(?m)^[ \t]*allow_implicit_invocation:[ \t]*false[ \t]*$') {
            Emit "invocation:$RelativePath" 'DIVERGED' 'allow_implicit_invocation: false is missing from agents/openai.yaml' 'Re-run install-invocation-adapters.ps1 -Install to restore the host gate'
            return
        }
    }
    if (-not [string]::IsNullOrEmpty($ManifestRel)) {
        $allowed = Get-InvocationUserOnlyNames (Join-Path $kitRoot $ManifestRel)
        if (-not ($allowed -contains $Name)) {
            Emit "invocation:$RelativePath" 'DIVERGED' "adapter exists for a workflow that is not user-only: $Name" 'Remove the adapter; only user-only workflows may be gated this way'
            return
        }
    }
    Emit "invocation:$RelativePath" 'OK' 'managed adapter present and gated' '-'
}

function Check-InvocationAdapters {
    $manifestRel = Get-InvocationManifestRel
    $found = 0
    $hostDirs = [ordered]@{ 'claude' = '.claude/skills'; 'cursor' = '.cursor/skills'; 'codex' = '.agents/skills' }
    foreach ($hostId in $hostDirs.Keys) {
        $dir = $hostDirs[$hostId]
        $dirFull = Join-Path $kitRoot $dir
        # A symlinked skills directory still has to be reported, so probe the
        # directory itself before treating the enumeration as empty.
        if (Test-HostPathSymlinked $dir) {
            $found = $found + 1
            Test-InvocationAdapter $dir $hostId '' $manifestRel
            continue
        }
        if (-not (Test-Path -LiteralPath $dirFull -PathType Container)) { continue }
        foreach ($entry in (Get-ChildItem -LiteralPath $dirFull -Directory -Force -ErrorAction SilentlyContinue)) {
            if (-not $entry.Name.StartsWith('pk-')) { continue }
            $skillRel = "$dir/$($entry.Name)/SKILL.md"
            $skillFull = Join-Path $kitRoot $skillRel
            if (-not (Test-Path -LiteralPath $skillFull -PathType Leaf) -and -not (Test-HostPathSymlinked $skillRel)) { continue }
            $found = $found + 1
            $name = $entry.Name.Substring(3)
            Test-InvocationAdapter $skillRel $hostId $name $manifestRel
        }
    }
    if ($found -eq 0) {
        Emit 'invocation' 'SKIP(opt-in absent)' 'no managed invocation adapters installed; host invocation gating is off' '-'
    }
}

Check-InvocationAdapters

# --- Check 7: release-consistency (Issue #886, -Release only) ---------------
# Read-only release-consistency verdict consuming the #884 consumer release
# manifest (docs/releases/<version>.json + scripts/validate-release-manifest.ps1).
# Compares five surfaces: manifest/status_owners, package_version, git_tag,
# github_release (read-only gh api), and asset_hash. Never writes files, never
# performs network writes, and never auto-tags. Offline / unavailable gh fails
# closed with UNAVAILABLE (exit 1, never green).
function New-ReleaseSurface {
    param([string]$Status, [string]$Expected, [string]$Actual, [string]$Detail)
    return [ordered]@{
        status   = $Status
        expected = $Expected
        actual   = $Actual
        detail   = $Detail
    }
}

function Get-ProjectPackageVersion {
    $pkgJson = Join-Path $kitRoot 'package.json'
    if (Test-Path -LiteralPath $pkgJson -PathType Leaf) {
        try {
            $raw = Get-Content -LiteralPath $pkgJson -Raw -ErrorAction Stop
            $doc = [System.Text.Json.JsonDocument]::Parse($raw)
            try {
                $verProp = [System.Text.Json.JsonElement]::new()
                if ($doc.RootElement.ValueKind -eq [System.Text.Json.JsonValueKind]::Object -and
                    $doc.RootElement.TryGetProperty('version', [ref]$verProp) -and
                    $verProp.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                    $v = $verProp.GetString().Trim()
                    if (-not [string]::IsNullOrEmpty($v)) {
                        return [ordered]@{ Source = 'package.json'; Version = $v }
                    }
                }
            } finally {
                $doc.Dispose()
            }
        } catch { }
    }
    $pyproject = Join-Path $kitRoot 'pyproject.toml'
    if (Test-Path -LiteralPath $pyproject -PathType Leaf) {
        try {
            $inSection = $false
            foreach ($line in @(Get-Content -LiteralPath $pyproject -ErrorAction Stop)) {
                $t = ([string]$line).Trim()
                if ($t -match '^\[(.+)\]$') {
                    $sec = $Matches[1].Trim()
                    $inSection = ($sec -eq 'project' -or $sec -eq 'tool.poetry')
                    continue
                }
                if ($inSection -and $t -match '^version\s*=\s*["'']([^"'']+)["'']') {
                    return [ordered]@{ Source = 'pyproject.toml'; Version = $Matches[1].Trim() }
                }
            }
        } catch { }
    }
    $cargo = Join-Path $kitRoot 'Cargo.toml'
    if (Test-Path -LiteralPath $cargo -PathType Leaf) {
        try {
            $inPkg = $false
            foreach ($line in @(Get-Content -LiteralPath $cargo -ErrorAction Stop)) {
                $t = ([string]$line).Trim()
                if ($t -match '^\[(.+)\]$') {
                    $inPkg = ($Matches[1].Trim() -eq 'package')
                    continue
                }
                if ($inPkg -and $t -match '^version\s*=\s*["'']([^"'']+)["'']') {
                    return [ordered]@{ Source = 'Cargo.toml'; Version = $Matches[1].Trim() }
                }
            }
        } catch { }
    }
    $verFile = Join-Path $kitRoot 'VERSION'
    if (Test-Path -LiteralPath $verFile -PathType Leaf) {
        try {
            foreach ($line in @(Get-Content -LiteralPath $verFile -ErrorAction Stop)) {
                $t = ([string]$line).Trim()
                if (-not [string]::IsNullOrEmpty($t)) {
                    # Strip a single optional leading 'v' so VERSION "v1.2.3" matches manifest "1.2.3".
                    $t = $t -replace '^v', ''
                    return [ordered]@{ Source = 'VERSION'; Version = $t }
                }
            }
        } catch { }
    }
    return [ordered]@{ Source = ''; Version = '' }
}

function Cache-GhResult {
    param([string]$Endpoint, [object]$Result)
    $script:ghCache[$Endpoint] = $Result
    return $Result
}

function Quote-GhProcessArg {
    param([string]$Value)
    return ('"' + $Value.Replace('"', '\"') + '"')
}

function Invoke-GhReadOnlyApi {
    <#
    .SYNOPSIS
    One cached, hard-bounded read-only gh api call. A timeout or launch failure
    is returned as data so the caller can fail the release-github stage closed.
    #>
    param([string]$Endpoint)
    if ($script:ghCache.ContainsKey($Endpoint)) {
        return $script:ghCache[$Endpoint]
    }
    $ghCmd = $env:PK_DOCTOR_GH_CMD
    if ([string]::IsNullOrWhiteSpace($ghCmd)) {
        $cmdObj = Get-Command gh -ErrorAction SilentlyContinue
        if ($null -eq $cmdObj) {
            return (Cache-GhResult $Endpoint ([ordered]@{ Available = $false; ExitCode = 127; Stdout = ''; Stderr = 'gh CLI is not installed or not on PATH' }))
        }
        $ghCmd = $cmdObj.Source
    } elseif (-not (Test-Path -LiteralPath $ghCmd -PathType Leaf)) {
        $cmdObj = Get-Command $ghCmd -ErrorAction SilentlyContinue
        if ($null -eq $cmdObj) {
            return (Cache-GhResult $Endpoint ([ordered]@{ Available = $false; ExitCode = 127; Stdout = ''; Stderr = "configured PK_DOCTOR_GH_CMD not found: $ghCmd" }))
        }
        $ghCmd = $cmdObj.Source
    }
    $timeoutSec = Get-ReleaseGhTimeoutSec
    $script:ghTimeoutSec = $timeoutSec
    $psi = [Diagnostics.ProcessStartInfo]::new()
    if ($ghCmd.EndsWith('.ps1', [StringComparison]::OrdinalIgnoreCase)) {
        $psi.FileName = $script:pwshBin
        $psi.Arguments = '-NoProfile -File ' + (Quote-GhProcessArg $ghCmd) + ' api ' + (Quote-GhProcessArg $Endpoint)
    } else {
        $psi.FileName = $ghCmd
        $psi.Arguments = 'api ' + (Quote-GhProcessArg $Endpoint)
    }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $script:ghCallCount++
    try {
        $proc = [Diagnostics.Process]::Start($psi)
    } catch {
        return (Cache-GhResult $Endpoint ([ordered]@{ Available = $true; ExitCode = 1; Stdout = ''; Stderr = $_.Exception.Message }))
    }
    try {
        # Read asynchronously so a large response cannot fill the pipe and
        # deadlock the child while WaitForExit is waiting.
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit($timeoutSec * 1000)) {
            try { $proc.Kill($true) } catch { try { $proc.Kill() } catch { } }
            [void]$proc.WaitForExit(5000)
            return (Cache-GhResult $Endpoint ([ordered]@{
                Available = $true
                ExitCode  = 124
                Stdout    = ''
                Stderr    = "timed out after ${timeoutSec}s (stage=release-github, endpoint=$Endpoint)"
            }))
        }
        $stdoutText = ''
        $stderrText = ''
        try { $stdoutText = $outTask.GetAwaiter().GetResult().Trim() } catch { }
        try { $stderrText = $errTask.GetAwaiter().GetResult().Trim() } catch { }
        return (Cache-GhResult $Endpoint ([ordered]@{
            Available = $true
            ExitCode  = $proc.ExitCode
            Stdout    = $stdoutText
            Stderr    = $stderrText
        }))
    } finally {
        try { $proc.Dispose() } catch { }
    }
}

function Test-GhNotFoundError {
    <#
    .SYNOPSIS
    Classify a gh stderr/stdout string as a 404 Not Found (rather than auth/network failure).
    #>
    param([string]$ErrText)
    return (($ErrText -match '(?i)\b404\b' -or $ErrText -match '(?i)Not Found') -and
        $ErrText -notmatch '(?i)(auth|login|token|network|dns|connect|timed out|offline)')
}

function Invoke-GhGitObjectQuery {
    <#
    .SYNOPSIS
    Query a read-only GitHub Git Data endpoint (git/ref/tags/* or git/tags/*) and extract object.type and object.sha.
    #>
    param([string]$Endpoint, [string]$Expected)
    $res = Invoke-GhReadOnlyApi $Endpoint
    if (-not $res.Available) {
        return [ordered]@{ Ok = $false; Surface = (New-ReleaseSurface 'UNAVAILABLE' $Expected '' $res.Stderr) }
    }
    if ($res.ExitCode -ne 0) {
        $errText = if (-not [string]::IsNullOrEmpty($res.Stderr)) { $res.Stderr } else { $res.Stdout }
        $firstErr = ($errText -split "`r?`n")[0]
        if (Test-GhNotFoundError $errText) {
            return [ordered]@{ Ok = $false; Surface = (New-ReleaseSurface 'INCOMPLETE' $Expected '' "GitHub tag ref or object not found at $Endpoint ($firstErr)") }
        }
        return [ordered]@{ Ok = $false; Surface = (New-ReleaseSurface 'UNAVAILABLE' $Expected '' "gh api failed for $Endpoint (exit $($res.ExitCode)): $firstErr") }
    }
    try {
        $doc = [System.Text.Json.JsonDocument]::Parse($res.Stdout)
        try {
            $root = $doc.RootElement
            $objProp = [System.Text.Json.JsonElement]::new()
            if ($root.ValueKind -ne [System.Text.Json.JsonValueKind]::Object -or
                -not $root.TryGetProperty('object', [ref]$objProp) -or
                $objProp.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
                return [ordered]@{ Ok = $false; Surface = (New-ReleaseSurface 'INCOMPLETE' $Expected '' "GitHub response from $Endpoint missing object field") }
            }
            $objType = ''
            $objSha = ''
            $p = [System.Text.Json.JsonElement]::new()
            if ($objProp.TryGetProperty('type', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                $objType = $p.GetString().Trim().ToLowerInvariant()
            }
            if ($objProp.TryGetProperty('sha', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                $objSha = $p.GetString().Trim().ToLowerInvariant()
            }
            if ([string]::IsNullOrEmpty($objType) -or [string]::IsNullOrEmpty($objSha)) {
                return [ordered]@{ Ok = $false; Surface = (New-ReleaseSurface 'INCOMPLETE' $Expected '' "GitHub response from $Endpoint missing object.type or object.sha") }
            }
            return [ordered]@{ Ok = $true; Type = $objType; Sha = $objSha }
        } finally {
            $doc.Dispose()
        }
    } catch {
        return [ordered]@{ Ok = $false; Surface = (New-ReleaseSurface 'UNAVAILABLE' $Expected '' "gh api returned unparseable JSON from ${Endpoint} (stage=release-github): $($_.Exception.Message)") }
    }
}

function Resolve-GhTagRefCommit {
    <#
    .SYNOPSIS
    Verify remote GitHub tag commit via git/ref/tags/<tag>, dereferencing annotated tags up to 5 hops.
    #>
    param([string]$Repo, [string]$Tag, [string]$ManifestCommit)
    $expectedGh = if (-not [string]::IsNullOrEmpty($ManifestCommit)) { "$Tag@$ManifestCommit" } else { $Tag }
    $refQuery = Invoke-GhGitObjectQuery -Endpoint "repos/$Repo/git/ref/tags/$Tag" -Expected $expectedGh
    if (-not $refQuery.Ok) {
        return $refQuery.Surface
    }
    $objType = $refQuery.Type
    $objSha = $refQuery.Sha
    $hops = 0
    while ($objType -eq 'tag' -and $hops -lt 5) {
        $hops++
        if ($objSha -notmatch '^[0-9a-f]{40}([0-9a-f]{24})?$') {
            return New-ReleaseSurface 'INCOMPLETE' $expectedGh $Tag "GitHub tag '$Tag' points to invalid tag object sha '$objSha'"
        }
        $tagQuery = Invoke-GhGitObjectQuery -Endpoint "repos/$Repo/git/tags/$objSha" -Expected $expectedGh
        if (-not $tagQuery.Ok) {
            return $tagQuery.Surface
        }
        $objType = $tagQuery.Type
        $objSha = $tagQuery.Sha
    }
    if ($objType -ne 'commit') {
        $reason = if ($objType -eq 'tag') { 'exceeded max annotated tag dereference hops (5)' } else { "resolved object.type is '$objType' instead of 'commit'" }
        return New-ReleaseSurface 'INCOMPLETE' $expectedGh $Tag "GitHub tag '$Tag' unresolvable: $reason"
    }
    if ($objSha -notmatch '^[0-9a-f]{40}([0-9a-f]{24})?$') {
        return New-ReleaseSurface 'INCOMPLETE' $expectedGh $Tag "GitHub tag '$Tag' resolved to non-SHA commit '$objSha'"
    }
    if (-not [string]::IsNullOrEmpty($ManifestCommit) -and $objSha -ne $ManifestCommit) {
        return New-ReleaseSurface 'STALE' $expectedGh "$Tag@$objSha" "remote GitHub tag '$Tag' points to '$objSha' instead of manifest commit_sha '$ManifestCommit'"
    }
    return New-ReleaseSurface 'MATCH' $expectedGh "$Tag@$objSha" "latest GitHub release and tag $Tag@$objSha match manifest"
}

function Check-ReleaseConsistency {
    $resolved = Resolve-ReleaseManifestPath
    $manifestRel = [string]$resolved.Rel
    $surfWaivers = New-ReleaseSurface 'NONE' '' '' 'no waived gates'
    $script:waivedCount = 0
    $script:waivedGates = ''
    $script:waivedDefers = ''
    Start-ReleaseStage

    if ($env:PK_DOCTOR_JSON_PARSER -eq 'none') {
        $naSurf = New-ReleaseSurface 'INCOMPLETE' '' '' 'JSON parser unavailable (PK_DOCTOR_JSON_PARSER=none)'
        $naSurfGh = if ($script:offlineMode) {
            New-ReleaseSurface 'SKIP(network)' '' '' 'offline mode (-Offline or PK_DOCTOR_OFFLINE=1); JSON parser unavailable; GitHub release and tag not contacted'
        } else { $naSurf }
        Complete-ReleaseStage 'release-local' 'incomplete'
        Skip-ReleaseStage 'release-tag'
        Skip-ReleaseStage 'release-github'
        Skip-ReleaseStage 'release-assets'
        $script:releaseData = [ordered]@{
            verdict       = 'INCOMPLETE'
            manifest_path = $manifestRel
            surfaces      = [ordered]@{
                manifest        = $naSurf
                package_version = $naSurf
                git_tag         = $naSurf
                github_release  = $naSurfGh
                asset_hash      = $naSurf
            }
            stages        = $script:releaseStages
            gh            = [ordered]@{ status = $naSurfGh.status; calls = $script:ghCallCount; timeout_seconds = $script:ghTimeoutSec }
            offline       = $script:offlineMode
            edge_cases    = [ordered]@{
                branch_freshness = $script:branchFreshnessStatus
                courier_install  = $script:courierInstall
            }
        }
        Emit 'release-consistency' 'INCOMPLETE' "manifest=INCOMPLETE package_version=INCOMPLETE git_tag=INCOMPLETE github_release=$($naSurfGh.status) asset_hash=INCOMPLETE; JSON parser unavailable" 'Install jq, python3, or node (or PowerShell System.Text.Json) to run --release checks'
        return
    }

    # Surface 1: manifest + status owners via #884 validate-release-manifest.ps1
    $validatorPath = Join-Path $engineDir 'scripts/validate-release-manifest.ps1'
    if (-not (Test-Path -LiteralPath $validatorPath -PathType Leaf)) {
        $validatorPath = Join-Path $kitRoot 'scripts/validate-release-manifest.ps1'
    }
    $surfManifest = $null
    if (-not (Test-Path -LiteralPath $validatorPath -PathType Leaf)) {
        $surfManifest = New-ReleaseSurface 'INCOMPLETE' 'valid' 'missing-validator' 'scripts/validate-release-manifest.ps1 not found'
    } else {
        $valArgs = @('-NoProfile', '-File', $validatorPath, '-Root', $kitRoot)
        if (-not [string]::IsNullOrWhiteSpace($Manifest)) { $valArgs += @('-Manifest', $Manifest) }
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $valOut = @(& $script:pwshBin @valArgs 2>&1)
        $valExit = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        $valLines = @($valOut | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -ne '' })
        $firstLine = if ($valLines.Count -gt 0) { $valLines[0] } else { '' }
        $lastLine = if ($valLines.Count -gt 0) { $valLines[-1] } else { '' }
        if ($valExit -eq 0) {
            $surfManifest = New-ReleaseSurface 'MATCH' 'valid' 'valid' $lastLine
        } elseif ($valExit -eq 1) {
            $surfManifest = New-ReleaseSurface 'STALE' 'valid' 'invalid' $firstLine
        } else {
            $surfManifest = New-ReleaseSurface 'INCOMPLETE' 'valid' 'missing-or-unparseable' $firstLine
        }
    }

    $mf = $null
    if ([string]::IsNullOrEmpty($resolved.Error)) {
        $mf = Read-ReleaseManifestFields $resolved.Full
    }

    if ($null -eq $mf) {
        $unavailMsg = if (-not [string]::IsNullOrEmpty($resolved.Error)) { $resolved.Error } else { 'manifest unreadable or invalid JSON' }
        $surfPkg = New-ReleaseSurface 'INCOMPLETE' '' '' "manifest unavailable: $unavailMsg"
        $surfTag = New-ReleaseSurface 'INCOMPLETE' '' '' "manifest unavailable: $unavailMsg"
        $surfGh = if ($script:offlineMode) {
            New-ReleaseSurface 'SKIP(network)' '' '' "offline mode (-Offline or PK_DOCTOR_OFFLINE=1); manifest unavailable: $unavailMsg; GitHub release and tag not contacted"
        } else {
            New-ReleaseSurface 'INCOMPLETE' '' '' "manifest unavailable: $unavailMsg"
        }
        $surfAsset = New-ReleaseSurface 'INCOMPLETE' '' '' "manifest unavailable: $unavailMsg"
        $verdict = if ($surfManifest.status -eq 'STALE') { 'STALE' } else { 'INCOMPLETE' }
        Complete-ReleaseStage 'release-local' (Get-ReleaseStageStatus $surfManifest.status)
        Skip-ReleaseStage 'release-tag'
        Skip-ReleaseStage 'release-github'
        Skip-ReleaseStage 'release-assets'
        $script:releaseData = [ordered]@{
            verdict       = $verdict
            manifest_path = $manifestRel
            surfaces      = [ordered]@{
                manifest        = $surfManifest
                package_version = $surfPkg
                git_tag         = $surfTag
                github_release  = $surfGh
                asset_hash      = $surfAsset
            }
            stages        = $script:releaseStages
            gh            = [ordered]@{ status = $surfGh.status; calls = $script:ghCallCount; timeout_seconds = $script:ghTimeoutSec }
            offline       = $script:offlineMode
            edge_cases    = [ordered]@{
                branch_freshness = $script:branchFreshnessStatus
                courier_install  = $script:courierInstall
            }
        }
        $detail = "manifest=$($surfManifest.status) package_version=INCOMPLETE git_tag=INCOMPLETE github_release=$($surfGh.status) asset_hash=INCOMPLETE; $unavailMsg"
        Emit 'release-consistency' $verdict $detail 'Create or fix docs/releases/<version>.json and re-run validate-release-manifest.ps1'
        return
    }

    $mRepo = [string]$mf['repository']
    $mVersion = [string]$mf['version']
    $mTag = [string]$mf['tag']
    $mCommit = ([string]$mf['commit_sha']).ToLowerInvariant()
    $mAssetPath = [string]$mf['asset_path']
    $mAssetSize = [int64]$mf['asset_size_bytes']
    $mAssetSha = ([string]$mf['asset_sha256']).ToLowerInvariant()

    # Issue #898: report waived gates distinctly. A waiver is never a passing
    # gate and never contributes to a passed-gate count.
    $waivers = @(Read-ReleaseWaivers $resolved.Full)
    if ($waivers.Count -gt 0) {
        $gateList = @()
        $deferList = @()
        foreach ($w in $waivers) {
            $gateList += [string]$w.gate
            $deferList += [string]$w.defer_to
        }
        $script:waivedCount = $waivers.Count
        $script:waivedGates = $gateList -join ','
        $script:waivedDefers = $deferList -join ','
        $surfWaivers = New-ReleaseSurface 'WAIVED' $script:waivedGates $script:waivedDefers ("waived=$($script:waivedCount) gates=$($script:waivedGates) deferred_to=$($script:waivedDefers) (waived gates are not passed)")
        Emit 'release-waivers' 'WAIVED' "waived=$($script:waivedCount) gates=$($script:waivedGates) deferred_to=$($script:waivedDefers) (waived gates are not passed)" 'Record the deferred verification evidence before the defer target; never report waived gates as passed'
    }

    # Surface 2: package_version
    $pkg = Get-ProjectPackageVersion
    if ([string]::IsNullOrEmpty($pkg.Version)) {
        $surfPkg = New-ReleaseSurface 'INCOMPLETE' $mVersion '' 'no package version file found (checked package.json, pyproject.toml, Cargo.toml, VERSION)'
    } elseif ($pkg.Version -eq $mVersion) {
        $surfPkg = New-ReleaseSurface 'MATCH' $mVersion $pkg.Version "$($pkg.Source) version matches manifest ($mVersion)"
    } else {
        $surfPkg = New-ReleaseSurface 'STALE' $mVersion $pkg.Version "$($pkg.Source) version '$($pkg.Version)' disagrees with manifest '$mVersion'"
    }

    $localStageStatus = 'incomplete'
    if ($surfManifest.status -eq 'STALE' -or $surfPkg.status -eq 'STALE') {
        $localStageStatus = 'stale'
    } elseif ($surfManifest.status -eq 'MATCH' -and $surfPkg.status -eq 'MATCH') {
        $localStageStatus = 'match'
    }
    Complete-ReleaseStage 'release-local' $localStageStatus

    # Surface 3: git_tag
    Start-ReleaseStage
    $null = Invoke-LocalGit -Dir $kitRoot @('rev-parse', '--git-dir')
    if ($script:gitStatus -ne 0) {
        $surfTag = New-ReleaseSurface 'INCOMPLETE' "$mTag@$mCommit" '' 'not a git repository; cannot inspect local git tags'
    } elseif ([string]::IsNullOrEmpty($mTag)) {
        $surfTag = New-ReleaseSurface 'INCOMPLETE' '' '' 'manifest tag is empty'
    } else {
        $tagsRaw = @(Invoke-LocalGit -Dir $kitRoot @('tag', '-l', 'v[0-9]*', '--sort=-v:refname'))
        $latestTag = ''
        foreach ($tl in $tagsRaw) {
            $trimmed = ([string]$tl).Trim()
            if (-not [string]::IsNullOrEmpty($trimmed)) { $latestTag = $trimmed; break }
        }
        if ([string]::IsNullOrEmpty($latestTag)) {
            $surfTag = New-ReleaseSurface 'INCOMPLETE' "$mTag@$mCommit" '' 'no local v* git tag found'
        } else {
            $tagCommit = ((Invoke-LocalGit -Dir $kitRoot @('rev-list', '-n', '1', $latestTag)) | Out-String).Trim().ToLowerInvariant()
            if ($latestTag -ne $mTag) {
                $surfTag = New-ReleaseSurface 'STALE' "$mTag@$mCommit" "$latestTag@$tagCommit" "latest local git tag '$latestTag' disagrees with manifest tag '$mTag'"
            } elseif (-not [string]::IsNullOrEmpty($mCommit) -and $tagCommit -ne $mCommit) {
                $surfTag = New-ReleaseSurface 'STALE' "$mTag@$mCommit" "$latestTag@$tagCommit" "local git tag '$latestTag' points to '$tagCommit' instead of manifest commit_sha '$mCommit'"
            } else {
                $surfTag = New-ReleaseSurface 'MATCH' "$mTag@$mCommit" "$latestTag@$tagCommit" "latest local git tag $latestTag matches manifest tag and commit_sha"
            }
        }
    }

    Complete-ReleaseStage 'release-tag' (Get-ReleaseStageStatus $surfTag.status)

    # Surface 4: github_release (read-only gh api)
    Start-ReleaseStage
    $ghAssets = @()
    $ghAvailable = $false
    if ($script:offlineMode) {
        $surfGh = New-ReleaseSurface 'SKIP(network)' $mTag '' 'offline mode (-Offline or PK_DOCTOR_OFFLINE=1); GitHub release and tag skipped and unverified'
    } elseif ([string]::IsNullOrWhiteSpace($mRepo)) {
        $surfGh = New-ReleaseSurface 'INCOMPLETE' $mTag '' 'manifest repository is empty'
    } else {
        $ghRes = Invoke-GhReadOnlyApi "repos/$mRepo/releases/latest"
        if (-not $ghRes.Available) {
            $surfGh = New-ReleaseSurface 'UNAVAILABLE' $mTag '' $ghRes.Stderr
        } elseif ($ghRes.ExitCode -ne 0) {
            $errText = if (-not [string]::IsNullOrEmpty($ghRes.Stderr)) { $ghRes.Stderr } else { $ghRes.Stdout }
            $firstErr = ($errText -split "`r?`n")[0]
            if (Test-GhNotFoundError $errText) {
                $surfGh = New-ReleaseSurface 'INCOMPLETE' $mTag '' "no published GitHub release found for $mRepo ($firstErr)"
            } else {
                $surfGh = New-ReleaseSurface 'UNAVAILABLE' $mTag '' "gh api failed (exit $($ghRes.ExitCode)): $firstErr"
            }
        } else {
            try {
                $ghDoc = [System.Text.Json.JsonDocument]::Parse($ghRes.Stdout)
                try {
                    $ghRoot = $ghDoc.RootElement
                    $ghTag = ''
                    $tmpProp = [System.Text.Json.JsonElement]::new()
                    if ($ghRoot.TryGetProperty('tag_name', [ref]$tmpProp) -and $tmpProp.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                        $ghTag = $tmpProp.GetString().Trim()
                    }
                    if ($ghRoot.TryGetProperty('assets', [ref]$tmpProp) -and $tmpProp.ValueKind -eq [System.Text.Json.JsonValueKind]::Array) {
                        foreach ($aEl in $tmpProp.EnumerateArray()) {
                            if ($aEl.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { continue }
                            $aName = ''; $aDigest = ''; $aSize = [int64]0; $p = [System.Text.Json.JsonElement]::new()
                            if ($aEl.TryGetProperty('name', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { $aName = $p.GetString() }
                            if ($aEl.TryGetProperty('digest', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { $aDigest = $p.GetString() }
                            if ($aEl.TryGetProperty('size', [ref]$p) -and $p.ValueKind -eq [System.Text.Json.JsonValueKind]::Number) { [void]$p.TryGetInt64([ref]$aSize) }
                            $ghAssets += [ordered]@{ name = $aName; digest = $aDigest; size = $aSize }
                        }
                    }
                    $ghAvailable = $true
                    if ([string]::IsNullOrEmpty($ghTag)) {
                        $surfGh = New-ReleaseSurface 'INCOMPLETE' $mTag '' 'GitHub release response missing tag_name'
                    } elseif ([string]::IsNullOrEmpty($mTag)) {
                        $surfGh = New-ReleaseSurface 'INCOMPLETE' '' $ghTag "manifest tag is empty (GitHub latest is $ghTag)"
                    } elseif ($ghTag -ne $mTag) {
                        $surfGh = New-ReleaseSurface 'STALE' $mTag $ghTag "latest GitHub release tag '$ghTag' disagrees with manifest tag '$mTag'"
                    } else {
                        # Verify actual remote tag ref commit (never rely on target_commitish alone).
                        $surfGh = Resolve-GhTagRefCommit -Repo $mRepo -Tag $mTag -ManifestCommit $mCommit
                    }
                } finally {
                    $ghDoc.Dispose()
                }
            } catch {
                $surfGh = New-ReleaseSurface 'UNAVAILABLE' $mTag '' "gh api returned unparseable JSON (stage=release-github): $($_.Exception.Message)"
            }
        }
    }

    Complete-ReleaseStage 'release-github' (Get-ReleaseStageStatus $surfGh.status)

    # Surface 5: asset_hash (GitHub release asset digest and/or local asset_path SHA-256)
    Start-ReleaseStage
    if ([string]::IsNullOrWhiteSpace($mAssetSha)) {
        $surfAsset = New-ReleaseSurface 'INCOMPLETE' '' '' 'manifest asset_sha256 is empty'
    } else {
        $assetName = if (-not [string]::IsNullOrWhiteSpace($mAssetPath)) { [IO.Path]::GetFileName($mAssetPath) } else { '' }
        $ghDigestActual = ''
        $ghSizeActual = [int64]0
        $ghMatchedAsset = $null
        if ($ghAvailable -and $ghAssets.Count -gt 0) {
            foreach ($a in $ghAssets) {
                if (-not [string]::IsNullOrEmpty($assetName) -and $a.name -eq $assetName) { $ghMatchedAsset = $a; break }
            }
            if ($null -eq $ghMatchedAsset -and $ghAssets.Count -eq 1 -and [string]::IsNullOrEmpty($assetName)) {
                $ghMatchedAsset = $ghAssets[0]
            }
            if ($null -ne $ghMatchedAsset) {
                $rawDigest = ([string]$ghMatchedAsset.digest).Trim()
                if ($rawDigest -match '(?i)^sha256:([0-9a-f]{64})$') {
                    $ghDigestActual = $Matches[1].ToLowerInvariant()
                } elseif ($rawDigest -match '^[0-9a-f]{64}$') {
                    $ghDigestActual = $rawDigest.ToLowerInvariant()
                }
                $ghSizeActual = [int64]$ghMatchedAsset.size
            }
        }

        $localShaActual = ''
        $localSizeActual = [int64]0
        if (-not [string]::IsNullOrWhiteSpace($mAssetPath) -and -not $mAssetPath.StartsWith('/') -and -not $mAssetPath.Contains([char]92) -and -not $mAssetPath.Contains('..') -and -not (Test-HostPathSymlinked $mAssetPath)) {
            $localAssetFull = Join-Path $kitRoot $mAssetPath
            if ((Test-HostPathInRoot $localAssetFull) -and (Test-Path -LiteralPath $localAssetFull -PathType Leaf)) {
                try {
                    $localShaActual = (Get-FileHash -LiteralPath $localAssetFull -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
                    $localSizeActual = [int64](Get-Item -LiteralPath $localAssetFull -Force -ErrorAction Stop).Length
                } catch { $localShaActual = '' }
            }
        }

        $staleReasons = [System.Collections.Generic.List[string]]::new()
        $verifiedSources = [System.Collections.Generic.List[string]]::new()
        $actualDigestReport = ''
        if (-not [string]::IsNullOrEmpty($ghDigestActual)) {
            $actualDigestReport = $ghDigestActual
            if ($ghDigestActual -ne $mAssetSha) {
                $staleReasons.Add("GitHub release asset digest '$ghDigestActual' disagrees with manifest asset_sha256 '$mAssetSha'")
            } elseif ($mAssetSize -gt 0 -and $ghSizeActual -gt 0 -and $ghSizeActual -ne $mAssetSize) {
                $staleReasons.Add("GitHub release asset size $ghSizeActual disagrees with manifest asset_size_bytes $mAssetSize")
            } else {
                $verifiedSources.Add('github')
            }
        }
        if (-not [string]::IsNullOrEmpty($localShaActual)) {
            if ([string]::IsNullOrEmpty($actualDigestReport)) { $actualDigestReport = $localShaActual }
            if ($localShaActual -ne $mAssetSha) {
                $staleReasons.Add("local asset '$mAssetPath' SHA-256 '$localShaActual' disagrees with manifest asset_sha256 '$mAssetSha'")
            } elseif ($mAssetSize -gt 0 -and $localSizeActual -ne $mAssetSize) {
                $staleReasons.Add("local asset '$mAssetPath' size $localSizeActual disagrees with manifest asset_size_bytes $mAssetSize")
            } else {
                $verifiedSources.Add('local')
            }
        }

        if ($staleReasons.Count -gt 0) {
            $surfAsset = New-ReleaseSurface 'STALE' $mAssetSha $actualDigestReport ($staleReasons -join '; ')
        } elseif ($verifiedSources.Count -gt 0) {
            $surfAsset = New-ReleaseSurface 'MATCH' $mAssetSha $actualDigestReport ("asset_sha256 verified via $($verifiedSources -join '+')")
        } elseif ($script:offlineMode) {
            $surfAsset = New-ReleaseSurface 'SKIP(network)' $mAssetSha '' 'GitHub release asset digest skipped (offline) and local asset is absent; asset hash unverified'
        } elseif ($surfGh.status -eq 'UNAVAILABLE') {
            $surfAsset = New-ReleaseSurface 'UNAVAILABLE' $mAssetSha '' 'cannot verify asset hash while GitHub release is unavailable and local asset is absent'
        } else {
            $surfAsset = New-ReleaseSurface 'INCOMPLETE' $mAssetSha '' 'no GitHub release asset digest and no local asset file available to verify asset_sha256'
        }
    }

    Complete-ReleaseStage 'release-assets' (Get-ReleaseStageStatus $surfAsset.status)

    # Precedence: STALE > UNAVAILABLE > INCOMPLETE > MATCH. An offline run can
    # never certify: a clean local result degrades to INCOMPLETE (exit 1).
    $allStatuses = @($surfManifest.status, $surfPkg.status, $surfTag.status, $surfGh.status, $surfAsset.status)
    $verdict = 'MATCH'
    $hasUnexpected = $false
    foreach ($statusValue in $allStatuses) {
        if ($statusValue -ne 'MATCH' -and $statusValue -notlike 'SKIP*') { $hasUnexpected = $true }
    }
    if ($allStatuses -contains 'STALE') {
        $verdict = 'STALE'
    } elseif ($allStatuses -contains 'UNAVAILABLE') {
        $verdict = 'UNAVAILABLE'
    } elseif ($allStatuses -contains 'INCOMPLETE' -or $hasUnexpected) {
        $verdict = 'INCOMPLETE'
    } elseif ($script:offlineMode) {
        $verdict = 'INCOMPLETE'
    }

    $surfaces = [ordered]@{
        manifest        = $surfManifest
        package_version = $surfPkg
        git_tag         = $surfTag
        github_release  = $surfGh
        asset_hash      = $surfAsset
    }
    # Issue #898: a v1 manifest keeps the five-surface JSON shape; the waivers
    # surface appears only when the manifest records waived gates.
    if ($script:waivedCount -gt 0) { $surfaces['waivers'] = $surfWaivers }
    $script:releaseData = [ordered]@{
        verdict       = $verdict
        manifest_path = $manifestRel
        surfaces      = $surfaces
        stages        = $script:releaseStages
        gh            = [ordered]@{ status = $surfGh.status; calls = $script:ghCallCount; timeout_seconds = $script:ghTimeoutSec }
        offline       = $script:offlineMode
        edge_cases    = [ordered]@{
            branch_freshness = $script:branchFreshnessStatus
            courier_install  = $script:courierInstall
        }
    }

    $summaryParts = @(
        "manifest=$($surfManifest.status)",
        "package_version=$($surfPkg.status)",
        "git_tag=$($surfTag.status)",
        "github_release=$($surfGh.status)",
        "asset_hash=$($surfAsset.status)"
    )
    $reasons = [System.Collections.Generic.List[string]]::new()
    foreach ($pair in @(
            @('manifest', $surfManifest),
            @('package_version', $surfPkg),
            @('git_tag', $surfTag),
            @('github_release', $surfGh),
            @('asset_hash', $surfAsset)
        )) {
        if ($pair[1].status -ne 'MATCH' -and -not [string]::IsNullOrWhiteSpace($pair[1].detail)) {
            $reasons.Add("$($pair[0]): $($pair[1].detail)")
        }
    }
    $detail = $summaryParts -join ' '
    if ($script:offlineMode) { $detail = "$detail offline=1" }
    if ($script:waivedCount -gt 0) {
        $detail = "$detail waived=$($script:waivedCount) not_passed=$($script:waivedGates)"
    }
    if ($reasons.Count -gt 0) { $detail = "$detail; $($reasons -join '; ')" }
    $remediation = switch ($verdict) {
        'MATCH' { '-' }
        'STALE' { 'Reconcile the disagreeing release surface(s) with docs/releases/<version>.json and regenerate status owner blocks via validate-release-manifest.ps1 -PrintBlock' }
        'UNAVAILABLE' { 'Restore network access and authenticated gh CLI (PK_DOCTOR_GH_TIMEOUT per-call timeout, default 30s), then re-run pk:doctor --release' }
        default {
            if ($script:offlineMode) { 'Local surfaces checked with GitHub skipped; re-run pk:doctor --release without -Offline (network plus authenticated gh) to certify' }
            else { 'Populate missing release evidence (manifest, package version, local tag, GitHub release, or asset hash) and re-run pk:doctor --release' }
        }
    }
    Emit 'release-consistency' $verdict $detail $remediation
}

if ($Release) {
    Check-ReleaseConsistency
}

if ($script:fail) { Complete-Doctor 1 }
Complete-Doctor 0
