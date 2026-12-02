# PromptKit OS Git Worktree Isolation Tests (PowerShell)
# Verifies worktree creation, seeding of gitignored PromptKit files, error handling
# on collisions, merge failure detection, and safe removal.

[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = (Resolve-Path (Join-Path $scriptDir "..\..")).Path
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("pk-worktree-test-" + [System.Guid]::NewGuid().ToString("N"))

try {
    New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
    $testRepo = Join-Path $testRoot "repo"
    New-Item -ItemType Directory -Path $testRepo -Force | Out-Null

    Push-Location $testRepo
    git init -b main | Out-Null
    git config user.name "PromptKit Test"
    git config user.email "test@promptkit.dev"

    Set-Content -Path "README.md" -Value "# Initial"
    git add README.md
    git commit -m "initial commit" | Out-Null

    # Fixtures: a gitignored PromptKit install + host directives, like a real install.
    New-Item -ItemType Directory -Path ".promptkit/scripts" -Force | Out-Null
    Set-Content -Path ".promptkit/scripts/check-doctor.ps1" -Value @'
param()
$engineRoot = Split-Path -Parent $PSScriptRoot
Get-Content (Join-Path $engineRoot "VERSION")
'@
    Set-Content -Path ".promptkit/scripts/check-doctor.sh" -Value @'
#!/usr/bin/env bash
cat "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/VERSION"
'@
    Set-Content -Path ".promptkit/VERSION" -Value "1.2.3 (deadbee)"
    Set-Content -Path "PROMPTKIT.md" -Value "# PromptKit fixture`nprofile: balanced"
    Set-Content -Path "AGENTS.md" -Value "# Agent directives fixture"
    # Host directive fixtures: the full installer allowlist, so seeding is proven
    # against every host file the installer can write (#848).
    Set-Content -Path "CLAUDE.md" -Value "# Claude directives fixture"
    New-Item -ItemType Directory -Path ".opencode", ".cursor/rules", ".clinerules", ".github" -Force | Out-Null
    Set-Content -Path ".opencode/rules.md" -Value "# OpenCode rules fixture"
    Set-Content -Path ".cursorrules" -Value "# Cursor legacy rules fixture"
    Set-Content -Path ".cursor/rules/promptkit.mdc" -Value "# Cursor rules fixture"
    Set-Content -Path ".github/copilot-instructions.md" -Value "# Copilot directives fixture"
    Set-Content -Path ".windsurfrules" -Value "# Windsurf rules fixture"
    Set-Content -Path ".clinerules/promptkit.md" -Value "# Cline directory rules fixture"
    Set-Content -Path ".traerules" -Value "# Trae rules fixture"
    Set-Content -Path "CONVENTIONS.md" -Value "# Aider conventions fixture"
    Set-Content -Path "pk" -Value "fixture"
    Set-Content -Path ".env" -Value "SECRET=fixture"
    Set-Content -Path ".gitignore" -Value @"
.worktrees/
.promptkit/
PROMPTKIT.md
AGENTS.md
CLAUDE.md
.opencode/rules.md
.cursorrules
.cursor/rules/promptkit.mdc
.github/copilot-instructions.md
.windsurfrules
.clinerules/promptkit.md
.traerules
CONVENTIONS.md
pk
.env
"@
    git add .gitignore
    git commit -m "ignore promptkit install fixtures" | Out-Null

    $isolateScript = Join-Path $repoRoot "scripts\isolate-worktree.ps1"
    $pwshCmd = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }

    Write-Host "🧪 Running Worktree Isolation PowerShell Tests..." -ForegroundColor Cyan

    # Test 1: Successful create
    Write-Host "  [Test 1] Create worktree task-1"
    & $isolateScript create task-1
    if (-not (Test-Path ".worktrees\task-1")) {
        throw "Test 1 failed: Directory .worktrees\task-1 does not exist"
    }
    Write-Host "  ✅ Test 1 passed" -ForegroundColor Green

    # Test 2: Failed create on existing branch collision
    Write-Host "  [Test 2] Failed create when branch already exists elsewhere"
    git branch "worktree/task-conflict" | Out-Null
    $errOut = & $pwshCmd -NoProfile -File $isolateScript create task-conflict *>&1 | Out-String
    $childExit = $LASTEXITCODE
    if ($childExit -eq 0) {
        throw "Test 2 failed: Expected failure on branch collision, but succeeded. Output: $errOut"
    }
    if ($errOut -match "Worktree created successfully") {
        throw "Test 2 failed: Found false success output in error case: $errOut"
    }
    Write-Host "  ✅ Test 2 passed: Collision halted without false success" -ForegroundColor Green

    # Test 3: Successful merge
    Write-Host "  [Test 3] Successful merge"
    Push-Location ".worktrees\task-1"
    Set-Content -Path "feature.txt" -Value "Feature work"
    git add feature.txt
    git commit -m "add feature" | Out-Null
    Pop-Location

    & $isolateScript merge task-1
    if (-not (Test-Path "feature.txt")) {
        throw "Test 3 failed: feature.txt not present after merge"
    }
    Write-Host "  ✅ Test 3 passed" -ForegroundColor Green

    # Test 4: Failed merge on conflict
    Write-Host "  [Test 4] Failed merge on conflict"
    & $isolateScript create task-conflict2 | Out-Null
    Push-Location ".worktrees\task-conflict2"
    Set-Content -Path "README.md" -Value "Conflict from branch"
    git commit -am "branch conflicting change" | Out-Null
    Pop-Location
    Set-Content -Path "README.md" -Value "Conflict on main"
    git commit -am "main conflicting change" | Out-Null

    $mergeErrOut = & $pwshCmd -NoProfile -File $isolateScript merge task-conflict2 *>&1 | Out-String
    $mergeChildExit = $LASTEXITCODE
    if ($mergeChildExit -eq 0) {
        throw "Test 4 failed: Expected failure on merge conflict, but succeeded. Output: $mergeErrOut"
    }
    if ($mergeErrOut -match "Merge completed") {
        throw "Test 4 failed: Found false success output on merge conflict: $mergeErrOut"
    }
    Write-Host "  ✅ Test 4 passed: Merge conflict halted without false success" -ForegroundColor Green

    # The conflicted merge is left in place: this fixture repo lives under a
    # temp directory that the finally block deletes, and later assertions only
    # touch linked worktrees. No abort/reset runs, so no uncommitted change in
    # the fixture is ever discarded (#848).

    # Test 5: Remove worktrees
    Write-Host "  [Test 5] Remove worktrees"
    & $isolateScript remove task-1
    if (Test-Path ".worktrees\task-1") {
        throw "Test 5 failed: .worktrees\task-1 still exists"
    }
    & $isolateScript remove task-conflict2 -Force
    if (Test-Path ".worktrees\task-conflict2") {
        throw "Test 5 failed: .worktrees\task-conflict2 still exists"
    }
    Write-Host "  ✅ Test 5 passed" -ForegroundColor Green

    # Test 6: Create seeds gitignored PromptKit install and host directives
    Write-Host "  [Test 6] Create seeds gitignored PromptKit files"
    $seedTask = Join-Path ".worktrees" "task-seed"
    $parentStamp = (& $pwshCmd -NoProfile -File (Join-Path ".promptkit" "scripts/check-doctor.ps1") | Out-String).Trim()
    $seedOut = (& $isolateScript create task-seed *>&1 | Out-String)
    if ($seedOut -notmatch "Seeded") {
        throw "Test 6 failed: Expected a seeding summary, got: $seedOut"
    }
    if ($seedOut -notmatch "PROMPTKIT\.md" -or $seedOut -notmatch "\.promptkit/") {
        throw "Test 6 failed: Seeding summary does not name the seeded paths: $seedOut"
    }
    if ($seedOut -notmatch "Verify inside the worktree") {
        throw "Test 6 failed: Seeding summary is missing the verify hint: $seedOut"
    }
    $expectedSeeded = @(
        ".promptkit/scripts/check-doctor.ps1", ".promptkit/VERSION", "PROMPTKIT.md", "AGENTS.md", "CLAUDE.md",
        ".opencode/rules.md", ".cursorrules", ".cursor/rules/promptkit.mdc", ".github/copilot-instructions.md",
        ".windsurfrules", ".clinerules/promptkit.md", ".traerules", "CONVENTIONS.md", "pk"
    )
    foreach ($seededPath in $expectedSeeded) {
        if (-not (Test-Path (Join-Path $seedTask $seededPath))) {
            throw "Test 6 failed: $seededPath was not seeded into the worktree"
        }
    }
    $worktreeStamp = (& $pwshCmd -NoProfile -File (Join-Path $seedTask ".promptkit/scripts/check-doctor.ps1") | Out-String).Trim()
    if ($worktreeStamp -ne $parentStamp) {
        throw "Test 6 failed: doctor stamp mismatch (parent: $parentStamp, worktree: $worktreeStamp)"
    }
    $seedInstallItem = Get-Item (Join-Path $seedTask ".promptkit") -Force
    if ($seedInstallItem.LinkType) {
        throw "Test 6 failed: .promptkit was linked instead of copied"
    }
    if ($seedInstallItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        throw "Test 6 failed: .promptkit was a reparse point"
    }
    if (Test-Path (Join-Path $seedTask ".env")) {
        throw "Test 6 failed: ignored .env was copied into the worktree"
    }
    Write-Host "  ✅ Test 6 passed" -ForegroundColor Green

    # Test 7: Seeded files are neither tracked nor staged
    Write-Host "  [Test 7] Seeded files stay untracked and unstaged"
    $worktreeStatus = (git -C $seedTask status --porcelain | Out-String).Trim()
    if ($worktreeStatus) {
        throw "Test 7 failed: Expected a clean status in the worktree, got: $worktreeStatus"
    }
    $worktreeTracked = (git -C $seedTask ls-files -- .promptkit PROMPTKIT.md AGENTS.md CLAUDE.md CONVENTIONS.md pk | Out-String).Trim()
    if ($worktreeTracked) {
        throw "Test 7 failed: Seeded files are tracked: $worktreeTracked"
    }
    Write-Host "  ✅ Test 7 passed" -ForegroundColor Green

    # Test 8: Remove keeps the parent install intact
    Write-Host "  [Test 8] Remove preserves the parent PromptKit install"
    $parentFiles = @("PROMPTKIT.md", ".promptkit/VERSION", ".promptkit/scripts/check-doctor.ps1")
    $parentBefore = ($parentFiles | ForEach-Object { (Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash }) -join ","
    & $isolateScript remove task-seed | Out-Null
    if (Test-Path $seedTask) {
        throw "Test 8 failed: $seedTask still exists"
    }
    foreach ($parentFile in $parentFiles) {
        if (-not (Test-Path $parentFile)) {
            throw "Test 8 failed: Remove deleted parent PromptKit file: $parentFile"
        }
    }
    $parentAfter = ($parentFiles | ForEach-Object { (Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash }) -join ","
    if ($parentBefore -ne $parentAfter) {
        throw "Test 8 failed: Parent PromptKit files changed during remove"
    }
    Write-Host "  ✅ Test 8 passed" -ForegroundColor Green

    # Test 9: Seed an existing worktree by task id and from inside it
    Write-Host "  [Test 9] Seed an existing worktree"
    & $isolateScript create task-seed2 | Out-Null
    $seedTask2 = Join-Path ".worktrees" "task-seed2"
    Remove-Item -LiteralPath (Join-Path $seedTask2 "PROMPTKIT.md") -Force
    # Remove the seeded install copy inside this fixture worktree so 'seed' has
    # to restore it; Resolve-Path keeps the target relative to the PowerShell
    # location, not to the process working directory.
    $seededInstall = (Resolve-Path -LiteralPath (Join-Path $seedTask2 ".promptkit")).Path
    [System.IO.Directory]::Delete($seededInstall, $true)
    & $isolateScript seed task-seed2 *>&1 | Out-Null
    if (-not (Test-Path (Join-Path $seedTask2 "PROMPTKIT.md")) -or -not (Test-Path (Join-Path $seedTask2 ".promptkit/VERSION"))) {
        throw "Test 9 failed: 'seed <task-id>' did not restore the PromptKit files"
    }
    Push-Location $seedTask2
    Remove-Item -LiteralPath "PROMPTKIT.md" -Force
    & $isolateScript seed *>&1 | Out-Null
    if (-not (Test-Path "PROMPTKIT.md")) {
        throw "Test 9 failed: 'seed' inside the worktree did not restore the PromptKit files"
    }
    Pop-Location
    & $isolateScript remove task-seed2 | Out-Null
    Write-Host "  ✅ Test 9 passed" -ForegroundColor Green

    # Test 10: Seed refuses a missing target
    Write-Host "  [Test 10] Seed refuses a missing worktree"
    $seedMissingOut = (& $pwshCmd -NoProfile -File $isolateScript seed missing-task *>&1 | Out-String)
    $seedMissingExit = $LASTEXITCODE
    if ($seedMissingExit -eq 0) {
        throw "Test 10 failed: Expected failure on a missing seed target, but succeeded. Output: $seedMissingOut"
    }
    if ($seedMissingOut -notmatch "does not exist") {
        throw "Test 10 failed: Expected a missing-target error, got: $seedMissingOut"
    }
    Write-Host "  ✅ Test 10 passed" -ForegroundColor Green

    # Test 11: list and seed never mutate the checkout's .gitignore
    Write-Host "  [Test 11] list and seed leave .gitignore untouched"
    & $isolateScript create task-ignore | Out-Null
    $ignoreBefore = (Get-FileHash -Algorithm SHA256 -LiteralPath ".gitignore").Hash
    & $isolateScript list | Out-Null
    & $isolateScript seed task-ignore | Out-Null
    $ignoreAfter = (Get-FileHash -Algorithm SHA256 -LiteralPath ".gitignore").Hash
    if ($ignoreBefore -ne $ignoreAfter) {
        throw "Test 11 failed: list/seed mutated .gitignore ($ignoreBefore -> $ignoreAfter)"
    }
    & $isolateScript remove task-ignore | Out-Null
    Write-Host "  ✅ Test 11 passed" -ForegroundColor Green

    # Test 12: create owns the .worktrees/ ignore entry; other actions stay read-only
    Write-Host "  [Test 12] create maintains the .worktrees/ ignore entry"
    $miniRoot = Join-Path $testRoot "mini"
    New-Item -ItemType Directory -Path $miniRoot -Force | Out-Null
    Push-Location $miniRoot
    git init -b main | Out-Null
    git config user.name "PromptKit Test"
    git config user.email "test@promptkit.dev"
    Set-Content -Path "README.md" -Value "# mini"
    git add README.md
    git commit -m "initial commit" | Out-Null
    & $isolateScript list | Out-Null
    if (Test-Path -LiteralPath ".gitignore") {
        throw "Test 12 failed: 'list' created .gitignore"
    }
    & $isolateScript create task-1 | Out-Null
    $miniIgnore = (Get-Content -LiteralPath ".gitignore") -join "`n"
    if ($miniIgnore -notmatch "(?m)^\.worktrees/$") {
        throw "Test 12 failed: 'create' did not add the .worktrees/ ignore entry"
    }
    $miniBefore = (Get-FileHash -Algorithm SHA256 -LiteralPath ".gitignore").Hash
    & $isolateScript seed task-1 | Out-Null
    & $isolateScript list | Out-Null
    if ($miniBefore -ne (Get-FileHash -Algorithm SHA256 -LiteralPath ".gitignore").Hash) {
        throw "Test 12 failed: seed/list rewrote .gitignore"
    }
    Pop-Location
    Write-Host "  ✅ Test 12 passed" -ForegroundColor Green

    Pop-Location
    Write-Host "✅ All Worktree Isolation PowerShell tests passed!" -ForegroundColor Green
} finally {
    # $testRoot is the GUID-named directory this script just created under the
    # system temp path. Delete exactly that tree and nothing else.
    if ([System.IO.Directory]::Exists($testRoot)) {
        try { [System.IO.Directory]::Delete($testRoot, $true) } catch { }
    }
}
