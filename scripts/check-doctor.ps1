# Read-only pk:doctor health detector for a PromptKit OS install (#547).
#
# Usage: scripts/check-doctor.ps1 [-KitRoot <path>] [-Fix] [-Strict | -Release]
#
# Reports host directive blocks, engine version/drift, managed-path ignore
# state, docs state-store drift and freshness/size guard, and intake
# record-path health. Read-only by
# default: it never stages, commits, edits, or runs an upgrade. The only
# permitted write is -Fix, which re-emits a MISSING managed directive block
# into an installed host file (the profile-appropriate template with
# $ENGINE_VERSION/$ENGINE_SHA substituted exactly as init.ps1 does). No other
# write ever happens.
#
# Machine-readable output: exactly one TAB-separated row per check, stable field
# order `<scope>\t<STATUS>\t<detail>\t<remediation>`. STATUS is the base token,
# optionally qualified in parentheses: OK(n/N) | PARTIAL(n/N) | STALE(+n) |
# MISSING | IGNORED(<rule source>) | DIVERGED(n/N: <fields>) | SKIP(<reason>) |
# INCOMPLETE. Coverage rows carry a coverage=n/N token in the detail.
#
# Exit codes (contract):
#   0  every row is OK, IGNORED(...), or SKIP(...)
#   1  at least one STALE(...), MISSING, DIVERGED(...), or INCOMPLETE; also
#      PARTIAL coverage when -Strict or -Release is passed
#   2  doctor could not run at all (no PROMPTKIT.md at KIT_ROOT, or -Fix
#      requested while no directive template exists)
# IGNORED never contributes to exit 1. PARTIAL is advisory by default (exit 0)
# and fails closed under -Strict/-Release. INCOMPLETE always fails closed (exit
# 1, never 0 and never 2). Precedence: 2 only when no check could run.

[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$KitRoot = '.',
    [switch]$Fix,
    [switch]$Strict,
    [switch]$Release
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:fail = $false
$script:gitStatus = 0
$script:strict = ($Strict -or $Release)

function ConvertTo-Sanitized {
    param([string]$Value)
    return ($Value -replace '[\r\n\t]', ' ')
}

# Rows are emitted as they are computed. `fail` tracks only statuses that make
# the overall verdict unhealthy; IGNORED and SKIP never set it.
function Emit {
    param([string]$Scope, [string]$Status, [string]$Detail, [string]$Remediation)
    Write-Output ("$Scope`t$Status`t$(ConvertTo-Sanitized $Detail)`t$(ConvertTo-Sanitized $Remediation)")
    $base = $Status
    $idx = $Status.IndexOf('(')
    if ($idx -ge 0) { $base = $Status.Substring(0, $idx) }
    if ($base -in @('STALE', 'MISSING', 'DIVERGED', 'INCOMPLETE')) { $script:fail = $true }
    if ($base -eq 'PARTIAL' -and $script:strict) { $script:fail = $true }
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
    exit 2
}
try {
    $rootItem = Get-Item -LiteralPath $KitRoot -Force -ErrorAction Stop
} catch {
    Emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    exit 2
}
if (-not $rootItem.PSIsContainer -or ($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    Emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    exit 2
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
    exit 2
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
        exit 2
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

function Check-Version {
    if ([string]::IsNullOrEmpty($stampVer) -or [string]::IsNullOrEmpty($stampSha)) {
        Emit 'version' 'SKIP(no engine stamp)' 'no Engine: <ver> (<sha>) stamp in any installed host directive' 'Re-run the installer to stamp the engine identity'
        return
    }
    if (-not (Test-Path -LiteralPath (Join-Path $engineDir '.git'))) {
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
function Check-BranchFreshness {
    $null = Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--git-dir')
    if ($script:gitStatus -ne 0) {
        Emit 'branch-freshness' 'SKIP(no-upstream)' 'not a git checkout, so there is no upstream to compare' 'Run pk:checkpoint from the project checkout or work inside git'
        return
    }
    $null = Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--verify', '--quiet', 'HEAD')
    if ($script:gitStatus -ne 0) {
        Emit 'branch-freshness' 'SKIP(no-upstream)' 'the project branch has no commits yet, so it has no upstream' 'Commit the initial project state before comparing against an upstream'
        return
    }
    $branch = ((Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--abbrev-ref', 'HEAD')) | Out-String).Trim()
    if ($script:gitStatus -ne 0 -or [string]::IsNullOrEmpty($branch) -or $branch -eq 'HEAD') {
        Emit 'branch-freshness' 'SKIP(detached)' 'HEAD is detached, so there is no branch to compare' 'Check out a branch with a configured upstream before a state write'
        return
    }
    $upstream = ((Invoke-LocalGit -Dir $KitRoot @('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{upstream}')) | Out-String).Trim()
    if ($script:gitStatus -ne 0 -or [string]::IsNullOrEmpty($upstream)) {
        Emit 'branch-freshness' 'SKIP(no-upstream)' "branch $branch has no configured upstream" 'Configure an upstream (git branch --set-upstream-to=<remote>/<branch>) before a state write'
        return
    }
    $counts = ((Invoke-LocalGit -Dir $KitRoot @('rev-list', '--left-right', '--count', 'HEAD...@{upstream}')) | Out-String).Trim()
    $parts = $counts -split '\s+'
    if ($script:gitStatus -ne 0 -or $parts.Count -lt 2 -or $parts[0] -notmatch '^[0-9]+$' -or $parts[1] -notmatch '^[0-9]+$') {
        Emit 'branch-freshness' 'INCOMPLETE' "could not compare $branch with $upstream" 'Re-run pk:doctor and verify the upstream ref exists'
        return
    }
    $ahead = [int]$parts[0]
    $behind = [int]$parts[1]
    if ($behind -gt 0) {
        $detail = "branch $branch is $behind commit(s) behind $upstream (local tracking ref; no fetch was performed)"
        if ($ahead -gt 0) { $detail = "$detail and $ahead commit(s) ahead (diverged)" }
        Emit 'branch-freshness' "STALE(+$behind)" $detail 'Merge or rebase onto the upstream before writing or archiving docs/STATE.md'
        return
    }
    $detail = "branch $branch is level with $upstream (local tracking ref; no fetch was performed)"
    if ($ahead -gt 0) { $detail = "branch $branch is $ahead commit(s) ahead of $upstream (local tracking ref; no fetch was performed)" }
    Emit 'branch-freshness' 'OK' $detail '-'
}

Check-Version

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

# Deterministic eligibility for the checkpoint rollover contract (#835): can an
# overage be reduced by archiving blocks workflows/checkpoint.md already owns?
#   Section 2 checked tasks, Section 5 resolved blockers, Section 8 rows beyond
#   the retention window (the ten most recent dated rows), and Section 9 ledger
#   rows older than ~30 days relative to the newest dated row in that section.
# The newest recorded row anchors the window instead of the wall clock, so the
# same file always produces the same verdict.
function Get-StateSection {
    param([string]$Text, [string]$HeadingPattern)
    $m = [regex]::Match($Text, "(?ms)^##\s+$HeadingPattern(.*?)(?=^##\s|\z)")
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Get-StateArchivableCount {
    param([string]$Text)
    $total = 0
    $s2 = Get-StateSection $Text '2\.'
    if ($s2) { $total += ([regex]::Matches($s2, '(?m)^[ \t]*-[ \t]*\[[xX]\]')).Count }
    $s5 = Get-StateSection $Text '5\.'
    if ($s5) {
        $n = 0
        foreach ($line in ($s5 -split "\r?\n")) {
            if ($line -match '^[ \t]*-[ \t]*\[[xX]\]') { $n++; continue }
            if ($line -match '(?i)resolved' -and $line -notmatch '(?i)unresolved') { $n++ }
        }
        $total += $n
    }
    $s8 = Get-StateSection $Text '8\.'
    if ($s8) {
        $rows = 0
        foreach ($line in ($s8 -split "\r?\n")) {
            if ($line -match '^\s*\|') {
                $cells = $line.Split('|')
                if ($cells.Count -gt 1 -and $cells[1].Trim() -match '^[0-9]{4}-[0-9]{2}-[0-9]{2}$') { $rows++ }
            }
        }
        if ($rows -gt 10) { $total += ($rows - 10) }
    }
    $s9 = Get-StateSection $Text '9\.'
    if ($s9) {
        $dates = @()
        foreach ($line in ($s9 -split "\r?\n")) {
            if ($line -match '^\s*\|') {
                $cells = $line.Split('|')
                if ($cells.Count -gt 1) {
                    $cell = $cells[1].Trim()
                    if ($cell -match '^([0-9]{4}-[0-9]{2}-[0-9]{2})') {
                        try { $dates += [datetime]::ParseExact($matches[1], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } catch { }
                    }
                }
            }
        }
        if ($dates.Count -gt 0) {
            $newest = ($dates | Measure-Object -Maximum).Maximum
            foreach ($d in $dates) { if ($d -lt $newest.AddDays(-30)) { $total++ } }
        }
    }
    return $total
}

function Get-StateBloatRemediation {
    param([int]$Eligible)
    if ($Eligible -gt 0) {
        return 'Archive completed items to docs/STATE-ARCHIVE.md (pk:checkpoint archival flow)'
    }
    return 'No archivable blocks remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'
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
        $stateText = Get-Content -LiteralPath $stateFile -Raw -ErrorAction Stop
        $bytes = [int64](Get-Item -LiteralPath $stateFile).Length
    } catch {
        Emit 'state-freshness' 'INCOMPLETE' 'docs/STATE.md could not be measured (read failed)' 'Check file permissions and re-run pk:doctor'
        return
    }
    if ($null -eq $stateText) { $stateText = '' }
    $lineCount = 0
    if ($stateText.Length -gt 0) {
        $lineCount = ([regex]::Matches($stateText, "`n")).Count
        if (-not $stateText.EndsWith("`n")) { $lineCount++ }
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
    $eligible = 0
    $bloatKind = 'irreducible'
    if ($overText -ne '') {
        $eligible = Get-StateArchivableCount $stateText
        if ($eligible -gt 0) { $bloatKind = 'eligible' }
    }
    if ($null -eq $commitsSince) {
        if ($overText -eq '') {
            Emit 'state-freshness' 'SKIP(staleness unverified)' "within the size guard ($lineCount lines, $tokens tok); docs/STATE.md has no readable commit history" 'Commit docs/STATE.md or run pk:doctor inside a git repository with history'
        } else {
            Emit 'state-freshness' "STALE(bloat: $bloatKind)" "docs/STATE.md is over the guard: $overText; $eligible archivable block(s) under the checkpoint rollover contract; commit history was unavailable for the staleness half" (Get-StateBloatRemediation $eligible)
        }
        return
    }
    if ($commitsSince -ge $maxCommits) {
        $status = if ($overText -ne '') { "STALE(bloat: $bloatKind+$commitsSince)" } else { "STALE(+$commitsSince)" }
        $detail = "docs/STATE.md: $lineCount lines (guard $maxLines), $tokens tok (guard $maxTokens), $commitsSince commits since its last update (guard $maxCommits)"
        if ($overText -ne '') {
            $detail = $detail + " - over: $overText; $eligible archivable block(s) under the checkpoint rollover contract"
            Emit 'state-freshness' $status $detail ("Refresh docs/STATE.md with pk:checkpoint. " + (Get-StateBloatRemediation $eligible))
        } else {
            Emit 'state-freshness' $status $detail 'Refresh docs/STATE.md with pk:checkpoint and archive completed entries to docs/STATE-ARCHIVE.md'
        }
        return
    }
    if ($overText -ne '') {
        Emit 'state-freshness' "STALE(bloat: $bloatKind)" "docs/STATE.md is over the guard: $overText ($lineCount lines / $tokens tok; $commitsSince commits since its last update; $eligible archivable block(s) under the checkpoint rollover contract)" (Get-StateBloatRemediation $eligible)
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

if ($script:fail) { exit 1 }
exit 0
