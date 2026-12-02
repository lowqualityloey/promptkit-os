<#
.SYNOPSIS
    PromptKit OS Git Worktree Isolation Utility
.DESCRIPTION
    Creates (and seeds), lists, merges, and safely removes isolated Git worktrees
    for risky multi-file tasks, spike explorations, or subagent runs.
    Ensures .worktrees/ is excluded from git tracking.
.PARAMETER Action
    create, seed, list, merge, remove
.PARAMETER TaskId
    Identifier for the isolated worktree (e.g. task-123 or feat-auth)
#>

[CmdletBinding()]
param (
    [Parameter(Position = 0, Mandatory = $false)]
    [ValidateSet("create", "seed", "list", "merge", "remove", "status")]
    [string]$Action = "list",

    [Parameter(Position = 1, Mandatory = $false)]
    [string]$TaskId = "",

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

$ErrorActionPreference = "Stop"

# Verify inside git repository
try {
    $RepoRoot = (git rev-parse --show-toplevel).Trim()
} catch {
    Write-Error "Not inside a git repository."
    exit 1
}

$WorktreeBase = Join-Path $RepoRoot ".worktrees"

$GitIgnorePath = Join-Path $RepoRoot ".gitignore"

# Ensure .worktrees/ is ignored. Only 'create' calls this: 'list', 'seed',
# 'merge' and 'remove' must leave the checkout they inspect byte-identical (#848).
function Enable-WorktreeIgnore {
    $NeedIgnore = $true
    if (Test-Path -LiteralPath $GitIgnorePath) {
        $Content = Get-Content -LiteralPath $GitIgnorePath -Raw
        if ($Content -match "(?m)^\.worktrees/?$") {
            $NeedIgnore = $false
        }
    }
    if ($NeedIgnore) {
        Add-Content -LiteralPath $GitIgnorePath -Value "`n# PromptKit OS isolated worktrees`n.worktrees/`n"
        Write-Host "  [+] Added .worktrees/ to .gitignore" -ForegroundColor DarkGray
    }
}

# ---------------------------------------------------------------------------
# Seeding: a fresh worktree starts empty, so the gitignored PromptKit install
# (engine + docs) and the host directive files would be missing there and
# scripts/check-doctor.sh would resolve outside the project. Copy them from the
# primary checkout. Only this explicit allowlist is seeded, only when the path
# exists in the parent and is ignored by git there, and never via git add.
# ---------------------------------------------------------------------------
$SeedDirs = @(".promptkit")
# The host allowlist mirrors the installer (init.sh host_file): every host a
# PromptKit install can write a managed directive block into, so a seeded
# worktree passes scripts/check-doctor.sh exactly like the parent checkout. The
# sh and ps1 twins keep the same order and membership (#848).
$SeedFiles = @(
    "PROMPTKIT.md",
    "AGENTS.md",
    "CLAUDE.md",
    ".opencode/rules.md",
    ".cursorrules",
    ".cursor/rules/promptkit.mdc",
    ".github/copilot-instructions.md",
    ".windsurfrules",
    ".clinerules",
    ".clinerules/promptkit.md",
    ".traerules",
    "CONVENTIONS.md",
    "pk",
    "pk.cmd"
)

# Resolve the primary checkout (first entry of 'git worktree list') so seeding
# still works when this script runs from inside a linked worktree.
$SeedSource = $RepoRoot
$WorktreeList = git -C $RepoRoot worktree list --porcelain 2>$null
foreach ($WorktreeLine in $WorktreeList) {
    if ($WorktreeLine -like "worktree *") {
        $SeedSource = $WorktreeLine.Substring("worktree ".Length).Trim()
        break
    }
}

function Test-SeedIgnored {
    param([string]$RelativePath)
    git -C $SeedSource check-ignore -q -- $RelativePath 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Copy-SeedDirectory {
    param([string]$Source, [string]$Destination)
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    Get-ChildItem -LiteralPath $Source -Force | Where-Object { $_.Name -ne ".git" } | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $Destination -Recurse -Force
    }
}

function Invoke-SeedWorktree {
    param([string]$TargetPath)

    if (-not (Test-Path -LiteralPath $TargetPath -PathType Container)) {
        Write-Warning "Seed target does not exist: $TargetPath"
        return 1
    }
    $ResolvedTarget = (Resolve-Path -LiteralPath $TargetPath).Path
    $ResolvedSource = (Resolve-Path -LiteralPath $SeedSource).Path
    if ($ResolvedTarget -eq $ResolvedSource) {
        Write-Host "  [i] Nothing to seed: $TargetPath is the primary PromptKit checkout." -ForegroundColor DarkGray
        return 0
    }

    $Seeded = New-Object System.Collections.Generic.List[string]
    $Failures = 0

    foreach ($Rel in $SeedDirs) {
        $Src = Join-Path $SeedSource $Rel
        $Dst = Join-Path $TargetPath $Rel
        if (-not (Test-Path -LiteralPath $Src -PathType Container)) { continue }
        if (-not (Test-SeedIgnored -RelativePath $Rel)) { continue }
        try {
            Copy-SeedDirectory -Source $Src -Destination $Dst
            $Seeded.Add("$Rel/")
        } catch {
            Write-Warning "Failed to seed ${Rel}: $_"
            $Failures++
        }
    }

    foreach ($Rel in $SeedFiles) {
        $Src = Join-Path $SeedSource $Rel
        $Dst = Join-Path $TargetPath $Rel
        if (-not (Test-Path -LiteralPath $Src -PathType Leaf)) { continue }
        if (-not (Test-SeedIgnored -RelativePath $Rel)) { continue }
        try {
            $Parent = Split-Path -Parent $Dst
            if (-not (Test-Path -LiteralPath $Parent)) {
                New-Item -ItemType Directory -Path $Parent -Force | Out-Null
            }
            Copy-Item -LiteralPath $Src -Destination $Dst -Force
            $Seeded.Add($Rel)
        } catch {
            Write-Warning "Failed to seed ${Rel}: $_"
            $Failures++
        }
    }

    if ($Seeded.Count -eq 0) {
        Write-Host "  [i] No gitignored PromptKit files found in $SeedSource; nothing to seed." -ForegroundColor DarkGray
    } else {
        Write-Host "  🌱 Seeded $($Seeded.Count) gitignored path(s) from ${SeedSource}:" -ForegroundColor DarkGray
        foreach ($Rel in $Seeded) {
            Write-Host "     + $Rel" -ForegroundColor DarkGray
        }
        if (Test-Path -LiteralPath (Join-Path $TargetPath ".promptkit/scripts/check-doctor.sh") -PathType Leaf) {
            Write-Host "  Verify inside the worktree: bash .promptkit/scripts/check-doctor.sh" -ForegroundColor DarkGray
        }
    }

    return $Failures
}

switch ($Action) {
    "create" {
        if ([string]::IsNullOrWhiteSpace($TaskId)) {
            Write-Error "TaskId is required for 'create'. Example: .\scripts\isolate-worktree.ps1 create task-42"
            exit 1
        }
        $BranchName = "worktree/$TaskId"
        $TargetPath = Join-Path $WorktreeBase $TaskId

        if (Test-Path $TargetPath) {
            Write-Warning "Worktree path already exists: $TargetPath"
            exit 0
        }

        Enable-WorktreeIgnore

        if (-not (Test-Path $WorktreeBase)) {
            New-Item -ItemType Directory -Path $WorktreeBase -Force | Out-Null
        }

        Write-Host "🌿 Creating isolated worktree at $TargetPath on branch '$BranchName'..." -ForegroundColor Cyan
        git worktree add -b $BranchName $TargetPath
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Failed to create worktree at $TargetPath."
            exit $LASTEXITCODE
        }
        Write-Host "  ✅ Worktree created successfully." -ForegroundColor Green
        $SeedFailures = Invoke-SeedWorktree -TargetPath $TargetPath
        if ($SeedFailures -ne 0) {
            Write-Warning "Some gitignored PromptKit files could not be seeded."
        }
        Write-Host "  To enter worktree: cd $TargetPath" -ForegroundColor DarkGray
    }

    "seed" {
        if ([string]::IsNullOrWhiteSpace($TaskId)) {
            $TopLevel = git rev-parse --show-toplevel 2>$null
            if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($TopLevel)) {
                Write-Error "Not inside a git worktree or repository."
                exit 1
            }
            $TargetPath = $TopLevel.Trim()
        } else {
            $TargetPath = Join-Path $WorktreeBase $TaskId
        }
        if (-not (Test-Path -LiteralPath $TargetPath -PathType Container)) {
            Write-Error "Worktree to seed does not exist: $TargetPath"
            exit 1
        }
        Write-Host "🌱 Seeding gitignored PromptKit files into $TargetPath..." -ForegroundColor Cyan
        $SeedFailures = Invoke-SeedWorktree -TargetPath $TargetPath
        if ($SeedFailures -ne 0) {
            exit 1
        }
    }

    { $_ -in @("list", "status") } {
        Write-Host "📋 Active Git Worktrees:" -ForegroundColor Cyan
        git worktree list
    }

    "merge" {
        if ([string]::IsNullOrWhiteSpace($TaskId)) {
            Write-Error "TaskId is required for 'merge'. Example: .\scripts\isolate-worktree.ps1 merge task-42"
            exit 1
        }
        $BranchName = "worktree/$TaskId"
        Write-Host "🔀 Merging branch '$BranchName' into current branch..." -ForegroundColor Cyan
        git merge $BranchName
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Failed to merge branch '$BranchName'."
            exit $LASTEXITCODE
        }
        Write-Host "  ✅ Merge completed. Remember to remove the worktree with 'remove $TaskId' when finished." -ForegroundColor Green
    }

    "remove" {
        if ([string]::IsNullOrWhiteSpace($TaskId)) {
            Write-Error "TaskId is required for 'remove'. Example: .\scripts\isolate-worktree.ps1 remove task-42"
            exit 1
        }
        $BranchName = "worktree/$TaskId"
        $TargetPath = Join-Path $WorktreeBase $TaskId

        Write-Host "🧹 Removing worktree at $TargetPath..." -ForegroundColor Cyan
        if (Test-Path $TargetPath) {
            if ($Force) {
                git worktree remove $TargetPath --force
                if ($LASTEXITCODE -ne 0) {
                    Write-Error "Failed to forcefully remove worktree at $TargetPath."
                    exit $LASTEXITCODE
                }
            } else {
                try {
                    $originalEAP = $ErrorActionPreference
                    $ErrorActionPreference = "Continue"
                    $result = git worktree remove $TargetPath 2>&1
                    if ($LASTEXITCODE -ne 0) {
                        Write-Error "Worktree has uncommitted changes or unmerged branches.`nUse -Force to forcefully remove it."
                        exit 1
                    }
                } finally {
                    $ErrorActionPreference = $originalEAP
                }
            }
        } else {
            git worktree prune
            if ($LASTEXITCODE -ne 0) {
                Write-Error "Failed to prune git worktree."
                exit $LASTEXITCODE
            }
        }

        # Optional branch deletion
        $branchExists = git branch --list $BranchName
        if ($branchExists) {
            if ($Force) {
                git branch -D $BranchName
                if ($LASTEXITCODE -ne 0) {
                    Write-Error "Failed to forcefully delete branch $BranchName."
                    exit $LASTEXITCODE
                }
                Write-Host "  [-] Force deleted branch $BranchName" -ForegroundColor DarkGray
            } else {
                try {
                    $originalEAP = $ErrorActionPreference
                    $ErrorActionPreference = "Continue"
                    $result = git branch -d $BranchName 2>&1
                    if ($LASTEXITCODE -ne 0) {
                        Write-Error "Branch $BranchName is not fully merged.`nUse -Force to forcefully delete it."
                        exit 1
                    }
                    Write-Host "  [-] Deleted branch $BranchName" -ForegroundColor DarkGray
                } finally {
                    $ErrorActionPreference = $originalEAP
                }
            }
        }
        Write-Host "  ✅ Worktree cleaned up successfully." -ForegroundColor Green
    }
}
