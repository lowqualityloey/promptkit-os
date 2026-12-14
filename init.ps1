<#
.SYNOPSIS
    PromptKit OS 1-Click Setup Script for Windows (PowerShell)
    Supports profiles: --lite, --balanced (default), --turbo --experimental
.DESCRIPTION
    Initializes PromptKit OS in your project:
    - Scaffolds project documentation directories (docs/tasks, docs/specs, docs/adrs, docs/tests)
    - Creates PROMPTKIT.md project profile if missing, injects profile: lite|balanced|turbo
    - Injects or updates PromptKit OS directives in AGENTS.md, CLAUDE.md, .cursorrules, .cursor/rules/*.mdc, .windsurfrules, .github/copilot-instructions.md, .clinerules, .traerules, .opencode/rules.md, or CONVENTIONS.md (Aider). The gemini host targets AGENTS.md, and a legacy GEMINI.md from an earlier install is left untouched (pass --target=GEMINI.md to keep maintaining it deliberately)
#>

[CmdletBinding()]
param (
    [Parameter(Position = 0)]
    [Alias("ProjectRoot")]
    [string]$TargetDir = "",
    [ValidateSet("lite","balanced","turbo")]
    [string]$Profile = "balanced",
    [switch]$Lite,
    [switch]$Balanced,
    [switch]$Turbo,
    [switch]$Experimental,
    [switch]$SoloFast,
    [ValidateSet("local","github","jira","linear")]
    [string]$Tracking = "local",
    [string]$Hosts = "",
    [string]$AddHost = "",
    [switch]$Reconfigure,
    [switch]$StripDirectives,
    [switch]$DryRun,
    [string[]]$Target = @(),
    [Alias("h")]
    [switch]$Help,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Remaining = @()
)

$ErrorActionPreference = "Stop"

# Issue #925: optional courier-owned transaction status file. Direct installer runs
# leave PROMPTKIT_TX_STATUS_FILE unset and perform zero status-file I/O.
$script:TxStatusFile = if ($env:PROMPTKIT_TX_STATUS_FILE) { [string]$env:PROMPTKIT_TX_STATUS_FILE } else { "" }
$script:TxStage = "INIT"
function Write-TxState {
    param([string]$State)
    if ([string]::IsNullOrEmpty($script:TxStatusFile)) {
        $script:TxStage = $State
        return $true
    }
    try {
        $utf8NoBomTx = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::AppendAllText($script:TxStatusFile, "$State`n", $utf8NoBomTx)
        $script:TxStage = $State
        return $true
    } catch {
        [Console]::Error.WriteLine("Warning: unable to write transaction state '$State' to PROMPTKIT_TX_STATUS_FILE ($($script:TxStatusFile)): $($_.Exception.Message)")
        return $false
    }
}
function Exit-PreMutationError {
    param([int]$Code = 1)
    if ($script:TxStage -eq "ENTERED") {
        [void](Write-TxState "PRE_MUTATION_ABORT")
    }
    exit $Code
}
trap {
    if ($script:TxStage -eq "ENTERED") {
        [void](Write-TxState "PRE_MUTATION_ABORT")
    }
    break
}
[void](Write-TxState "ENTERED")
. (Join-Path $PSScriptRoot "scripts/terminal-picker.ps1")
$UsePicker = [Environment]::UserInteractive -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected -and $env:TERM -ne "dumb" -and [string]::IsNullOrEmpty($env:PROMPTKIT_NO_INTERACTIVE)
$ProfileInteractive = $false
$TrackingInteractive = $false
$HostInteractive = $false
$CourierEngineVersion = ""
$Preset = ""
$PresetSet = $false

function Show-SetupBanner {
    if (-not $UsePicker) { return }
    $script:PkPickerBannerPath = Join-Path $PSScriptRoot "templates/terminal-banner.txt"
    $script:PkPickerBannerFull = ([Console]::WindowWidth -ge 120)
    $script:PkPickerBannerActive = $true
}

# Host map + probes (defined up front: param handling below calls Get-HostFile).
function Get-HostFile($Name) {
    switch ($Name) {
        "agents" { return "AGENTS.md" }
        "claude" { return "CLAUDE.md" }
        "opencode" { return ".opencode/rules.md" }
        "cursor" { return ".cursorrules" }
        # gemini shares AGENTS.md: agy discovers both AGENTS.md and GEMINI.md and
        # dedupes by resolved path, so writing both injects the directive twice
        # (docs/HOST-CONFORMANCE.md section 4, issue #764).
        "gemini" { return "AGENTS.md" }
        # codex reads AGENTS.md too (OpenAI Codex CLI), so the universal target
        # already covers it; no separate host file is written.
        "codex" { return "AGENTS.md" }
        "windsurf" { return ".windsurfrules" }
        "copilot" { return ".github/copilot-instructions.md" }
        "cline" { return ".clinerules" }
        "trae" { return ".traerules" }
        "aider" { return "CONVENTIONS.md" }
        default { return "" }
    }
}
$KnownHostsList = @("claude","opencode","cursor","gemini","windsurf","copilot","cline","trae","aider","codex")
$HostPickerLabels = @("Claude Code", "OpenCode", "Cursor", "Gemini CLI", "Windsurf", "GitHub Copilot", "Cline", "Trae", "Aider", "Codex CLI")

function Stop-PromptKitSetup {
    [void](Write-TxState "PRE_MUTATION_CANCEL")
    Write-Host "`nSetup cancelled before any project files were changed."
    exit 130
}

function Select-PromptKitProfile {
    $attempts = 0
    if ($UsePicker) {
        $defaultIndex = switch ($Profile) { "lite" { 1 } "turbo" { 2 } default { 0 } }
        $choice = Invoke-PkSinglePicker -Title "Choose your profile" -Subtitle "Balanced is recommended. Turbo needs a second confirmation." -Items @(
            "Balanced — Recommended default; full workflow set",
            "Lite — Six core workflows for a lighter setup",
            "Turbo — Experimental parallel workflows; higher token cost"
        ) -DefaultIndex $defaultIndex
        if ($choice -lt 0) { Stop-PromptKitSetup }
        switch ($choice) {
            0 { $script:Profile = "balanced" }
            1 { $script:Profile = "lite" }
            2 {
                Write-Host "`nTurbo is experimental and can use up to ~2x measured token cost."
                $confirm = Read-Host "Acknowledge this and enable Turbo? [y/N]"
                if ($confirm -match "^[Yy]$") { $script:Profile = "turbo"; $script:Experimental = $true }
                else { $script:Profile = "balanced" }
            }
        }
    } else {
        while ($true) {
            Write-Host "`n◉ Profile`n  1) Balanced — Recommended default; full workflow set`n  2) Lite — Six core workflows`n  3) Turbo — Experimental; higher token cost"
            $choice = Read-Host "Choose 1-3 (Enter for Balanced, q to cancel)"
            if ($choice -match "^[Qq]$") { Stop-PromptKitSetup }
            switch ($choice) {
                { $_ -eq "" -or $_ -eq "1" } { $script:Profile = "balanced"; break }
                "2" { $script:Profile = "lite"; break }
                "3" {
                    $confirm = Read-Host "Turbo is experimental and costs more. Continue? [y/N]"
                    if ($confirm -match "^[Yy]$") { $script:Profile = "turbo"; $script:Experimental = $true }
                    else { $script:Profile = "balanced" }
                    break
                }
                default {
                    $attempts++
                    Write-Host "Please enter 1, 2, or 3." -ForegroundColor Yellow
                    if ($attempts -ge 3) { Stop-PromptKitSetup }
                    continue
                }
            }
            break
        }
    }
    $script:ProfileSet = $true
    $script:ProfileInteractive = $true
}

function Select-PromptKitTracking {
    $attempts = 0
    if ($UsePicker) {
        $defaultIndex = switch ($Tracking) { "github" { 1 } "jira" { 2 } "linear" { 3 } default { 0 } }
        $choice = Invoke-PkSinglePicker -Title "Choose task tracking" -Subtitle "Local works offline. GitHub can mirror local task records." -Items @(
            "Local Markdown — Recommended; stored in docs/tasks/",
            "GitHub Issues — Requires GitHub setup",
            "Jira — Manual import; no automatic push",
            "Linear — Manual import; no automatic push"
        ) -DefaultIndex $defaultIndex
        if ($choice -lt 0) { Stop-PromptKitSetup }
        switch ($choice) {
            0 { $script:Tracking = "local" }
            1 { $script:Tracking = "github" }
            2 { $script:Tracking = "jira" }
            3 { $script:Tracking = "linear" }
        }
        if ($Tracking -eq "local") {
            $defaults = if ($TrackingProjection -eq "github") { "github" } else { "" }
            $projection = Invoke-PkMultiPicker -Title "Local task projection" -Subtitle "Optional checkbox. Space toggles it; Enter keeps the setting." -Ids @("github") -Labels @("Also project local tasks to GitHub Issues") -Defaults $defaults
            if ($null -eq $projection) { Stop-PromptKitSetup }
            $script:TrackingProjection = $projection
        } else { $script:TrackingProjection = "" }
    } else {
        while ($true) {
            Write-Host "`n▣ Task tracking`n  1) Local Markdown — Recommended; docs/tasks/`n  2) GitHub Issues`n  3) Jira — manual import`n  4) Linear — manual import`n  1,2) Local Markdown + GitHub projection"
            $choice = Read-Host "Choose 1-4 or 1,2 (Enter for Local, q to cancel)"
            if ($choice -match "^[Qq]$") { Stop-PromptKitSetup }
            switch ($choice) {
                { $_ -eq "" -or $_ -eq "1" } { $script:Tracking = "local"; $script:TrackingProjection = ""; break }
                { $_ -eq "1,2" -or $_ -eq "2,1" } { $script:Tracking = "local"; $script:TrackingProjection = "github"; break }
                "2" { $script:Tracking = "github"; $script:TrackingProjection = ""; break }
                "3" { $script:Tracking = "jira"; $script:TrackingProjection = ""; break }
                "4" { $script:Tracking = "linear"; $script:TrackingProjection = ""; break }
                default {
                    $attempts++
                    Write-Host "Please enter one of the listed choices exactly." -ForegroundColor Yellow
                    if ($attempts -ge 3) { Stop-PromptKitSetup }
                    continue
                }
            }
            break
        }
    }
    $script:TrackingSet = $true
    $script:TrackingInteractive = $true
}

function Select-PromptKitHosts {
    $attempts = 0
    if ($UsePicker) {
        if ($HostInteractive) {
            $defaults = if ($Hosts -eq "agents") { "" } else { $Hosts }
        } else {
            $defaults = if ($DetectedHosts.Count -gt 0) { $DetectedHosts -join "," } else { "claude" }
        }
        $picked = Invoke-PkMultiPicker -Title "Choose AI hosts" -Subtitle "Space toggles host-specific files. Select none for universal AGENTS.md only." -Ids $KnownHostsList -Labels $HostPickerLabels -Defaults $defaults
        if ($null -eq $picked) { Stop-PromptKitSetup }
        $script:Hosts = if ([string]::IsNullOrWhiteSpace($picked)) { "agents" } else { $picked }
    } else {
        while ($true) {
            Write-Host "`n◆ AI hosts (comma-separated numbers; 0 = universal AGENTS.md only)"
            for ($i = 0; $i -lt $KnownHostsList.Count; $i++) {
                $marker = if ($DetectedHosts -contains $KnownHostsList[$i]) { " [detected]" } else { "" }
                Write-Host ("  {0}) {1}{2}" -f ($i + 1), $HostPickerLabels[$i], $marker)
            }
            Write-Host "  Enter keeps detected hosts; if none are detected, Claude Code is the default."
            $choice = Read-Host "Choose hosts (q to cancel)"
            if ($choice -match "^[Qq]$") { Stop-PromptKitSetup }
            if ([string]::IsNullOrWhiteSpace($choice)) {
                $script:Hosts = if ($DetectedHosts.Count -gt 0) { $DetectedHosts -join "," } else { "claude" }
                break
            }
            if ($choice -eq "0") { $script:Hosts = "agents"; break }
            $picked = [System.Collections.Generic.List[string]]::new()
            $valid = $true
            foreach ($token in ($choice -split ',')) {
                $number = 0
                if (-not [int]::TryParse($token.Trim(), [ref]$number) -or $number -lt 1 -or $number -gt $KnownHostsList.Count) { $valid = $false; break }
                $id = $KnownHostsList[$number - 1]
                if (-not $picked.Contains($id)) { $picked.Add($id) }
            }
            if ($valid) { $script:Hosts = $picked -join ","; break }
            $attempts++
            Write-Host "Invalid choice. Enter only host numbers from 1 to $($KnownHostsList.Count)." -ForegroundColor Yellow
            if ($attempts -ge 3) { Stop-PromptKitSetup }
        }
    }
    $script:HostSet = $true
    $script:HostInteractive = $true
}

function Review-PromptKitSetup {
    $items = [System.Collections.Generic.List[string]]::new()
    $actions = [System.Collections.Generic.List[string]]::new()
    if ($ProfileInteractive) { $items.Add("Edit profile"); $actions.Add("profile") }
    if ($TrackingInteractive) { $items.Add("Edit task tracking"); $actions.Add("tracking") }
    if ($HostInteractive) { $items.Add("Edit AI hosts"); $actions.Add("hosts") }
    $items.Add("Install with these settings"); $actions.Add("install")
    $items.Add("Cancel setup"); $actions.Add("cancel")
    while ($true) {
        $hostSummary = if ($Hosts -eq "agents") { "Universal AGENTS.md only" } else { $Hosts -replace ',', ' · ' }
        $trackerSummary = if ($TrackingProjection) { "$Tracking + GitHub projection" } else { $Tracking }
        $subtitle = "Profile: $Profile`nTask tracking: $trackerSummary`nAI hosts: $hostSummary`n`nChoose a setting to edit, install, or cancel."
        if ($UsePicker) {
            $choice = Invoke-PkSinglePicker -Title "Review setup" -Subtitle $subtitle -Items $items.ToArray() -DefaultIndex ($items.Count - 2)
            if ($choice -lt 0) { Stop-PromptKitSetup }
            $action = $actions[$choice]
        } else {
            Write-Host "`n◇ Review setup`n  Profile: $Profile`n  Task tracking: $trackerSummary`n  AI hosts: $hostSummary"
            for ($i = 0; $i -lt $items.Count; $i++) { Write-Host ("  {0}) {1}" -f ($i + 1), $items[$i]) }
            $choice = Read-Host "Choose an option, or q to cancel"
            if ($choice -match "^[Qq]$") { Stop-PromptKitSetup }
            $number = 0
            if (-not [int]::TryParse($choice, [ref]$number) -or $number -lt 1 -or $number -gt $items.Count) {
                Write-Host "Please choose one of the listed options." -ForegroundColor Yellow
                continue
            }
            $action = $actions[$number - 1]
        }
        switch ($action) {
            "profile" { $script:ProfileSet = $false; Select-PromptKitProfile }
            "tracking" { $script:TrackingSet = $false; Select-PromptKitTracking }
            "hosts" { $script:HostSet = $false; Select-PromptKitHosts }
            "install" { return }
            "cancel" { Stop-PromptKitSetup }
        }
    }
}

# Canonical path resolution and containment verification (F04 - P2, R3 - P2, R4 - P2)
function Resolve-CanonicalPath {
    param(
        [string]$Path,
        [int]$HopCount = 0
    )
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    if ($HopCount -ge 25) { return [System.IO.Path]::GetFullPath($Path) }

    $p = [System.IO.Path]::GetFullPath($Path)
    $root = [System.IO.Path]::GetPathRoot($p)
    $remainder = $p.Substring($root.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $parts = $remainder.Split([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)

    $current = $root
    $i = 0
    while ($i -lt $parts.Length) {
        $part = $parts[$i]
        $i++
        if ([string]::IsNullOrEmpty($part)) { continue }
        $current = [System.IO.Path]::Combine($current, $part)
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force
            if ($null -ne $item -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                $target = $null
                if ($item.PSObject.Properties['Target'] -and $item.Target) {
                    $target = if ($item.Target -is [array]) { $item.Target[0] } else { $item.Target }
                } elseif ($item.PSObject.Properties['LinkTarget'] -and $item.LinkTarget) {
                    $target = $item.LinkTarget
                }
                if (-not [string]::IsNullOrEmpty($target)) {
                    if (-not [System.IO.Path]::IsPathRooted($target)) {
                        $parentDir = [System.IO.Path]::GetDirectoryName($item.FullName)
                        $target = [System.IO.Path]::Combine($parentDir, $target)
                    }
                    if ($i -lt $parts.Length) {
                        $remParts = $parts[$i..($parts.Length - 1)]
                        $target = [System.IO.Path]::Combine(@($target) + @($remParts))
                    }
                    return Resolve-CanonicalPath -Path $target -HopCount ($HopCount + 1)
                }
            }
        }
    }
    return [System.IO.Path]::GetFullPath($current)
}

function Test-PathContained {
    param(
        [string]$ProjectRootPath,
        [string]$TargetPath
    )
    $canonicalRoot = Resolve-CanonicalPath $ProjectRootPath
    $canonicalTarget = Resolve-CanonicalPath $TargetPath
    $canonicalRoot = $canonicalRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)

    $comparison = if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
        [System.StringComparison]::OrdinalIgnoreCase
    } else {
        [System.StringComparison]::Ordinal
    }

    if ($canonicalTarget.Equals($canonicalRoot, $comparison)) {
        return $true
    }
    $sep = [System.IO.Path]::DirectorySeparatorChar
    $prefix = $canonicalRoot + $sep
    if ($canonicalTarget.StartsWith($prefix, $comparison)) {
        return $true
    }
    return $false
}

# --strip-directives: read a file into line segments that keep their own line
# terminators, so rebuilding the file after removing the directive block
# preserves CRLF/LF and the original EOF state byte for byte.
function Get-StripLines {
    param([string]$Path)
    $encoding = [System.Text.Encoding]::GetEncoding(28591)
    $text = $encoding.GetString([System.IO.File]::ReadAllBytes($Path))
    $lines = New-Object System.Collections.Generic.List[string]
    $i = 0
    while ($i -lt $text.Length) {
        $nl = $text.IndexOf([string][char]10, $i)
        if ($nl -lt 0) {
            $lines.Add($text.Substring($i))
            break
        }
        $lines.Add($text.Substring($i, $nl - $i + 1))
        $i = $nl + 1
    }
    return ,$lines
}

function Write-StripRemovalHint {
    param([string]$Root)
    Write-Host ""
    Write-Host "PROMPTKIT.md, docs/STATE.md and .promptkit/ are yours and were not modified."
    if (Test-Path -LiteralPath (Join-Path $Root ".promptkit/.git")) {
        Write-Host "This install is a git submodule. To remove the engine directory:"
        Write-Host "  git submodule deinit .promptkit"
        Write-Host "  git rm .promptkit"
    } elseif (Test-Path -LiteralPath (Join-Path $Root ".promptkit")) {
        Write-Host "This install is a courier copy. To remove the engine directory:"
        Write-Host "  Remove-Item -Recurse -Force .promptkit"
    }
}

# File identity (device:inode on Unix, volume:file index on Windows) — the only way to
# detect a hard link: canonicalization resolves symlinks, but a hard link has no link
# target to resolve (#818). An unavailable identity returns "" and skips the identity
# checks instead of failing the strip, so an exotic filesystem degrades to the
# path-only behaviour.
function Get-FileIdentity([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return "" }
    if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
        try {
            if ($null -eq ('PromptKit.FileIdentityProbe' -as [type])) {
                Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace PromptKit
{
    public static class FileIdentityProbe
    {
        [StructLayout(LayoutKind.Sequential)]
        public struct BY_HANDLE_FILE_INFORMATION
        {
            public uint FileAttributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME CreationTime;
            public System.Runtime.InteropServices.ComTypes.FILETIME LastAccessTime;
            public System.Runtime.InteropServices.ComTypes.FILETIME LastWriteTime;
            public uint VolumeSerialNumber;
            public uint FileSizeHigh;
            public uint FileSizeLow;
            public uint NumberOfLinks;
            public uint FileIndexHigh;
            public uint FileIndexLow;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode, IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle hFile, out BY_HANDLE_FILE_INFORMATION lpFileInformation);

        public static string Get(string path)
        {
            using (SafeFileHandle handle = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0, IntPtr.Zero))
            {
                if (handle.IsInvalid) { return ""; }
                BY_HANDLE_FILE_INFORMATION info;
                if (!GetFileInformationByHandle(handle, out info)) { return ""; }
                ulong index = ((ulong)info.FileIndexHigh << 32) | info.FileIndexLow;
                return info.VolumeSerialNumber.ToString() + ":" + index.ToString();
            }
        }
    }
}
'@ -ErrorAction Stop
            }
            return [PromptKit.FileIdentityProbe]::Get($Path)
        } catch {
            return ""
        }
    }
    foreach ($statFlags in @($('-c', '%d:%i'), $('-f', '%d:%i'))) {
        try {
            $identityValue = & stat -L $statFlags[0] $statFlags[1] $Path 2>$null
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($identityValue)) {
                return "$identityValue".Trim()
            }
        } catch {
        }
    }
    return ""
}


function Invoke-StripDirectives {
    param(
        [string]$Root,
        [bool]$DryRunMode
    )
    $candidates = @(
        "AGENTS.md",
        "CLAUDE.md",
        "GEMINI.md",
        ".cursorrules",
        ".cursor/rules/promptkit.mdc",
        ".windsurfrules",
        ".github/copilot-instructions.md",
        ".clinerules",
        ".clinerules/promptkit.md",
        ".traerules",
        ".opencode/rules.md",
        "CONVENTIONS.md"
    )
    $candidates += $ExtraTargets
    $seen = @{}
    $seenIdentities = @{}
    $plan = @()
    $rootFull = [System.IO.Path]::GetFullPath($Root)
    $encoding = [System.Text.Encoding]::GetEncoding(28591)
    # Canonicalize the project root and the user-owned paths before inspecting
    # any candidate, so an alias (./PROMPTKIT.md, docs/./STATE.md,
    # docs//STATE.md, docs\STATE.md, or an in-repo symlink) cannot slip past the
    # protection check into the strip path.
    $canonicalRoot = Resolve-CanonicalPath $rootFull
    $protectedPromptkit = Resolve-CanonicalPath (Join-Path $canonicalRoot "PROMPTKIT.md")
    $protectedState = Resolve-CanonicalPath (Join-Path $canonicalRoot "docs/STATE.md")
    $protectedKit = Resolve-CanonicalPath (Join-Path $canonicalRoot ".promptkit")
    $pathComparison = if ([System.IO.Path]::DirectorySeparatorChar -eq '\') { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }

    # Hard-link protection (#818): a canonical path cannot distinguish a hard link from
    # its twin, so record the identity of every path strip mode must never rewrite — the
    # two protected files plus everything inside the kit. An empty identity degrades to
    # the path-only checks.
    $protectedPromptkitIdentity = Get-FileIdentity $protectedPromptkit
    $protectedStateIdentity = Get-FileIdentity $protectedState
    $kitIdentities = @{}
    if (Test-Path -LiteralPath $protectedKit -PathType Container) {
        foreach ($kitItem in (Get-ChildItem -LiteralPath $protectedKit -Recurse -File -Force -ErrorAction SilentlyContinue)) {
            $kitIdentity = Get-FileIdentity $kitItem.FullName
            if ($kitIdentity -ne "") { $kitIdentities[$kitIdentity] = $true }
        }
    }

    foreach ($rel in $candidates) {
        $full = Join-Path $rootFull $rel
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
        $canonical = Resolve-CanonicalPath $full
        $isProtected = $canonical.Equals($protectedPromptkit, $pathComparison) -or
            $canonical.Equals($protectedState, $pathComparison) -or
            (Test-PathContained $protectedKit $canonical)
        if ($isProtected) {
            Write-Host "[!] --strip-directives never modifies $($rel): it resolves to a protected PromptKit path that is user-owned. Nothing was changed." -ForegroundColor Red
            exit 1
        }
        if (-not (Test-PathContained $rootFull $full)) {
            Write-Host "[!] Refusing to strip $($rel): it resolves outside the project root. Nothing was changed." -ForegroundColor Red
            exit 1
        }
        # A hard link shares the inode, not the path: canonicalization cannot see it, so
        # compare the underlying file identity before planning any write (#818).
        $identity = Get-FileIdentity $canonical
        if (($protectedPromptkitIdentity -ne "" -and $identity -eq $protectedPromptkitIdentity) -or
            ($protectedStateIdentity -ne "" -and $identity -eq $protectedStateIdentity)) {
            Write-Host "[!] --strip-directives never modifies $($rel): it is a hard link to a protected PromptKit path that is user-owned. Nothing was changed." -ForegroundColor Red
            exit 1
        }
        if ($identity -ne "" -and $kitIdentities.ContainsKey($identity)) {
            Write-Host "[!] --strip-directives never modifies $($rel): it is a hard link inside the protected .promptkit/ directory. Nothing was changed." -ForegroundColor Red
            exit 1
        }
        if ($seen.ContainsKey($canonical)) { continue }
        $seen[$canonical] = $true
        # Two host names hard-linked to one file are one file: strip and back it up
        # once, never twice under two names.
        if ($identity -ne "") {
            if ($seenIdentities.ContainsKey($identity)) { continue }
            $seenIdentities[$identity] = $true
        }

        $lines = Get-StripLines $full
        $startIndex = -1
        $endIndex = -1
        $starts = 0
        $ends = 0
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $body = $lines[$i].TrimEnd([char[]]@([char]13, [char]10))
            if ($body -match '^\s*<!-- PROMPTKIT_START -->\s*$') {
                $starts++
                if ($startIndex -lt 0) { $startIndex = $i }
            } elseif ($body -match '^\s*<!-- PROMPTKIT_END -->\s*$') {
                $ends++
                if ($endIndex -lt 0) { $endIndex = $i }
            }
        }
        if ($starts -eq 0 -and $ends -eq 0) { continue }
        if ($starts -ne 1 -or $ends -ne 1 -or $startIndex -ge $endIndex) {
            Write-Host "[!] Cannot strip $($rel): expected exactly one complete PromptKit directive block with START before END. Nothing was changed." -ForegroundColor Red
            exit 1
        }

        $builder = New-Object System.Text.StringBuilder
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($i -ge $startIndex -and $i -le $endIndex) { continue }
            [void]$builder.Append($lines[$i])
        }
        $strippedText = $builder.ToString()
        $action = if ($strippedText -match '[^\s]') { "strip" } else { "delete" }
        $plan += [pscustomobject]@{ Rel = $rel; Full = $full; Action = $action; Text = $strippedText }
    }

    if ($plan.Count -eq 0) {
        Write-Host "No PromptKit directive blocks found in this project."
        Write-StripRemovalHint $rootFull
        return
    }
    if ($DryRunMode) {
        foreach ($entry in $plan) {
            if ($entry.Action -eq "delete") {
                Write-Host "  would delete $($entry.Rel) (holds only the PromptKit block)"
            } else {
                Write-Host "  would strip $($entry.Rel)"
            }
        }
        Write-Host "Dry run: $($plan.Count) file(s) would change. Nothing was written."
        Write-StripRemovalHint $rootFull
        return
    }

    $backups = @{}
    foreach ($entry in $plan) { $backups[$entry.Full] = [System.IO.File]::ReadAllBytes($entry.Full) }
    $applied = 0
    try {
        foreach ($entry in $plan) {
            if ($entry.Action -eq "delete") {
                Remove-Item -LiteralPath $entry.Full -Force
                Write-Host "  deleted $($entry.Rel) (held only the PromptKit block)"
            } else {
                [System.IO.File]::WriteAllBytes($entry.Full, $encoding.GetBytes($entry.Text))
                Write-Host "  stripped $($entry.Rel)"
            }
            $applied++
        }
    } catch {
        for ($k = 0; $k -lt $applied; $k++) {
            [System.IO.File]::WriteAllBytes($plan[$k].Full, $backups[$plan[$k].Full])
        }
        [System.IO.File]::WriteAllBytes($entry.Full, $backups[$entry.Full])
        Write-Host "[!] Strip failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "    Files already changed were restored." -ForegroundColor Red
        exit 1
    }
    Write-Host "Removed PromptKit directives from $($plan.Count) file(s)."
    Write-StripRemovalHint $rootFull
}

function Show-InitHelp {
    Write-Host "`nPromptKit OS init.ps1 — 1-Click Setup`n" -ForegroundColor Cyan
    Write-Host "Usage: .\init.ps1 [options] [project-root]`n"
    Write-Host "Options:"
    Write-Host "  --lite              Lite profile: 6 utility workflows (route, debug, commit, checkpoint, sync, profile) <1,500 tok, 80% value"
    Write-Host "  --balanced          Balanced profile: the full workflow set, Level 0-3 adaptive ceremony (default)"
    Write-Host "  --turbo             Turbo profile: Balanced + parallel subagent waves, up to ~2x measured token cost"
    Write-Host "  --experimental      Required for --turbo, acknowledges experimental cost and warnings"
    Write-Host "  --solo-fast         Solo/Fast preset: five-command loop, terse status lines, Level 2 Lite task records"
    Write-Host "  --tracking=local|github|jira|linear  Task tracker (default: local; jira/linear = manual import, no auto-push)"
    Write-Host "  --host=a,b,c        AI hosts to configure (comma-separated from: claude,opencode,cursor,gemini,codex,windsurf,copilot,cline,trae,aider)"
    Write-Host "  --add-host=name     Add one host to an existing install (agents = universal AGENTS.md)"
    Write-Host "  --reconfigure       Force interactive host re-selection on existing installations"
    Write-Host "  --target=rel/path   Custom directive file (project-relative, repeatable; e.g. docs/AI.md)"
    Write-Host "  --strip-directives  Remove PromptKit directive blocks from host files and exit; keeps PROMPTKIT.md, docs/STATE.md and .promptkit/"
    Write-Host "  --dry-run           With --strip-directives: report files that would change, write nothing"
    Write-Host "  -Help, -h, --help   Show this help`n"
    Write-Host "Profiles stored in PROMPTKIT.md as 'profile: lite|balanced|turbo'"
    Write-Host "Interactive: Arrow keys move, Enter selects, Space toggles checkboxes, q cancels; final review lets you edit choices."
    Write-Host "Preflight opt-out: PROMPTKIT_NO_PREFLIGHT=1 skips advisory local security inspection (independent of picker)"
    Write-Host "Env escape hatch: PROMPTKIT_NO_INTERACTIVE=1 skips the picker even in a TTY (use flags or Balanced default)"
    Write-Host "Examples:"
    Write-Host "  .\init.ps1 --lite"
    Write-Host "  .\init.ps1 --balanced C:\path\to\project"
    Write-Host "  .\init.ps1 --turbo --experimental`n"
}

if ($Help) {
    Show-InitHelp
    exit 0
}

# Handle switch aliases (allow --lite style via PS args parsing quirks)
$ProfileSet = $false
$TrackingSet = $false
$HostSet = $false
if ($Hosts -ne "") { $HostSet = $true }
if ($AddHost -ne "") {
    if ((Get-HostFile $AddHost) -eq "") {
        Write-Host "[!] Unknown host: $AddHost" -ForegroundColor Red
        Exit-PreMutationError 1
    }
    $Hosts = "agents,$AddHost"
    $HostSet = $true
    if ((Get-HostFile $AddHost) -eq "AGENTS.md") {
        Write-Host "  $AddHost reads AGENTS.md, which the universal target already covers — no separate host file is written" -ForegroundColor DarkGray
    }
}
$ExtraTargets = @()
if ($Target) {
    foreach ($t in $Target) {
        if (-not [string]::IsNullOrWhiteSpace($t)) {
            $ExtraTargets += $t
        }
    }
}
if ($PSBoundParameters.ContainsKey("Profile")) { $ProfileSet = $true }
if ($PSBoundParameters.ContainsKey("Tracking")) { $TrackingSet = $true }
if ($PSBoundParameters.ContainsKey("Hosts")) { $HostSet = $true }
if ($Lite) { $Profile = "lite"; $ProfileSet = $true }
if ($Balanced) { $Profile = "balanced"; $ProfileSet = $true }
if ($Turbo) { $Profile = "turbo"; $ProfileSet = $true }
if ($SoloFast) { $Preset = "solo-fast"; $PresetSet = $true }

# Also check $args for --lite style (when called via pwsh -File with --lite).
# Tokens PowerShell cannot bind (notably --name=value with a double dash) land
# in $Remaining instead of throwing, so merge both sources before parsing.
# $args is $null under [CmdletBinding] when everything bound, and @($null) is a
# one-element array - drop null/empty entries or the first loop pass would look
# like an empty positional argument and report a phantom second project root.
$AllArgs = @(@($args) + @($Remaining) | Where-Object { -not [string]::IsNullOrEmpty($_) })
foreach ($a in $AllArgs) {
    switch ($a) {
        "--lite" { $Profile = "lite"; $ProfileSet = $true }
        "--balanced" { $Profile = "balanced"; $ProfileSet = $true }
        "--turbo" { $Profile = "turbo"; $ProfileSet = $true }
        "--solo-fast" { $Preset = "solo-fast"; $PresetSet = $true }
        "--experimental" { $Experimental = $true }
        { $_ -like "--tracking=*" } {
            $trackingValue = $_.Substring(11)
            if ($trackingValue -notin @("local", "github", "jira", "linear")) {
                Write-Host "[!] Unknown tracking: $trackingValue (use local|github|jira|linear)" -ForegroundColor Red
                Exit-PreMutationError 1
            }
            $Tracking = $trackingValue
            $TrackingSet = $true
        }
        { $_ -like "--engine-version=*" } { $CourierEngineVersion = $_.Substring(17) }
        { $_ -like "--host=*" } { $Hosts = $_.Substring(7); $HostSet = $true }
        { $_ -like "--add-host=*" } {
            $ah = $_.Substring(11)
            if ((Get-HostFile $ah) -eq "" -and $ah -ne "agents") {
                Write-Host "[!] Unknown host: $ah" -ForegroundColor Red
                Exit-PreMutationError 1
            }
            $Hosts = "agents,$ah"
            $HostSet = $true
        }
        { $_ -like "--target=*" } {
            $ExtraTargets += $_.Substring(9)
        }
        "--reconfigure" { $Reconfigure = $true }
        "--strip-directives" { $StripDirectives = $true }
        "--dry-run" { $DryRun = $true }
        "--help" { 
            Show-InitHelp
            exit 0
        }
        default {
            if ($a -like "-*") {
                Write-Host "[!] Unknown flag: $a" -ForegroundColor Red
                Write-Host "Use --help for usage."
                Exit-PreMutationError 1
            }
            if ($TargetDir -eq "") {
                $TargetDir = $a
            } else {
                Write-Host "[!] Multiple project roots provided: $TargetDir and $a" -ForegroundColor Red
                Exit-PreMutationError 1
            }
        }
    }
}

# Validate every custom target in one post-parse pass so both --target= tokens and
# -Target parameter bindings are covered; '..' is matched as a complete path segment
# (^|[/\\])\.\.([/\\]|$), mirroring init.sh's glob set, not as a substring: a
# legitimate filename like docs/v1..v2.md must stay acceptable.
foreach ($t in $ExtraTargets) {
    if ($t.StartsWith("/") -or $t.StartsWith("\") -or $t -match '^[A-Za-z]:' -or $t -match '(^|[/\\])\.\.([/\\]|$)' -or [string]::IsNullOrWhiteSpace($t)) {
        Write-Host "[!] --target must be a project-relative path without '..': $t" -ForegroundColor Red
        Exit-PreMutationError 1
    }
}

if ($DryRun -and -not $StripDirectives) {
    Write-Host "[!] --dry-run only applies to --strip-directives" -ForegroundColor Red
    Exit-PreMutationError 1
}
# Strip mode runs before the install settings probe, banner, picker, or any
# write: it only removes directive blocks from host files, then exits.
if ($StripDirectives) {
    $stripRoot = if ($TargetDir -ne "") { $TargetDir } elseif ((Split-Path -Leaf (Split-Path -Parent $MyInvocation.MyCommand.Path)) -in @(".promptkit", "promptkit")) { Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) ".." } else { (Get-Location).Path }
    if ($TargetDir -ne "" -and -not (Test-Path -LiteralPath $TargetDir -PathType Container)) {
        Write-Host "[!] Project root not found: $TargetDir" -ForegroundColor Red
        Exit-PreMutationError 1
    }
    $stripRootPath = (Resolve-Path -LiteralPath $stripRoot).Path
    Invoke-StripDirectives -Root $stripRootPath -DryRunMode:$DryRun
    exit 0
}

# Keep installed settings on update re-runs (flags always win over installed values)
$TrackingProjection = ""
$probeRoot = if ($TargetDir -ne "") { $TargetDir } elseif ((Split-Path -Leaf (Split-Path -Parent $MyInvocation.MyCommand.Path)) -in @(".promptkit", "promptkit")) { Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) ".." } else { (Get-Location).Path }
$probeProfile = Join-Path $probeRoot "PROMPTKIT.md"
if (-not $ProfileSet -and (Test-Path $probeProfile)) {
    $ip = Select-String -Path $probeProfile -Pattern '^profile:\s*(\S+)' | Select-Object -Last 1
    if ($null -ne $ip -and $ip.Matches[0].Groups[1].Value -in @('lite', 'balanced')) {
        $Profile = $ip.Matches[0].Groups[1].Value; $ProfileSet = $true
        Write-Host "  Keeping installed profile: $Profile (pass a flag to change)" -ForegroundColor DarkGray
    } elseif ($null -ne $ip -and $ip.Matches[0].Groups[1].Value -eq 'turbo') {
        $Profile = "turbo"; $Experimental = $true; $ProfileSet = $true
        Write-Host "  Keeping installed profile: turbo (previously acknowledged --experimental)" -ForegroundColor DarkGray
    }
}
if (-not $TrackingSet -and (Test-Path $probeProfile)) {
    $it = Select-String -Path $probeProfile -Pattern '^tracking:\s*(\S+)' | Select-Object -Last 1
    if ($null -ne $it -and $it.Matches[0].Groups[1].Value -in @('local', 'github', 'jira', 'linear')) {
        $Tracking = $it.Matches[0].Groups[1].Value; $TrackingSet = $true
        if ($Tracking -eq "local") {
            $ipr = Select-String -Path $probeProfile -Pattern '^projection:\s*(\S+)' | Select-Object -Last 1
            if ($null -ne $ipr -and $ipr.Matches[0].Groups[1].Value -eq 'github') { $TrackingProjection = "github" }
        }
        $projNote = if ($TrackingProjection -ne "") { " + $TrackingProjection projection" } else { "" }
        Write-Host "  Keeping installed tracker: $Tracking$projNote (pass --tracking= to change)" -ForegroundColor DarkGray
    }
}
if (-not $HostSet -and -not $Reconfigure -and (Test-Path $probeProfile)) {
    $installedHosts = @()
    foreach ($h in $KnownHostsList) {
        # gemini and codex map to AGENTS.md, so an AGENTS.md-only install would
        # otherwise re-detect as one of them instead of the universal target.
        if ($h -eq "gemini" -or $h -eq "codex") { continue }
        $hf = Get-HostFile $h
        if ($hf -ne "" -and (Test-Path (Join-Path $probeRoot $hf))) {
            $installedHosts += $h
        } elseif ($h -eq "cline" -and ((Test-Path (Join-Path $probeRoot ".clinerules")) -or (Test-Path (Join-Path $probeRoot ".clinerules/promptkit.md")))) {
            $installedHosts += $h
        } elseif ($h -eq "cursor" -and ((Test-Path (Join-Path $probeRoot ".cursorrules")) -or (Test-Path (Join-Path $probeRoot ".cursor/rules/promptkit.mdc")))) {
            $installedHosts += $h
        }
    }
    if ($installedHosts.Count -eq 0 -and (Test-Path (Join-Path $probeRoot "AGENTS.md"))) {
        $installedHosts += "agents"
    }
    if ($installedHosts.Count -gt 0) {
        $Hosts = ($installedHosts | Select-Object -Unique) -join ','
        $HostSet = $true
        Write-Host "  Keeping installed hosts: $Hosts (pass -Hosts or -Reconfigure to change)" -ForegroundColor DarkGray
    }
}

# Show the banner and collect profile/tracker choices only for an interactive first-time setup.
if ((-not $ProfileSet -and -not $Experimental) -or -not $TrackingSet) { Show-SetupBanner }
if (-not $ProfileSet -and -not $Experimental -and $UsePicker) { Select-PromptKitProfile }
if (-not $TrackingSet -and $UsePicker) { Select-PromptKitTracking }

if ($Profile -eq "turbo" -and -not $Experimental) {
    Write-Host "`n[!] --turbo requires --experimental flag" -ForegroundColor Red
    Write-Host "   Turbo uses parallel subagent waves (up to ~2x measured token cost) and is experimental." -ForegroundColor DarkGray
    Write-Host "   It still requires human approval for Level 3 (releases/tags/deploys)." -ForegroundColor DarkGray
    Write-Host "   Run: .\init.ps1 --turbo --experimental [project-root]`n" -ForegroundColor DarkGray
    Exit-PreMutationError 1
}

# Determine PromptKit OS directory and Host Project Root
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($TargetDir -ne "") {
    if (-not (Test-Path -LiteralPath $TargetDir -PathType Container)) {
        Write-Host "[!] Project root not found: $TargetDir" -ForegroundColor Red
        Exit-PreMutationError 1
    }
    $ProjectRoot = Resolve-Path -LiteralPath $TargetDir
} elseif ((Split-Path -Leaf $ScriptDir) -in @(".promptkit", "promptkit")) {
    $ProjectRoot = Resolve-Path (Join-Path $ScriptDir "..")
} else {
    $ProjectRoot = Resolve-Path "."
}

$ProjectRootPath = if ($ProjectRoot.Path) { $ProjectRoot.Path } else { $ProjectRoot.ToString() }

# Fresh-project detection (before any writes): a project with no tracked files
# (git) or no non-hidden top-level entries (non-git) has no code yet, so the
# install hint should point at pk:onboard repo intake instead of assuming an
# existing codebase. A missing or failing git probe degrades to the non-git
# check, so a broken git binary can never fail the install here.
$FreshProject = $false
$gitProbe = Get-Command git -ErrorAction SilentlyContinue
$gitOk = $false
if ($gitProbe) {
    & git -C $ProjectRootPath rev-parse --is-inside-work-tree *> $null
    $gitOk = ($LASTEXITCODE -eq 0)
}
if ($gitOk) {
    # Installer-owned paths are not project content: the courier extracts the
    # kit into .promptkit/ before running the installer, and a submodule install
    # adds a .promptkit gitlink plus .gitmodules. Counting either as "the project
    # has code" would suppress the hint in exactly the two flows a fresh project
    # uses, so both are excluded from the tracked and dirty counts.
    $tracked = @(git -C $ProjectRootPath ls-files -- . ':!.promptkit' ':!.gitmodules' 2>$null)
    $dirty = @(git -C $ProjectRootPath status --porcelain -- . ':!.promptkit' ':!.gitmodules' 2>$null)
    if ($tracked.Count -eq 0 -and $dirty.Count -eq 0) { $FreshProject = $true }
} else {
    $topLevel = @(Get-ChildItem -LiteralPath $ProjectRootPath -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne ".promptkit" -and $_.Name -ne ".gitmodules" })
    if ($topLevel.Count -eq 0) { $FreshProject = $true }
}

$DocDirs = @(
    "docs/tasks",
    "docs/specs",
    "docs/adrs",
    "docs/tests"
)

$ProjectProfile = Join-Path $ProjectRoot "PROMPTKIT.md"
$TemplateProfile = Join-Path $ScriptDir "templates/project-profile-template.md"
$DesignProfile = Join-Path $ProjectRoot "DESIGN.md"
$DocsDir = Join-Path $ProjectRoot "docs"
$StateTracker = Join-Path $DocsDir "STATE.md"
$TemplateState = Join-Path $ScriptDir "templates/state-tracker-template.md"
$GitHubDir = Join-Path $ProjectRoot ".github"
$PrTemplateTarget = Join-Path $GitHubDir "pull_request_template.md"
$TemplatePr = Join-Path $ScriptDir "templates/pull-request-template.md"
$IssueTemplateDir = Join-Path $GitHubDir "ISSUE_TEMPLATE"
$TaskTemplateTarget = Join-Path $IssueTemplateDir "task.md"
$TemplateTask = Join-Path $ScriptDir "templates/github-issue-template.md"
$EngineDir = Split-Path $ScriptDir -Leaf

# #819: a courier install carries no .promptkit/.git, so a later direct run of this
# script (--solo-fast, --lite, --add-host, --reconfigure, a bare rerun) has no git
# metadata to resolve and used to stamp "unknown" over a valid v2.6.x identity. When
# .git is absent and --engine-version= was not passed, reuse the identity the project
# already carries instead of degrading it. This is display-only: a project with no
# usable stamp still installs, stamped "unknown" exactly as before.
function Get-StateStampEngineIdentity([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $stampLine = $null
    foreach ($candidateLine in [System.IO.File]::ReadAllLines($Path)) {
        if ($candidateLine -match '^- \*\*Engine Version\*\*:') { $stampLine = $candidateLine; break }
    }
    if ($null -eq $stampLine) { return $null }
    # A template placeholder row ("[YYYY-MM-DD]") is not an installed stamp.
    if ($stampLine.Contains('[')) { return $null }
    $stampMatch = [regex]::Match($stampLine, '^- \*\*Engine Version\*\*:[ \t]*(\S+)[ \t]*@[ \t]*(\S*)')
    if (-not $stampMatch.Success) { return $null }
    $stampSha = $stampMatch.Groups[2].Value
    if ([string]::IsNullOrWhiteSpace($stampSha)) { $stampSha = "unknown" }
    return [pscustomobject]@{ Version = $stampMatch.Groups[1].Value; Sha = $stampSha }
}

function Get-DirectiveStampEngineIdentity([string]$Root) {
    foreach ($stampHost in (@("agents") + $KnownHostsList)) {
        $stampRel = Get-HostFile $stampHost
        if ([string]::IsNullOrWhiteSpace($stampRel)) { continue }
        $stampPath = Join-Path $Root $stampRel
        if (-not (Test-Path -LiteralPath $stampPath -PathType Leaf)) { continue }
        $stampLine = $null
        foreach ($candidateLine in [System.IO.File]::ReadAllLines($stampPath)) {
            if ($candidateLine -match '^[ \t]*Engine:[ \t]*') { $stampLine = $candidateLine; break }
        }
        if ($null -eq $stampLine) { continue }
        if ($stampLine.Contains('[')) { continue }
        $stampMatch = [regex]::Match($stampLine, '^[ \t]*Engine:[ \t]*(\S+)[ \t]*\(([^)]*)\)')
        if (-not $stampMatch.Success) { continue }
        # A host that already says "unknown" (or carries a value the identity
        # grammar would reject) must not stop the scan: a later host file can
        # still hold a recoverable stamp (#819).
        $stampVersion = $stampMatch.Groups[1].Value
        if ($stampVersion -eq "unknown" -or $stampVersion -notmatch '^[A-Za-z0-9._+-]+$') { continue }
        $stampSha = $stampMatch.Groups[2].Value
        if ([string]::IsNullOrWhiteSpace($stampSha)) { $stampSha = "unknown" }
        return [pscustomobject]@{ Version = $stampVersion; Sha = $stampSha }
    }
    return $null
}

# Stamp the installed engine identity (#545). Must never fail the install: unresolved
# values degrade to "unknown", which pk:sync reports as its own state, not an error.
# Never add -abbrev=0 here: it discards commit distance (measured: v1.10.1 vs
# v1.10.1-12-ge78fde0), hiding exactly the drift the stamp exists to expose. -match
# excludes the repo's non-release backup/* tags, which describe would otherwise pick.
$EngineVersion = "unknown"
$EngineSha = "unknown"
# Precedence: git metadata in the kit checkout, then an explicit --engine-version=
# from the courier, then the identity the project already carries (#819). The flag
# stays ignored when .git exists: a real checkout is authoritative, and a hostile tag
# inside it must degrade to "unknown" rather than be overridable by a caller.
$hasGitDir = Test-Path -LiteralPath (Join-Path $ScriptDir ".git")
try {
    if ($hasGitDir) {
        if (Get-Command git -ErrorAction SilentlyContinue) {
            $describeOutput = git -C $ScriptDir describe --tags --match "v[0-9]*" 2>$null
            $describeExit = $LASTEXITCODE
            $described = $describeOutput | Select-Object -First 1
            if ($describeExit -eq 0 -and -not [string]::IsNullOrWhiteSpace($described)) { $EngineVersion = "$described".Trim() }
            $shaOutput = git -C $ScriptDir rev-parse --short HEAD 2>$null
            $shaExit = $LASTEXITCODE
            $shortSha = $shaOutput | Select-Object -First 1
            if ($shaExit -eq 0 -and -not [string]::IsNullOrWhiteSpace($shortSha)) { $EngineSha = "$shortSha".Trim() }
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($CourierEngineVersion)) {
        $EngineVersion = $CourierEngineVersion
    }
} catch {
    $EngineVersion = "unknown"
    $EngineSha = "unknown"
}


# `git describe` output is influenced by any tag an attacker can push to the kit repo, and
# both values are substituted into the directive below. A legal git ref may contain '$',
# which PowerShell's -replace reads as a substitution reference in the REPLACEMENT text
# ($1, $&, ${name}). Legitimate describe and short-SHA output only ever uses [A-Za-z0-9._+-],
# so anything else is rejected at the source and degrades to "unknown" like any other
# unresolved value: the stamp stays display-only and no tag can rewrite the directive.
if ($EngineVersion -notmatch '^[A-Za-z0-9._+-]+$') { $EngineVersion = "unknown" }
if ($EngineSha -notmatch '^[A-Za-z0-9._+-]+$') { $EngineSha = "unknown" }

# #819: no .git and no --engine-version= means this is a later direct run against a
# courier install. Prefer the stamp the project already carries over degrading it.
if ($EngineVersion -eq "unknown" -and -not $hasGitDir) {
    $stampIdentity = Get-StateStampEngineIdentity $StateTracker
    if ($null -ne $stampIdentity) {
        $EngineVersion = $stampIdentity.Version
        $EngineSha = $stampIdentity.Sha
        if ($EngineVersion -notmatch '^[A-Za-z0-9._+-]+$') { $EngineVersion = "unknown" }
        if ($EngineSha -notmatch '^[A-Za-z0-9._+-]+$') { $EngineSha = "unknown" }
    }
    if ($EngineVersion -eq "unknown") {
        $stampIdentity = Get-DirectiveStampEngineIdentity $ProjectRoot
        if ($null -ne $stampIdentity) {
            $EngineVersion = $stampIdentity.Version
            $EngineSha = $stampIdentity.Sha
            if ($EngineVersion -notmatch '^[A-Za-z0-9._+-]+$') { $EngineVersion = "unknown" }
            if ($EngineSha -notmatch '^[A-Za-z0-9._+-]+$') { $EngineSha = "unknown" }
        }
    }
}

# Escape a value for use as .NET replacement text, where '$' introduces a substitution
# reference. Doubling every '$' makes it literal.
function ConvertTo-LiteralReplacement([string]$value) {
    if ($null -eq $value) { return "" }
    return $value -replace '\$', '$$$$'
}

if (Test-Path -LiteralPath $DesignProfile) {
    Write-Host "  [✓] DESIGN.md detected (brand identity & anti-slop rules)" -ForegroundColor DarkGray
}# 2b. Host probing + selection (which AI assistants get directive files)
# Probes are best-effort suggestions only; the TTY menu (or --host=) is authoritative.
# AGENTS.md is always created fresh as the universal fallback standard.
if ($HostSet) {
    foreach ($h in ($Hosts -split ',')) {
        if ((Get-HostFile $h) -eq "") {
            Write-Host "[!] Unknown host: $h (use comma-separated from: $($KnownHostsList -join ','))" -ForegroundColor Red
            Exit-PreMutationError 1
        }
    }
}
function Test-HostDetected($Name) {
    $hf = Get-HostFile $Name
    if ($hf -ne "" -and (Test-Path (Join-Path $probeRoot $hf))) { return $true }
    if ($Name -eq "cline" -and ((Test-Path (Join-Path $probeRoot ".clinerules")) -or (Test-Path (Join-Path $probeRoot ".clinerules/promptkit.md")))) { return $true }
    if ($Name -eq "cursor" -and ((Test-Path (Join-Path $probeRoot ".cursorrules")) -or (Test-Path (Join-Path $probeRoot ".cursor/rules/promptkit.mdc")))) { return $true }
    switch ($Name) {
        "claude" { return ($null -ne (Get-Command claude -ErrorAction SilentlyContinue)) }
        "opencode" { return ($null -ne (Get-Command opencode -ErrorAction SilentlyContinue)) -or (Test-Path (Join-Path $HOME ".config/opencode")) }
        "cursor" { return ($null -ne (Get-Command cursor -ErrorAction SilentlyContinue)) -or (Test-Path (Join-Path $HOME ".cursor")) }
        "gemini" { return ($null -ne (Get-Command gemini -ErrorAction SilentlyContinue)) }
        "windsurf" { return ($null -ne (Get-Command windsurf -ErrorAction SilentlyContinue)) -or (Test-Path (Join-Path $HOME ".windsurf")) }
        "copilot" { return ($null -ne (Get-Command copilot -ErrorAction SilentlyContinue)) }
        "cline" { return (Test-Path (Join-Path $HOME ".config/cline")) -or (Test-Path (Join-Path $HOME ".cline")) }
        "trae" { return ($null -ne (Get-Command trae -ErrorAction SilentlyContinue)) }
        "aider" { return ($null -ne (Get-Command aider -ErrorAction SilentlyContinue)) }
        default { return $false }
    }
}
$DetectedHosts = @()
if (-not $HostSet) {
    foreach ($h in $KnownHostsList) {
        if (Test-HostDetected $h) { $DetectedHosts += $h }
    }
}
$IsTTY = $UsePicker
if (-not $HostSet -and -not $IsTTY) {
    # Non-interactive: a single unambiguous probe hit wins; zero or many
    # fall back to the deterministic default pair (never guess among several).
    if ($DetectedHosts.Count -eq 1) {
        $Hosts = $DetectedHosts[0]
        $HostSet = $true
    }
}
if (-not $HostSet -and $IsTTY) { Select-PromptKitHosts }
if ($ProfileInteractive -or $TrackingInteractive -or $HostInteractive) { Review-PromptKitSetup }

Write-Host "`n🚀 Initializing PromptKit OS ($Profile profile)..." -ForegroundColor Cyan
Write-Host "   Host Project: $ProjectRoot" -ForegroundColor DarkGray
Write-Host "   Engine Path:  $ScriptDir" -ForegroundColor DarkGray
Write-Host "   Profile:      $Profile" -ForegroundColor DarkGray
Write-Host "   Tracking:     $Tracking" -ForegroundColor DarkGray
if ($Profile -eq "turbo") {
    Write-Host "   ⚠️  Turbo: up to ~2x measured token cost, experimental, parallel waves. Human approval still required for L3." -ForegroundColor Yellow
}
if ($Profile -eq "lite") {
    Write-Host "   ✨ Lite: 6 utility workflows, <1,500 tok, 80% value — perfect for onboarding" -ForegroundColor Green
}
Write-Host ""

if ($env:PROMPTKIT_NO_PREFLIGHT -eq '1') {
    Write-Output 'PREFLIGHT|SKIPPED|USER_OPT_OUT'
} else {
    $savedExitCode = $global:LASTEXITCODE
    try {
        & (Join-Path $ScriptDir 'scripts/check-harness-security.ps1') -Root $ProjectRootPath
        if ($LASTEXITCODE -ne 0) {
            Write-Output 'PREFLIGHT|ADVISORY|Review findings or incomplete checks; installation continues'
        }
    } catch {
        Write-Output 'PREFLIGHT|INCOMPLETE|SCANNER_UNAVAILABLE'
    } finally {
        $global:LASTEXITCODE = $savedExitCode
    }
}


# 3. Detect Agent Files or Default to AGENTS.md
$AgentFileCandidates = @(
    "AGENTS.md",
    "CLAUDE.md",
    # GEMINI.md is deliberately absent: gemini resolves to AGENTS.md, and a
    # pre-existing GEMINI.md must not be picked up as an injection target or the
    # directive lands in both files again (issue #764). --target=GEMINI.md still
    # works when a project deliberately wants that file.
    ".cursorrules",
    ".cursor/rules/promptkit.mdc",
    ".windsurfrules",
    ".github/copilot-instructions.md",
    ".clinerules",
    ".clinerules/promptkit.md",
    ".traerules",
    ".opencode/rules.md",
    "CONVENTIONS.md"   # Aider conventions file
)

function Test-IsManagedDestination {
    param([string]$CandidatePath)
    $canonCand = Resolve-CanonicalPath $CandidatePath
    $managed = @($ProjectProfile, $StateTracker, $PrTemplateTarget, $TaskTemplateTarget)
    $comparison = if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
        [System.StringComparison]::OrdinalIgnoreCase
    } else {
        [System.StringComparison]::Ordinal
    }
    foreach ($m in $managed) {
        $canonM = Resolve-CanonicalPath $m
        if ($canonCand.Equals($canonM, $comparison)) {
            return $true
        }
    }
    return $false
}

function Add-TargetUnique {
    param([string]$TargetPath)
    $canonWant = Resolve-CanonicalPath $TargetPath
    $comparison = if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
        [System.StringComparison]::OrdinalIgnoreCase
    } else {
        [System.StringComparison]::Ordinal
    }
    foreach ($existing in $script:TargetsFound) {
        $canonExist = Resolve-CanonicalPath $existing
        if ($canonWant.Equals($canonExist, $comparison)) {
            return $false
        }
    }
    $script:TargetsFound += $TargetPath
    return $true
}

$TargetsFound = @()
foreach ($file in $AgentFileCandidates) {
    $path = Join-Path $ProjectRoot $file
    if (Test-Path -LiteralPath $path) {
        if (Test-Path -LiteralPath $path -PathType Container) {
            if ($file -eq ".clinerules") {
                Add-TargetUnique (Join-Path $path "promptkit.md") | Out-Null
            }
        } else {
            Add-TargetUnique $path | Out-Null
        }
    }
}

# Custom --target paths (F06 - P2, R6 - P2, R7 - P2)
foreach ($xp in $ExtraTargets) {
    $xfull = Join-Path $ProjectRoot $xp
    if (Test-IsManagedDestination $xfull) {
        throw "Error: Custom target cannot be a managed PromptKit OS file: $xp"
    }
    if (Test-Path -LiteralPath $xfull -PathType Container) {
        throw "Error: Target destination cannot be a directory: $xp"
    }
    if (Add-TargetUnique $xfull) {
        Write-Host "  [+] Added custom target: $xp" -ForegroundColor Green
    }
}

function Register-TargetFile($Rel) {
    $want = Join-Path $ProjectRoot $Rel
    if ($Rel -eq ".clinerules") {
        if (Test-Path -LiteralPath $want -PathType Leaf) {
            # Existing file layout
        } elseif (Test-Path -LiteralPath $want -PathType Container) {
            $want = Join-Path $want "promptkit.md"
        } else {
            $want = Join-Path $want "promptkit.md"
        }
    }
    return (Add-TargetUnique $want)
}

$Fresh = ($TargetsFound.Count -eq 0)
if ($HostSet -and $Hosts -ne "") {
    foreach ($h in ($Hosts -split ',')) {
        $rel = Get-HostFile $h.Trim()
        if (Register-TargetFile $rel) {
            Write-Host "  [+] Added host configuration: $rel" -ForegroundColor Green
        }
    }
}
if ($Fresh) {
    Register-TargetFile "AGENTS.md" | Out-Null
    if ($HostSet -and $Hosts -ne "") {
        foreach ($h in ($Hosts -split ',')) {
            $rel = Get-HostFile $h.Trim()
            if ($rel -eq "AGENTS.md") { continue }
            Register-TargetFile $rel | Out-Null
        }
    } else {
        Register-TargetFile "CLAUDE.md" | Out-Null
    }
    $created = @($TargetsFound | ForEach-Object {
        $_.Substring($ProjectRootPath.Length).TrimStart("\", "/") -replace "\\", "/"
    }) -join ' '
    Write-Host "  [+] Created default agent configurations: $created" -ForegroundColor Green
}

# 4. Containment Verification (F04 - P2)
$AllDestinations = @($ProjectProfile, $StateTracker, $PrTemplateTarget, $TaskTemplateTarget) + $TargetsFound
foreach ($dest in $AllDestinations) {
    if (-not (Test-PathContained $ProjectRoot $dest)) {
        $relDest = if ($dest.StartsWith($ProjectRootPath)) {
            $dest.Substring($ProjectRootPath.Length).TrimStart("\", "/") -replace "\\", "/"
        } else {
            $dest -replace "\\", "/"
        }
        [System.Console]::Error.WriteLine("Error: Target destination escapes project root: $relDest")
        throw "Error: Target destination escapes project root: $relDest"
    }
}

# 5. Directive Block (Loaded from Canonical Template based on profile)
# Path-bounded: a bare StartsWith also accepts a sibling directory (project
# "...\pro", kit "...\project"), and Substring then emits a truncated reference
# such as "ject". When the kit root IS the project root, "." is the only
# truthful relative reference.
$KitRootFull = [System.IO.Path]::GetFullPath($ProjectRootPath).TrimEnd('\', '/')
$KitDirFull = [System.IO.Path]::GetFullPath($ScriptDir).TrimEnd('\', '/')
$KitDirRel = if ($KitDirFull -ieq $KitRootFull) {
    "."
} elseif ($KitDirFull.StartsWith($KitRootFull + '/', [System.StringComparison]::OrdinalIgnoreCase) -or
          $KitDirFull.StartsWith($KitRootFull + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
    $KitDirFull.Substring($KitRootFull.Length).TrimStart('\', '/') -replace '\\', '/'
} else {
    ".promptkit"
}

# Kit staging awareness: the directive references $KitDirRel/workflows/...;
# when the engine ran from outside the project and nothing staged the kit at
# .promptkit/ (courier or submodule), those references dangle. The upgrade
# hints must not point at a path that does not exist in the project, so the
# summary warns and names the staging commands instead.
#
# "Staged" means a COMPLETE kit, not merely the files this summary happens to
# name: anywhere the directive, the workflows, and the shipped scripts are used
# together, a copy missing one of them fails at the first command that needs it.
# Completeness is defined by scripts/setup-assert-files.txt - the same manifest
# the install-door assert (scripts/check-setup-assert.ps1) validates - so there
# stays one definition of "a complete kit" instead of a third hand-maintained
# list that drifts. A missing manifest is itself an incomplete kit, so this
# check fails toward the warning rather than advertising an upgrade path it
# cannot verify.
$KitDangling = $false
# $KitPartial separates the two dangling cases, because the recovery differs:
# nothing at .promptkit/ can be staged by the documented commands, while an
# incomplete copy must be removed first - the courier refuses a non-empty
# destination without --force, and "git submodule add" refuses an existing
# directory outright.
$KitPartial = $false
# $KitDoor records which delivery door produced the copy at .promptkit/, because
# the recovery command differs per door: a registered git submodule is restored
# in place by "git submodule update --init --force", while a courier tarball has
# no upstream to pull from and must be replaced.
#
# Registration is a property of the PARENT repository, not of the kit directory:
# a submodule that was never initialized, or whose directory was deleted, still
# has a gitlink recorded in the parent index and a path in .gitmodules, but no
# .promptkit/.git to find. Testing only for that entry mislabels both states as
# a courier copy and then advises removing a checkout that
# "git submodule update --init --force" restores in place.
#
# Both probes run from the project root WITHOUT a .git guard: git resolves the
# enclosing work tree from any subdirectory, so a project root nested inside a
# monorepo (apps/demo) has no .git and no .gitmodules of its own while
# "git -C apps/demo ls-files -s -- .promptkit" still reports the gitlink. The
# .gitmodules fallback resolves the TOPLEVEL file and compares against the
# toplevel-relative path (prefix + rel), because a nested .gitmodules records
# "submodule.apps/demo/.promptkit.path apps/demo/.promptkit".
function Test-KitRegisteredSubmodule {
    param([string]$ProjectRoot, [string]$RelPath)
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { return $false }
    $env:GIT_OPTIONAL_LOCKS = "0"
    try {
        $entries = & git -C $ProjectRoot -c core.fsmonitor=false ls-files -s -- $RelPath 2>$null
    } catch {
        $entries = @()
    } finally {
        Remove-Item Env:GIT_OPTIONAL_LOCKS -ErrorAction SilentlyContinue
    }
    foreach ($entry in @($entries)) {
        if (-not $entry) { continue }
        $fields = $entry -split "`t"
        if ($fields.Count -lt 2) { continue }
        if ($fields[1] -ne $RelPath) { continue }
        if (($fields[0] -split ' ')[0] -eq '160000') { return $true }
    }
    $top = ""
    try {
        $topOut = & git -C $ProjectRoot -c core.fsmonitor=false rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -eq 0 -and $topOut) { $top = ([string]$topOut).Trim() }
    } catch {
        $top = ""
    }
    if ([string]::IsNullOrEmpty($top)) { return $false }
    $gitmodules = Join-Path $top ".gitmodules"
    if (-not (Test-Path -LiteralPath $gitmodules -PathType Leaf)) { return $false }
    $prefix = ""
    try {
        $prefixOut = & git -C $ProjectRoot -c core.fsmonitor=false rev-parse --show-prefix 2>$null
        if ($LASTEXITCODE -eq 0 -and $prefixOut) { $prefix = ([string]$prefixOut).Trim() }
    } catch {
        $prefix = ""
    }
    $full = ($prefix + $RelPath) -replace '\\', '/'
    try {
        $paths = & git config -f $gitmodules --get-regexp '^submodule\..*\.path$' 2>$null
    } catch {
        $paths = @()
    }
    foreach ($line in @($paths)) {
        if (-not $line) { continue }
        if ((($line -split ' ')[-1] -replace '\\', '/') -eq $full) { return $true }
    }
    return $false
}

$KitDoor = "none"
if ($KitDirRel -eq ".promptkit") {
    $stagedRoot = Join-Path $ProjectRootPath ".promptkit"
    $kitManifest = Join-Path $ScriptDir "scripts/setup-assert-files.txt"
    if (Test-Path -LiteralPath $stagedRoot) {
        $KitPartial = $true
    }
    if ((Test-Path -LiteralPath (Join-Path $stagedRoot ".git")) -or (Test-KitRegisteredSubmodule -ProjectRoot $ProjectRootPath -RelPath ".promptkit")) {
        $KitDoor = "submodule"
    } elseif ($KitPartial) {
        $KitDoor = "courier"
    }
    $stagedInstaller = Join-Path $stagedRoot "init.ps1"
    if (-not (Test-Path -LiteralPath $stagedInstaller) -or -not (Test-Path -LiteralPath $kitManifest)) {
        $KitDangling = $true
    } else {
        foreach ($row in [System.IO.File]::ReadAllLines($kitManifest)) {
            $line = $row.Trim()
            if ($line -eq '' -or $line.StartsWith('#')) { continue }
            $parts = $line.Split('|')
            if ($parts.Count -lt 2) { $KitDangling = $true; continue }
            $rel = $parts[0].Trim()
            $kind = $parts[1].Trim()
            $target = Join-Path $stagedRoot $rel
            if ($kind -eq 'dir') {
                if (-not (Test-Path -LiteralPath $target -PathType Container)) { $KitDangling = $true }
            } elseif (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                $KitDangling = $true
            }
        }
    }
}

if ($Profile -eq "lite") {
    $TemplateDirective = Join-Path $ScriptDir "templates/agent-directive-lite-template.md"
    if (-not (Test-Path -LiteralPath $TemplateDirective)) {
        Write-Host "Warning: Lite template not found, falling back to full template" -ForegroundColor Yellow
        $TemplateDirective = Join-Path $ScriptDir "templates/agent-directive-template.md"
    }
} else {
    $TemplateDirective = Join-Path $ScriptDir "templates/agent-directive-template.md"
}

if (Test-Path -LiteralPath $TemplateDirective) {
    $RawTemplate = [System.IO.File]::ReadAllText($TemplateDirective, [System.Text.Encoding]::UTF8)
    $Directive = ($RawTemplate `
        -replace '\$KIT_DIR_REL', (ConvertTo-LiteralReplacement $KitDirRel) `
        -replace '\$ENGINE_VERSION', (ConvertTo-LiteralReplacement $EngineVersion) `
        -replace '\$ENGINE_SHA', (ConvertTo-LiteralReplacement $EngineSha)).TrimEnd("`r", "`n")
} else {
    throw "Error: Canonical directive template not found at $TemplateDirective"
}

# 6. Pre-validation and Transformation Staging (F07 - P2)
$StagedTargetUpdates = [System.Collections.Generic.List[PSObject]]::new()
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

foreach ($targetPath in $TargetsFound) {
    $relTarget = if ($targetPath.StartsWith($ProjectRootPath)) {
        $targetPath.Substring($ProjectRootPath.Length).TrimStart("\", "/") -replace "\\", "/"
    } else {
        $targetPath -replace "\\", "/"
    }

    if (Test-Path -LiteralPath $targetPath -PathType Container) {
        throw "Error: Target destination cannot be a directory: $relTarget"
    }

    $content = if (Test-Path -LiteralPath $targetPath) {
        [System.IO.File]::ReadAllText($targetPath, [System.Text.Encoding]::UTF8)
    } else {
        ""
    }

    $lines = $content -split "\r?\n"
    $startIndex = -1
    $endIndex = -1
    $startCount = 0
    $endCount = 0

    for ($i = 0; $i -lt $lines.Length; $i++) {
        $trimmed = $lines[$i].Trim()
        if ($trimmed -eq "<!-- PROMPTKIT_START -->") {
            $startCount++
            if ($startIndex -eq -1) { $startIndex = $i }
        }
        if ($trimmed -eq "<!-- PROMPTKIT_END -->") {
            $endCount++
            if ($endIndex -eq -1) { $endIndex = $i }
        }
    }

    if ($startCount -gt 0 -or $endCount -gt 0) {
        if ($startCount -ne 1 -or $endCount -ne 1 -or $startIndex -ge $endIndex) {
            [System.Console]::Error.WriteLine("Error: Cannot safely update ${relTarget}: expected exactly one complete PromptKit directive block with START before END.")
            throw "Error: Cannot safely update ${relTarget}: expected exactly one complete PromptKit directive block with START before END."
        }

        $isCrlf = $content.Contains("`r`n")
        $nl = if ($isCrlf) { "`r`n" } else { "`n" }
        $targetDirective = ($Directive -split "`r?`n") -join $nl

        # Calculate exact character offsets to preserve original bytes outside the managed block
        $currentOffset = 0
        $blockStartChar = -1
        $blockEndChar = -1

        for ($i = 0; $i -lt $lines.Length; $i++) {
            $lineLen = $lines[$i].Length
            if ($i -eq $startIndex) {
                $blockStartChar = $currentOffset
            }
            if ($i -eq $endIndex) {
                $blockEndChar = $currentOffset + $lineLen
                break
            }

            $nextOffset = $currentOffset + $lineLen
            if ($nextOffset -lt $content.Length) {
                if ($content.Substring($nextOffset).StartsWith("`r`n")) {
                    $currentOffset = $nextOffset + 2
                } elseif ($content.Substring($nextOffset).StartsWith("`n")) {
                    $currentOffset = $nextOffset + 1
                } else {
                    $currentOffset = $nextOffset
                }
            } else {
                $currentOffset = $nextOffset
            }
        }

        $before = if ($blockStartChar -gt 0) { $content.Substring(0, $blockStartChar) } else { "" }
        $after = if ($blockEndChar -lt $content.Length) { $content.Substring($blockEndChar) } else { "" }

        $updated = $before + $targetDirective + $after
        $StagedTargetUpdates.Add([PSCustomObject]@{
            TargetPath = $targetPath
            Content    = $updated
            Mode       = "update"
            RelTarget  = $relTarget
        })
    } elseif (Test-Path -LiteralPath $targetPath) {
        $isCrlf = $content.Contains("`r`n")
        $targetDirective = if ($isCrlf) {
            ($Directive -split "`r?`n") -join "`r`n"
        } else {
            ($Directive -split "`r?`n") -join "`n"
        }
        $prefix = ""
        if ($content.Length -gt 0) {
            if ($content.EndsWith("`r`n")) {
                $prefix = "`r`n"
            } elseif ($content.EndsWith("`n")) {
                $prefix = "`n"
            } else {
                $prefix = if ($isCrlf) { "`r`n`r`n" } else { "`n`n" }
            }
        }
        $updated = $content + $prefix + $targetDirective
        $StagedTargetUpdates.Add([PSCustomObject]@{
            TargetPath = $targetPath
            Content    = $updated
            Mode       = "inject"
            RelTarget  = $relTarget
        })
    } else {
        $isCrlf = $Directive.Contains("`r`n")
        $targetNl = if ($isCrlf) { "`r`n" } else { "`n" }
        $targetDirective = ($Directive -split "`r?`n") -join $targetNl
        $StagedTargetUpdates.Add([PSCustomObject]@{
            TargetPath = $targetPath
            Content    = $targetDirective + $targetNl
            Mode       = "create"
            RelTarget  = $relTarget
        })
    }
}

# Issue #643: normalize the profile date metadata. An existing Profile written value
# wins over the legacy Installed field; every Installed line is dropped; exactly one
# date line remains, so reruns are idempotent and never restamp a resolved date.
# Runs before the profile: branch so a legacy label is migrated even when the profile
# has no `profile:` machine line.
function Get-NormalizedProfileDateContent {
    param(
        [string]$Content,
        [string]$Today
    )

    $lines = ($Content -replace "`r`n", "`n") -split "`n"
    $writtenIndex = -1
    $legacyIndex = -1
    for ($i = 0; $i -lt $lines.Length; $i++) {
        if ($writtenIndex -lt 0 -and $lines[$i] -match '^- \*\*Profile written\*\*: ') { $writtenIndex = $i }
        if ($legacyIndex -lt 0 -and $lines[$i] -match '^- \*\*Installed\*\*: ') { $legacyIndex = $i }
    }
    if ($writtenIndex -lt 0 -and $legacyIndex -lt 0) { return $Content }

    $datePattern = '^\d{4}-\d{2}-\d{2}$'
    if ($writtenIndex -ge 0) {
        $resolved = $lines[$writtenIndex].Substring('- **Profile written**: '.Length)
        $keep = 'written'
    } else {
        $resolved = $lines[$legacyIndex].Substring('- **Installed**: '.Length)
        $keep = 'legacy'
    }
    if ($resolved -notmatch $datePattern) { $resolved = $Today }

    $result = New-Object System.Collections.Generic.List[string]
    $emitted = $false
    foreach ($line in $lines) {
        if ($line -match '^- \*\*Installed\*\*: ') {
            if ($keep -eq 'legacy' -and -not $emitted) {
                $result.Add("- **Profile written**: $resolved")
                $emitted = $true
            }
            continue
        }
        if ($line -match '^- \*\*Profile written\*\*: ') {
            if (-not $emitted) {
                $result.Add("- **Profile written**: $resolved")
                $emitted = $true
            }
            continue
        }
        $result.Add($line)
    }
    return ($result -join "`n")
}

# Pre-calculate PROMPTKIT.md content
function Get-UpdatedProfileContent {
    param(
        [string]$CurrentContent,
        [string]$Profile,
        [string]$Tracking,
        [string]$TrackingProjection,
        [string]$EngineDir,
        [string]$Preset
    )
    $text = $CurrentContent
    $today = Get-Date -Format 'yyyy-MM-dd'
    $text = Get-NormalizedProfileDateContent $text $today
    # -split keeps a trailing empty element when the text ends with a newline, and
    # each split-filter-append pass below turns that element into a blank line;
    # init.sh writes profile/tracking/projection on adjacent lines, so strip one
    # trailing newline before every pass to keep PROMPTKIT.md byte-identical with
    # the canonical door (smoke.sh §3 diffs the two byte-for-byte) and to stop
    # blank lines accumulating on re-runs.
    if ($text -match "(?m)^profile:") {
        $text = $text -replace "\r?\n$", ""
        $lines = @($text -split "`r?\n" | Where-Object { $_ -notmatch "^profile:" })
        $lines += "profile: $Profile"
        $text = ($lines -join "`n") + "`n"
        if ($text -match "(?m)^- \*\*Profile\*\*:") {
            $text = $text -replace "(?m)^- \*\*Profile\*\*:.*", "- **Profile**: $Profile"
        }
    } else {
        $firstLine = ""
        $rest = ""
        $allLines = $text -split "`r?\n"
        if ($allLines.Length -gt 0) { $firstLine = $allLines[0] }
        if ($allLines.Length -gt 1) { $rest = ($allLines[1..($allLines.Length - 1)] -join "`n") }
        $dateLine = ""
        if ($text -notmatch "(?m)^- \*\*Profile written\*\*:") {
            $dateLine = "- **Profile written**: $today`n"
        }
        $profileSection = @"

## 0. PromptKit OS Profile
- **Profile**: $Profile
${dateLine}- **Engine**: $EngineDir
- **Upgrade**: Run ``$EngineDir/init.ps1 --balanced`` for the full Balanced profile, or ``--turbo --experimental`` for parallel waves

"@
        $text = "$firstLine`n$profileSection`n$rest`n`n"
        $text = $text -replace "\r?\n$", ""
        $lines = @($text -split "`r?\n" | Where-Object { $_ -notmatch "^profile:" })
        $lines += "profile: $Profile"
        $text = ($lines -join "`n") + "`n"
    }

    $text = $text -replace "\r?\n$", ""
    $lines = @($text -split "`r?\n" | Where-Object { $_ -notmatch "^tracking:" })
    $lines += "tracking: $Tracking"
    $text = ($lines -join "`n") + "`n"

    $text = $text -replace "\r?\n$", ""
    $lines = @($text -split "`r?\n" | Where-Object { $_ -notmatch "^projection:" })
    if (-not [string]::IsNullOrEmpty($TrackingProjection)) {
        $lines += "projection: $TrackingProjection"
    }
    $text = ($lines -join "`n") + "`n"

    if (-not [string]::IsNullOrEmpty($Preset)) {
        $text = $text -replace "
?
$", ""
        $lines = @($text -split "`r?`n" | Where-Object { $_ -notmatch "^preset:" })
        $lines += "preset: $Preset"
        $text = ($lines -join "`n") + "`n"
    }
    return $text
}

# 7. Transactional Commit with Rollback (F07 - P2)
$backupDir = Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$createdFiles = New-Object System.Collections.Generic.List[string]
$backedUpFiles = New-Object System.Collections.Generic.List[string]
$backupSources = New-Object System.Collections.Generic.List[string]

$comparison = if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
    [System.StringComparison]::OrdinalIgnoreCase
} else {
    [System.StringComparison]::Ordinal
}

$preserveBackupDir = $false

try {
    # Snapshot all existing destinations ONCE before ANY disk mutation begins (R5 - P2)
    if (Test-Path -LiteralPath $ProjectProfile) {
        $bkp = Join-Path $backupDir "PROMPTKIT.md"
        Copy-Item -LiteralPath $ProjectProfile -Destination $bkp -Force
        $backedUpFiles.Add($ProjectProfile)
        $backupSources.Add($bkp)
    }

    $bIdx = 0
    foreach ($item in $StagedTargetUpdates) {
        $tPath = $item.TargetPath
        if (Test-Path -LiteralPath $tPath) {
            $canonT = Resolve-CanonicalPath $tPath
            $alreadySnapshotted = $false
            foreach ($existingBkp in $backedUpFiles) {
                $canonExist = Resolve-CanonicalPath $existingBkp
                if ($canonT.Equals($canonExist, $comparison)) {
                    $alreadySnapshotted = $true
                    break
                }
            }
            if (-not $alreadySnapshotted) {
                $bkp = Join-Path $backupDir ("target_" + $bIdx)
                Copy-Item -LiteralPath $tPath -Destination $bkp -Force
                $backedUpFiles.Add($tPath)
                $backupSources.Add($bkp)
            }
        }
        $bIdx++
    }

    # STATE.md is mutated in place rather than staged, so it belongs in the transaction even
    # though it is not a staged target. Without this, a failure after the stamp pass restores
    # PROMPTKIT.md and the host targets but leaves an already-stamped STATE.md behind.
    if (Test-Path -LiteralPath $StateTracker) {
        $stateCanon = Resolve-CanonicalPath $StateTracker
        $alreadySnapshotted = $false
        foreach ($existingBkp in $backedUpFiles) {
            if ($stateCanon.Equals((Resolve-CanonicalPath $existingBkp), $comparison)) {
                $alreadySnapshotted = $true
                break
            }
        }
        if (-not $alreadySnapshotted) {
            $bkp = Join-Path $backupDir "STATE.md"
            Copy-Item -LiteralPath $StateTracker -Destination $bkp -Force
            $backedUpFiles.Add($StateTracker)
            $backupSources.Add($bkp)
        }
    }

    # Mark commit start only after all pre-mutation snapshots succeed and immediately
    # before any project directory or file write begins.
    if (-not (Write-TxState "COMMIT_STARTED")) {
        throw "Error: cannot record transaction start in PROMPTKIT_TX_STATUS_FILE before mutating files."
    }

    # Ensure doc directories
    foreach ($dir in $DocDirs) {
        $fullPath = Join-Path $ProjectRoot $dir
        if (-not (Test-Path -LiteralPath $fullPath)) {
            [System.IO.Directory]::CreateDirectory($fullPath) | Out-Null
            Write-Host "  [+] Created directory: $dir" -ForegroundColor Green
        }
    }

    # Commit PROMPTKIT.md
    $profileInitialContent = ""
    if (Test-Path -LiteralPath $ProjectProfile) {
        $profileInitialContent = [System.IO.File]::ReadAllText($ProjectProfile, [System.Text.Encoding]::UTF8)
    } elseif (Test-Path -LiteralPath $TemplateProfile) {
        $profileInitialContent = [System.IO.File]::ReadAllText($TemplateProfile, [System.Text.Encoding]::UTF8)
    }
    $stagedProfile = Get-UpdatedProfileContent -CurrentContent $profileInitialContent -Profile $Profile -Tracking $Tracking -TrackingProjection $TrackingProjection -EngineDir $EngineDir -Preset $Preset

    if (-not (Test-Path -LiteralPath $ProjectProfile)) {
        $createdFiles.Add($ProjectProfile)
    }
    [System.IO.File]::WriteAllText($ProjectProfile, $stagedProfile, $utf8NoBom)
    if ($backedUpFiles.Contains($ProjectProfile)) {
        Write-Host "  [✓] Updated PROMPTKIT.md profile: $Profile" -ForegroundColor Yellow
        Write-Host "  [✓] Updated PROMPTKIT.md tracking: $Tracking" -ForegroundColor Yellow
        if (-not [string]::IsNullOrEmpty($TrackingProjection)) {
            Write-Host "  [✓] Updated PROMPTKIT.md projection: $TrackingProjection" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  [+] Created: PROMPTKIT.md (project profile & guardrails)" -ForegroundColor Green
        Write-Host "  [+] Set PROMPTKIT.md profile: $Profile" -ForegroundColor Green
        Write-Host "  [✓] Updated PROMPTKIT.md tracking: $Tracking" -ForegroundColor Yellow
    }

    # Commit scaffolds
    if (-not (Test-Path -LiteralPath $StateTracker) -and (Test-Path -LiteralPath $TemplateState)) {
        $docsParent = Split-Path -Parent $StateTracker
        if (-not (Test-Path -LiteralPath $docsParent)) { [System.IO.Directory]::CreateDirectory($docsParent) | Out-Null }
        Copy-Item -LiteralPath $TemplateState -Destination $StateTracker -Force
        $createdFiles.Add($StateTracker)
        Write-Host "  [+] Created: docs/STATE.md (living project & state tracker)" -ForegroundColor Green
    }
    # STATE.md is copied verbatim, not substituted, so it needs its own stamp pass (#927):
    # validate strict UTF-8 (reject NUL/UTF-16/malformed UTF-8), preserve BOM, line endings
    # (LF/CRLF/mixed), final-newline state, and unrelated bytes, treat duplicate Engine
    # Version rows conservatively as ambiguous, and skip writes on identical bytes to keep mtime.
    $stateStampAction = "unchanged"
    $stateStampWarning = ""
    if (Test-Path -LiteralPath $StateTracker -PathType Leaf) {
        $stateRawBytes = [System.IO.File]::ReadAllBytes($StateTracker)
        if ($stateRawBytes.Length -gt 0) {
            $hasUnsupportedBom = ($stateRawBytes.Length -ge 2 -and (($stateRawBytes[0] -eq 0xFF -and $stateRawBytes[1] -eq 0xFE) -or ($stateRawBytes[0] -eq 0xFE -and $stateRawBytes[1] -eq 0xFF)))
            $hasNul = ([Array]::IndexOf($stateRawBytes, [byte]0) -ge 0)
            if ($hasUnsupportedBom -or $hasNul) {
                $stateStampAction = "skipped_encoding"
                $stateStampWarning = "[init] Warning: skipped docs/STATE.md Engine Version stamp — unsupported or malformed UTF-8 encoding (existing file preserved)."
            } else {
                $stateHasBom = ($stateRawBytes.Length -ge 3 -and $stateRawBytes[0] -eq 0xEF -and $stateRawBytes[1] -eq 0xBB -and $stateRawBytes[2] -eq 0xBF)
                $bomOffset = if ($stateHasBom) { 3 } else { 0 }
                $utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
                $stateText = $null
                try {
                    $stateText = $utf8Strict.GetString($stateRawBytes, $bomOffset, $stateRawBytes.Length - $bomOffset)
                } catch [System.Text.DecoderFallbackException] {
                    $stateStampAction = "skipped_encoding"
                    $stateStampWarning = "[init] Warning: skipped docs/STATE.md Engine Version stamp — unsupported or malformed UTF-8 encoding (existing file preserved)."
                }
                if ($null -ne $stateText) {
                    $stampRow = "- **Engine Version**: $EngineVersion @ $EngineSha"
                    $engineMatches = [regex]::Matches($stateText, '(?m)^- \*\*Engine Version\*\*:[^\r\n]*')
                    if ($engineMatches.Count -gt 1) {
                        $stateStampAction = "skipped_ambiguous"
                        $stateStampWarning = "[init] Warning: skipped docs/STATE.md Engine Version stamp — found multiple Engine Version rows (existing file preserved)."
                    } else {
                        $candidateText = $null
                        $actionCandidate = "unchanged"
                        if ($engineMatches.Count -eq 1) {
                            $candidateText = [regex]::Replace(
                                $stateText,
                                '(?m)^- \*\*Engine Version\*\*:[^\r\n]*',
                                [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $stampRow },
                                1)
                            $actionCandidate = "updated"
                        } else {
                            $lastMatch = [regex]::Match($stateText, '(?m)^- \*\*Last Updated\*\*:[^\r\n]*(\r\n|\n)?')
                            if ($lastMatch.Success) {
                                $matchedEol = $lastMatch.Groups[1].Value
                                if (-not [string]::IsNullOrEmpty($matchedEol)) {
                                    $replacementText = $lastMatch.Value + $stampRow + $matchedEol
                                } else {
                                    $sep = "`n"
                                    if ($lastMatch.Index -ge 2 -and $stateText.Substring($lastMatch.Index - 2, 2) -eq "`r`n") {
                                        $sep = "`r`n"
                                    } elseif ($lastMatch.Index -ge 1 -and $stateText[$lastMatch.Index - 1] -eq "`n") {
                                        $sep = "`n"
                                    }
                                    $replacementText = $lastMatch.Value + $sep + $stampRow
                                }
                                $candidateText = $stateText.Substring(0, $lastMatch.Index) + $replacementText + $stateText.Substring($lastMatch.Index + $lastMatch.Length)
                                $actionCandidate = "inserted"
                            }
                        }
                        if ($null -ne $candidateText) {
                            $bodyOutBytes = $utf8NoBom.GetBytes($candidateText)
                            if ($stateHasBom) {
                                $outBytes = New-Object byte[] (3 + $bodyOutBytes.Length)
                                $outBytes[0] = 0xEF; $outBytes[1] = 0xBB; $outBytes[2] = 0xBF
                                [Array]::Copy($bodyOutBytes, 0, $outBytes, 3, $bodyOutBytes.Length)
                            } else {
                                $outBytes = $bodyOutBytes
                            }
                            $bytesEqual = ($stateRawBytes.Length -eq $outBytes.Length)
                            if ($bytesEqual) {
                                for ($bi = 0; $bi -lt $stateRawBytes.Length; $bi++) {
                                    if ($stateRawBytes[$bi] -ne $outBytes[$bi]) { $bytesEqual = $false; break }
                                }
                            }
                            if (-not $bytesEqual) {
                                [System.IO.File]::WriteAllBytes($StateTracker, $outBytes)
                                $stateStampAction = $actionCandidate
                            }
                        }
                    }
                }
            }
        }
    }
    # GitHub PR/issue templates mirror the GitHub tracker: they are only useful
    # when tasks are tracked on GitHub (or projected there), so a local/jira/linear
    # install skips them instead of adding .github noise to a non-GitHub project.
    if ($Tracking -eq "github" -or $TrackingProjection -eq "github") {
        if (-not (Test-Path -LiteralPath $PrTemplateTarget) -and (Test-Path -LiteralPath $TemplatePr)) {
            $ghParent = Split-Path -Parent $PrTemplateTarget
            if (-not (Test-Path -LiteralPath $ghParent)) { [System.IO.Directory]::CreateDirectory($ghParent) | Out-Null }
            Copy-Item -LiteralPath $TemplatePr -Destination $PrTemplateTarget -Force
            $createdFiles.Add($PrTemplateTarget)
            Write-Host "  [+] Created: .github/pull_request_template.md (staff-level PR specification)" -ForegroundColor Green
        }
        if (-not (Test-Path -LiteralPath $TaskTemplateTarget) -and (Test-Path -LiteralPath $TemplateTask)) {
            $taskParent = Split-Path -Parent $TaskTemplateTarget
            if (-not (Test-Path -LiteralPath $taskParent)) { [System.IO.Directory]::CreateDirectory($taskParent) | Out-Null }
            Copy-Item -LiteralPath $TemplateTask -Destination $TaskTemplateTarget -Force
            $createdFiles.Add($TaskTemplateTarget)
            Write-Host "  [+] Created: .github/ISSUE_TEMPLATE/task.md (standard task specification)" -ForegroundColor Green
        }
    } else {
        Write-Host "  [-] Skipped: .github PR/issue templates (task tracking is '$Tracking'; they are created when tracking is GitHub or GitHub projection)" -ForegroundColor Yellow
    }

    # Commit targets
    foreach ($item in $StagedTargetUpdates) {
        $tPath = $item.TargetPath
        # Containment re-verification immediately before any disk mutation: the
        # earlier check can be raced (TOCTOU), and a swapped destination symlink
        # or parent directory would let the write escape the project root.
        if (-not (Test-PathContained $ProjectRoot $tPath)) {
            throw "Error: refusing to write outside the project root: $($item.RelTarget)"
        }
        $pDir = Split-Path -Parent $tPath
        if ($pDir -ne "" -and -not (Test-Path -LiteralPath $pDir)) {
            [System.IO.Directory]::CreateDirectory($pDir) | Out-Null
        }
        if (-not (Test-Path -LiteralPath $tPath)) {
            $createdFiles.Add($tPath)
        }
        [System.IO.File]::WriteAllText($tPath, $item.Content, $utf8NoBom)
        if ($item.Mode -eq "update") {
            Write-Host "  [✓] Updated PromptKit OS directives in: $($item.RelTarget) (profile: $Profile)" -ForegroundColor Yellow
        } else {
            Write-Host "  [+] Injected PromptKit OS directives into: $($item.RelTarget) (profile: $Profile)" -ForegroundColor Green
        }
    }
    [void](Write-TxState "COMMITTED")
} catch {
    if ($script:TxStage -eq "COMMIT_STARTED") {
        # Rollback! Containment guard: a path swapped to a symlink after staging
        # must not be deleted through, and the restore must not write through, a
        # destination that escapes the project root.
        $rollbackOk = $true
        $failedItems = New-Object System.Collections.Generic.List[string]
        for ($i = $createdFiles.Count - 1; $i -ge 0; $i--) {
            $f = $createdFiles[$i]
            if (Test-Path -LiteralPath $f) {
                if (Test-PathContained $ProjectRoot $f) {
                    try {
                        Remove-Item -LiteralPath $f -Force -ErrorAction Stop
                        if (Test-Path -LiteralPath $f) {
                            $rollbackOk = $false
                            $failedItems.Add($f)
                        }
                    } catch {
                        $rollbackOk = $false
                        $failedItems.Add($f)
                    }
                } else {
                    $rollbackOk = $false
                    $failedItems.Add($f)
                }
            }
        }
        for ($i = 0; $i -lt $backedUpFiles.Count; $i++) {
            $dest = $backedUpFiles[$i]
            $bkp = $backupSources[$i]
            if ((Test-Path -LiteralPath $bkp) -and (Test-PathContained $ProjectRoot $dest)) {
                try {
                    Copy-Item -LiteralPath $bkp -Destination $dest -Force -ErrorAction Stop
                } catch {
                    $rollbackOk = $false
                    $failedItems.Add($dest)
                }
            } else {
                $rollbackOk = $false
                $failedItems.Add($dest)
            }
        }
        if ($rollbackOk) {
            [void](Write-TxState "ROLLBACK_CONFIRMED")
            [Console]::Error.WriteLine("[init] Rolled back project file changes after setup failure.")
        } else {
            $preserveBackupDir = $true
            [void](Write-TxState "ROLLBACK_FAILED")
            [Console]::Error.WriteLine("[init] Rollback incomplete ($($failedItems -join ', ')) — preserved installer backup at: $backupDir")
        }
    } elseif ($script:TxStage -eq "ENTERED") {
        [void](Write-TxState "PRE_MUTATION_ABORT")
    }
    throw
} finally {
    if (-not $preserveBackupDir -and (Test-Path -LiteralPath $backupDir)) {
        Remove-Item -LiteralPath $backupDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
if (-not [string]::IsNullOrEmpty($stateStampWarning)) {
    [Console]::Error.WriteLine($stateStampWarning)
}
if ($stateStampAction -eq "updated" -or $stateStampAction -eq "inserted") {
    $stampShaNote = ""
    if ($EngineSha -eq "unknown") {
        if (-not $hasGitDir) {
            $stampShaNote = " (Git metadata unavailable; unknown SHA is expected for archive installations)"
        } else {
            $stampShaNote = " (Git commit SHA unavailable)"
        }
    }
    if ($stateStampAction -eq "inserted") {
        Write-Host "  [+] Stamped docs/STATE.md Engine Version -> $EngineVersion @ $EngineSha$stampShaNote" -ForegroundColor Green
    } else {
        Write-Host "  [✓] Stamped docs/STATE.md Engine Version -> $EngineVersion @ $EngineSha$stampShaNote" -ForegroundColor Yellow
    }
}

# 8. Install-door structural assert (#549). Must stay after the rollback block
# and before the banner: a non-zero result fails the install without rollback.
$assertRc = 0
try {
    & (Join-Path $ScriptDir 'scripts/check-setup-assert.ps1') -ProjectRoot $ProjectRootPath -KitDir $ScriptDir -KitDirRel $KitDirRel
    $assertRc = $LASTEXITCODE
} catch {
    Write-Output 'ASSERT|unknown|checker|INCOMPLETE'
    exit 2
}
if ($assertRc -eq 1) { exit 1 }
if ($assertRc -ne 0) {
    if ($assertRc -ne 2) { Write-Output 'ASSERT|unknown|checker|INCOMPLETE' }
    exit 2
}

# The submodule recovery command is owned by the install-door assert, not
# restated here: two hand-written copies of it disagreed, and the copy in the
# assert was the wrong one. Ask the assert for the string it prints in its own
# remedies so the summary and the assert can never drift apart again.
$KitRecoveryCommand = ""
if ($KitDoor -eq "submodule") {
    try {
        $recoveryOut = & pwsh -NoProfile -File (Join-Path $ScriptDir 'scripts/check-setup-assert.ps1') -RecoveryCommand -KitDirRel $KitDirRel 2>$null
        if ($LASTEXITCODE -eq 0 -and $recoveryOut) { $KitRecoveryCommand = ([string]($recoveryOut | Select-Object -First 1)).Trim() }
    } catch {
        $KitRecoveryCommand = ""
    }
    if ([string]::IsNullOrEmpty($KitRecoveryCommand)) {
        $KitRecoveryCommand = "git submodule update --init --force $KitDirRel"
    }
}

Write-Host "`n✨ PromptKit OS successfully configured for $ProjectRoot! ($Profile profile)" -ForegroundColor Cyan
if ($KitDangling) {
    if ($KitPartial) {
        Write-Host "   Note: .promptkit/ in this project is an incomplete copy of the kit — the directive references workflows there, so pk:* commands cannot load until the kit is complete." -ForegroundColor Yellow
        if ($KitDoor -eq "submodule") {
            Write-Host "   Restore it in place: $KitRecoveryCommand" -ForegroundColor DarkGray
            Write-Host "   (--force restores the files the submodule commit records and reverts local edits to tracked kit files; untracked files elsewhere in the kit are kept, but an untracked file sitting where a missing tracked file belongs is replaced)" -ForegroundColor DarkGray
            Write-Host "   (--init is required when the submodule was never initialized or its directory was deleted; the parent repository still records it)" -ForegroundColor DarkGray
        } else {
            Write-Host "   Replace it: Remove-Item -Recurse -Force .promptkit, then npx promptkit-os@latest (courier) or git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit" -ForegroundColor DarkGray
            Write-Host "   (a courier copy has no upstream to pull from, so it must be replaced; check .promptkit/ for local edits and untracked files first — Remove-Item -Recurse -Force deletes them)" -ForegroundColor DarkGray
            Write-Host "   (npx promptkit-os@latest --force overlays the existing directory without cleaning it, so stale files survive)" -ForegroundColor DarkGray
        }
    } else {
        Write-Host "   Note: the kit is not staged at .promptkit/ in this project — the directive references workflows there, so pk:* commands cannot load until you stage it." -ForegroundColor Yellow
        if ($KitDoor -eq "submodule") {
            Write-Host "   Restore it in place: $KitRecoveryCommand" -ForegroundColor DarkGray
            Write-Host "   (the parent repository still records the submodule; --init checks it out again)" -ForegroundColor DarkGray
        } else {
            Write-Host "   Stage the kit: npx promptkit-os@latest (courier) or git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit" -ForegroundColor DarkGray
        }
    }
}
$legacyGemini = Join-Path $ProjectRoot "GEMINI.md"
# Leaf-file test, not Test-Path alone: a DIRECTORY named GEMINI.md also satisfies
# Test-Path, and ReadAllText then throws after the install has already written its
# files, turning a successful install into exit 1 (issue #764 review).
$legacyGeminiIsFile = (Test-Path -LiteralPath $legacyGemini -PathType Leaf)
$legacyGeminiManaged = $false
if ($legacyGeminiIsFile) {
    try {
        $legacyGeminiManaged = [System.IO.File]::ReadAllText($legacyGemini).Contains('PROMPTKIT_START')
    } catch {
        # Unreadable (permissions, lock, encoding): stay silent rather than fail an
        # install that has already completed its writes.
        $legacyGeminiManaged = $false
    }
}
if ($legacyGeminiManaged) {
    Write-Host "   Note: GEMINI.md still carries a managed block from an earlier install. Gemini CLI / Antigravity read AGENTS.md, so the gemini host no longer targets GEMINI.md and this file is no longer refreshed — the stale block stays until you delete the file, and it doubles the static directive cost while it is there." -ForegroundColor Yellow
}
if ($Profile -eq "lite") {
    Write-Host "   Lite: 6 utility workflows (route, debug, commit, checkpoint, sync, profile) — 80% value, <1,500 tok" -ForegroundColor Green
    if (-not $KitDangling) {
        Write-Host "   Upgrade anytime: $KitDirRel/init.ps1 --balanced for the full Balanced profile" -ForegroundColor DarkGray
    }
} elseif ($Profile -eq "balanced") {
    Write-Host "   Balanced: 26 workflows, Level 0-3 adaptive ceremony — full power" -ForegroundColor White
    if (-not $KitDangling) {
        Write-Host "   For onboarding: $KitDirRel/init.ps1 --lite for minimal setup" -ForegroundColor DarkGray
    }
} else {
    Write-Host "   Turbo (Experimental): Balanced + parallel waves, up to ~2x measured token cost" -ForegroundColor Yellow
    Write-Host "   Human approval still required for Level 3 (releases/tags/deploys)" -ForegroundColor DarkGray
}
if ($FreshProject) {
    if ($Profile -eq "lite" -and $KitDangling) {
        Write-Host "   Fresh project (no code yet)? Ask your AI: pk:onboard for repo intake before planning (Balanced-profile workflow — stage the kit first, see above)" -ForegroundColor DarkGray
    } elseif ($Profile -eq "lite") {
        Write-Host "   Fresh project (no code yet)? Ask your AI: pk:onboard for repo intake before planning (Balanced-profile workflow; upgrade: $KitDirRel/init.ps1 --balanced)" -ForegroundColor DarkGray
    } else {
        Write-Host "   Fresh project (no code yet)? Ask your AI: pk:onboard for repo intake before planning" -ForegroundColor DarkGray
    }
}
Write-Host "   Start by asking your AI: 'pk:route', 'pk:debug', 'pk:commit', 'pk:checkpoint'`n" -ForegroundColor White
