# Cross-platform regression tests for the consumer release-status manifest contract (#884).
# Exercises clean manifests, every lifecycle state, stale status owners, and
# malformed-input handling in the PowerShell validator.
#
# Run from repository root: pwsh -NoProfile -File scripts/tests/run-release-manifest-tests.ps1

$ErrorActionPreference = 'Continue'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir '../..')).Path
$Validator = Join-Path $RepoRoot 'scripts/validate-release-manifest.ps1'
$Fixtures = Join-Path $RepoRoot 'scripts/tests/fixtures/release-manifest'
$PwshExe = (Get-Process -Id $PID).Path

$Pass = 0
$Fail = 0
$Skip = 0

function Check([string]$Label, [int]$ExpectedExit, [int]$ActualExit, [string]$Out) {
    if ($ActualExit -eq $ExpectedExit) {
        Write-Host "  ✅ PASS: $Label"
        $script:Pass++
    } else {
        Write-Host "  ❌ FAIL: $Label (expected exit $ExpectedExit, got $ActualExit)"
        Write-Host "     Output: $Out"
        $script:Fail++
    }
}

function CheckContains([string]$Label, [string]$Needle, [string]$Out) {
    if ($Out.Contains($Needle)) {
        Write-Host "  ✅ PASS: $Label"
        $script:Pass++
    } else {
        Write-Host "  ❌ FAIL: $Label (missing: $Needle)"
        Write-Host "     Output: $Out"
        $script:Fail++
    }
}

function CheckNotContains([string]$Label, [string]$Needle, [string]$Out) {
    if ($Out.Contains($Needle)) {
        Write-Host "  ❌ FAIL: $Label (unexpected: $Needle)"
        Write-Host "     Output: $Out"
        $script:Fail++
    } else {
        Write-Host "  ✅ PASS: $Label"
        $script:Pass++
    }
}

function Skip-Test([string]$Label, [string]$Reason) {
    Write-Host "  ⏭️ SKIP: $Label ($Reason)"
    $script:Skip++
}

function Invoke-Validator([string[]]$ValidatorArgs) {
    $output = & $PwshExe -NoProfile -File $Validator @ValidatorArgs 2>&1 | Out-String
    return @{ ExitCode = $LASTEXITCODE; Output = $output }
}

function Set-FixtureText([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllText($Path, $Text)
}

function Replace-FixtureText([string]$Path, [string]$Old, [string]$New) {
    $content = [System.IO.File]::ReadAllText($Path)
    if (-not $content.Contains($Old)) {
        throw "fixture text not found in $Path - $Old"
    }
    [System.IO.File]::WriteAllText($Path, $content.Replace($Old, $New))
}

function Remove-FixtureLine([string]$Path, [string]$Pattern) {
    $lines = [System.IO.File]::ReadAllLines($Path)
    $kept = $lines | Where-Object { $_ -notmatch $Pattern }
    [System.IO.File]::WriteAllLines($Path, $kept)
}

$TmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('pk-release-manifest-' + [guid]::NewGuid().ToString('N'))
$utf8 = New-Object System.Text.UTF8Encoding($false)
New-Item -ItemType Directory -Path $TmpRoot -Force | Out-Null

function New-Tree([string]$Fixture, [string]$Name) {
    $dest = Join-Path $TmpRoot $Name
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    Copy-Item -Path (Join-Path $Fixture '*') -Destination $dest -Recurse -Force
    return $dest
}

function Get-TreeFingerprint([string]$Root) {
    $entries = Get-ChildItem -LiteralPath $Root -Recurse -File | Sort-Object FullName | ForEach-Object {
        "$($_.FullName)|$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
    }
    return ($entries -join "|")
}

Write-Host "=== Release Status Manifest Tests (PowerShell) ==="

# 1. Clean published manifest validates.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'valid'
$r = Invoke-Validator @('--root', $tree)
Check "published manifest validates" 0 $r.ExitCode $r.Output
CheckContains "published summary reports three owners" "VALID|MANIFEST=docs/releases/1.2.3.json|STATUS=published|OWNERS=3" $r.Output

# 2. -PrintBlock emits the managed projection.
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "-PrintBlock succeeds" 0 $r.ExitCode $r.Output
CheckContains "print-block emits version" "version: 1.2.3" $r.Output
CheckContains "print-block emits asset hash" "asset_sha256: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" $r.Output
CheckNotContains "print-block emits no diagnostics" "OWNER_FIELD|" $r.Output

# 3. Every lifecycle state validates.
foreach ($state in @('candidate', 'approved', 'tagged')) {
    $tree = New-Tree (Join-Path $Fixtures $state) $state
    $r = Invoke-Validator @('--root', $tree)
    Check "$state manifest validates" 0 $r.ExitCode $r.Output
    CheckContains "$state summary reports state" "STATUS=$state" $r.Output
}

# 4. A stale owner version fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'stale-version'
Replace-FixtureText (Join-Path $tree 'docs/STATE.md') 'version: 1.2.3' 'version: 1.2.2'
$r = Invoke-Validator @('--root', $tree)
Check "stale owner version fails" 1 $r.ExitCode $r.Output
CheckContains "stale version names the owner field" "OWNER_FIELD|docs/STATE.md|version|" $r.Output

# 5. A stale owner asset hash fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'stale-hash'
Replace-FixtureText (Join-Path $tree 'README.md') ('a' * 64) ('b' * 64)
$r = Invoke-Validator @('--root', $tree)
Check "stale owner asset hash fails" 1 $r.ExitCode $r.Output
CheckContains "stale hash names the owner field" "OWNER_FIELD|README.md|asset_sha256|" $r.Output

# 6. A missing status block fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'missing-block'
$statePath = Join-Path $tree 'docs/STATE.md'
$content = [System.IO.File]::ReadAllText($statePath)
$content = [regex]::Replace($content, '(?s)<!-- RELEASE-STATUS:START -->.*?<!-- RELEASE-STATUS:END -->\r?\n?', '')
Set-FixtureText $statePath $content
$r = Invoke-Validator @('--root', $tree)
Check "missing status block fails" 1 $r.ExitCode $r.Output
CheckContains "missing block names the owner" "OWNER_FILE|docs/STATE.md|" $r.Output

# 7. A duplicate status block fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'duplicate-block'
$statePath = Join-Path $tree 'docs/STATE.md'
$block = [System.IO.File]::ReadAllText((Join-Path $tree 'docs/releases/v1.2.3.md'))
Set-FixtureText $statePath ([System.IO.File]::ReadAllText($statePath) + $block)
$r = Invoke-Validator @('--root', $tree)
Check "duplicate status block fails" 1 $r.ExitCode $r.Output
CheckContains "duplicate block is named" "duplicate RELEASE-STATUS blocks" $r.Output

# 8. A duplicate status field fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'duplicate-field'
$readme = Join-Path $tree 'README.md'
Replace-FixtureText $readme '<!-- RELEASE-STATUS:END -->' ('version: 1.2.3' + [Environment]::NewLine + '<!-- RELEASE-STATUS:END -->')
$r = Invoke-Validator @('--root', $tree)
Check "duplicate status field fails" 1 $r.ExitCode $r.Output
CheckContains "duplicate field is named" "OWNER_FIELD|README.md|version|duplicate status field" $r.Output

# 9. An unknown status field fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'unknown-field'
$readme = Join-Path $tree 'README.md'
Replace-FixtureText $readme '<!-- RELEASE-STATUS:END -->' ('unknown_field: value' + [Environment]::NewLine + '<!-- RELEASE-STATUS:END -->')
$r = Invoke-Validator @('--root', $tree)
Check "unknown status field fails" 1 $r.ExitCode $r.Output
CheckContains "unknown field is named" "OWNER_FIELD|README.md|unknown_field|" $r.Output

# 10. A missing status field fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'missing-field'
$readme = Join-Path $tree 'README.md'
Remove-FixtureLine $readme '^tag: v1\.2\.3$'
$r = Invoke-Validator @('--root', $tree)
Check "missing status field fails" 1 $r.ExitCode $r.Output
CheckContains "missing field is named" "OWNER_FIELD|README.md|tag|missing status field" $r.Output

# 11. A missing owner file fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'missing-owner'
Remove-Item -LiteralPath (Join-Path $tree 'docs/STATE.md') -Force
$r = Invoke-Validator @('--root', $tree)
Check "missing owner file fails" 1 $r.ExitCode $r.Output
CheckContains "missing owner is named" "OWNER_FILE|docs/STATE.md|" $r.Output

# 12. A symlinked owner file fails closed when symlinks are available.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'symlink-owner'
$ownerPath = Join-Path $tree 'docs/STATE.md'
Remove-Item -LiteralPath $ownerPath -Force
try {
    New-Item -ItemType SymbolicLink -Path $ownerPath -Target (Join-Path $TmpRoot 'does-not-exist') -ErrorAction Stop | Out-Null
    $r = Invoke-Validator @('--root', $tree)
    Check "symlinked owner fails" 1 $r.ExitCode $r.Output
    CheckContains "symlinked owner is named" "OWNER_FILE|docs/STATE.md|" $r.Output
} catch {
    Skip-Test "symlinked owner fails" "symbolic links unavailable"
}

# 13. A missing manifest key fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'missing-key'
Remove-FixtureLine (Join-Path $tree 'docs/releases/1.2.3.json') '"asset_sha256"'
$r = Invoke-Validator @('--root', $tree)
Check "missing manifest key fails" 1 $r.ExitCode $r.Output
CheckContains "missing key is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|asset_sha256|" $r.Output

# 14. An unknown manifest key fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'unknown-key'
$manifest = Join-Path $tree 'docs/releases/1.2.3.json'
Replace-FixtureText $manifest '"status_owners"' ('"unexpected_key": "value",' + [Environment]::NewLine + '  "status_owners"')
$r = Invoke-Validator @('--root', $tree)
Check "unknown manifest key fails" 1 $r.ExitCode $r.Output
CheckContains "unknown key is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|unexpected_key|" $r.Output

# 15. A duplicate manifest key fails closed.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'duplicate-key'
$manifest = Join-Path $tree 'docs/releases/1.2.3.json'
Replace-FixtureText $manifest '"status_owners"' ('"status": "published",' + [Environment]::NewLine + '  "status_owners"')
$r = Invoke-Validator @('--root', $tree)
Check "duplicate manifest key exits 2" 2 $r.ExitCode $r.Output
CheckContains "duplicate key is named" "duplicate manifest key" $r.Output

# 16. Malformed JSON fails closed.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'malformed'
$manifest = Join-Path $tree 'docs/releases/1.2.3.json'
Set-FixtureText $manifest ([System.IO.File]::ReadAllText($manifest) + "{}$([Environment]::NewLine)")
$r = Invoke-Validator @('--root', $tree)
Check "malformed JSON exits 2" 2 $r.ExitCode $r.Output
CheckContains "malformed JSON emits parse diagnostic" "MANIFEST_PARSE|" $r.Output

# 16b. Leading-zero integers fail closed like RFC 8259.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'leading-zero-number'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '"asset_size_bytes": 123456' '"asset_size_bytes": 0123456'
$r = Invoke-Validator @('--root', $tree)
Check "leading-zero integer exits 2" 2 $r.ExitCode $r.Output
CheckContains "leading-zero integer emits parse diagnostic" "MANIFEST_PARSE|" $r.Output

# 17. A wrong field type fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'wrong-type'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '"asset_size_bytes": 123456' '"asset_size_bytes": "123456"'
$r = Invoke-Validator @('--root', $tree)
Check "wrong field type fails" 1 $r.ExitCode $r.Output
CheckContains "wrong type is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|asset_size_bytes|" $r.Output

# 18. A tag that does not match the version fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'bad-tag'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '"tag": "v1.2.3"' '"tag": "1.2.3"'
$r = Invoke-Validator @('--root', $tree)
Check "tag mismatch fails" 1 $r.ExitCode $r.Output
CheckContains "tag mismatch is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|tag|" $r.Output

# 19. An invalid commit SHA fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'bad-commit'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '0123456789abcdef0123456789abcdef01234567' 'xyz'
$r = Invoke-Validator @('--root', $tree)
Check "invalid commit SHA fails" 1 $r.ExitCode $r.Output
CheckContains "invalid commit is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|commit_sha|" $r.Output

# 20. An impossible date fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'bad-date'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '2026-01-02T03:04:05Z' '2026-02-30T03:04:05Z'
$r = Invoke-Validator @('--root', $tree)
Check "impossible date fails" 1 $r.ExitCode $r.Output
CheckContains "impossible date is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|created_at|" $r.Output

# 21. Non-monotonic lifecycle timestamps fail.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'non-monotonic'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '2026-01-02T04:00:00Z' '2026-01-01T00:00:00Z'
$r = Invoke-Validator @('--root', $tree)
Check "non-monotonic timestamps fail" 1 $r.ExitCode $r.Output
CheckContains "non-monotonic approval is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|approved_at|" $r.Output

# 22. A published manifest cannot omit its asset.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'published-no-asset'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '"asset_path": "dist/consumer-app-1.2.3.tar.gz"' '"asset_path": ""'
$r = Invoke-Validator @('--root', $tree)
Check "published manifest without asset fails" 1 $r.ExitCode $r.Output
CheckContains "missing published asset is named" "MANIFEST_FIELD|docs/releases/1.2.3.json|asset_path|required at published" $r.Output

# 23. A candidate cannot carry an approval timestamp.
$tree = New-Tree (Join-Path $Fixtures 'candidate') 'candidate-approved'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"approved_at": ""' '"approved_at": "2026-01-02T04:00:00Z"'
$r = Invoke-Validator @('--root', $tree)
Check "candidate with approval fails" 1 $r.ExitCode $r.Output
CheckContains "candidate approval is named" "MANIFEST_FIELD|docs/releases/2.0.0.json|approved_at|must be empty at candidate" $r.Output

# 24. Discovery fails closed with no manifest or multiple manifests.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'no-manifest'
Remove-Item -LiteralPath (Join-Path $tree 'docs/releases/1.2.3.json') -Force
$r = Invoke-Validator @('--root', $tree)
Check "no manifest exits 2" 2 $r.ExitCode $r.Output

$tree = New-Tree (Join-Path $Fixtures 'valid') 'multiple-manifests'
Copy-Item -LiteralPath (Join-Path $tree 'docs/releases/1.2.3.json') -Destination (Join-Path $tree 'docs/releases/9.9.9.json')
$r = Invoke-Validator @('--root', $tree)
Check "multiple manifests exit 2" 2 $r.ExitCode $r.Output

# 25. An explicit manifest path works; absolute and missing paths fail closed.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'explicit-manifest'
$r = Invoke-Validator @('--root', $tree, '--manifest', 'docs/releases/1.2.3.json')
Check "explicit relative manifest validates" 0 $r.ExitCode $r.Output

$r = Invoke-Validator @('--root', $tree, '--manifest', (Join-Path $tree 'docs/releases/1.2.3.json'))
Check "absolute manifest path exits 2" 2 $r.ExitCode $r.Output

$r = Invoke-Validator @('--root', $tree, '--manifest', 'docs/releases/9.9.9.json')
Check "missing explicit manifest exits 2" 2 $r.ExitCode $r.Output

# 25b. A manifest parent that resolves outside the root fails closed.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'manifest-parent-outside'
$outside = Join-Path $TmpRoot ('outside-releases-' + [guid]::NewGuid().ToString('N'))
Move-Item -LiteralPath (Join-Path $tree 'docs/releases') -Destination $outside
$linkCreated = $false
try {
    New-Item -ItemType SymbolicLink -Path (Join-Path $tree 'docs/releases') -Target $outside -ErrorAction Stop | Out-Null
    $linkCreated = $true
} catch {
    $linkCreated = $false
}
if ($linkCreated) {
    $r = Invoke-Validator @('--root', $tree, '--manifest', 'docs/releases/1.2.3.json')
    Check "manifest parent outside root exits 2" 2 $r.ExitCode $r.Output
    CheckContains "outside manifest parent is named" "manifest parent resolves outside the project root" $r.Output
} else {
    Skip-Test "manifest parent outside root exits 2" "symbolic links unavailable"
}

# 26. Owner path traversal fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'traversal'
Replace-FixtureText (Join-Path $tree 'docs/releases/1.2.3.json') '"docs/STATE.md"' '"../outside.md"'
$r = Invoke-Validator @('--root', $tree)
Check "owner path traversal fails" 1 $r.ExitCode $r.Output
CheckContains "traversal is named" "status_owners|invalid Markdown path" $r.Output

# 27. An empty owner list fails.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'empty-owners'
$manifest = Join-Path $tree 'docs/releases/1.2.3.json'
$content = [System.IO.File]::ReadAllText($manifest)
$content = [regex]::Replace($content, '"status_owners"\s*:\s*\[[^\]]*\]', '"status_owners": []')
Set-FixtureText $manifest $content
$r = Invoke-Validator @('--root', $tree)
Check "empty status_owners fails" 1 $r.ExitCode $r.Output
CheckContains "empty owner list reports zero owners" "OWNERS=0" $r.Output

# 28. Help and unknown arguments behave predictably.
$r = Invoke-Validator @('--help')
Check "-Help exits 0" 0 $r.ExitCode $r.Output
CheckContains "-Help shows usage" "Usage:" $r.Output

$r = Invoke-Validator @('--bogus')
Check "unknown argument exits 2" 2 $r.ExitCode $r.Output

# 29. Validation is read-only.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'read-only'
$before = Get-TreeFingerprint $tree
$r = Invoke-Validator @('--root', $tree)
Check "read-only validation succeeds" 0 $r.ExitCode $r.Output
$after = Get-TreeFingerprint $tree
if ($before -eq $after) {
    Write-Host "  ✅ PASS: validation leaves the fixture byte-identical"
    $script:Pass++
} else {
    Write-Host "  ❌ FAIL: validation modified the fixture"
    $script:Fail++
}

# 30. Manifest filename stem must equal version.
$tree = New-Tree (Join-Path $Fixtures 'filename-mismatch') 'filename-mismatch'
$r = Invoke-Validator @('--root', $tree)
Check "filename stem mismatch fails" 1 $r.ExitCode $r.Output
CheckContains "filename stem mismatch names version" "MANIFEST_FIELD|docs/releases/v1.2.3.json|version|manifest filename stem 'v1.2.3' must equal version '1.2.3'" $r.Output
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "filename stem mismatch fails -PrintBlock" 1 $r.ExitCode $r.Output

# 31. Unregistered RELEASE-STATUS:START blocks fail with OWNER_UNREGISTERED.
$tree = New-Tree (Join-Path $Fixtures 'unregistered-owner') 'unregistered-owner'
$r = Invoke-Validator @('--root', $tree)
Check "unregistered owner block fails" 1 $r.ExitCode $r.Output
CheckContains "unregistered owner emits OWNER_UNREGISTERED" "OWNER_UNREGISTERED|docs/STALE.md|-|file contains RELEASE-STATUS:START block but is not listed in status_owners|" $r.Output
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "-PrintBlock bypasses unregistered owner scan" 0 $r.ExitCode $r.Output

# 32. Ignored directories, inline prose mentions, and symlinked Markdown paths do not trigger OWNER_UNREGISTERED.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'ignored-dirs-and-symlinks'
foreach ($skipDir in @('.git', 'node_modules/pkg', '.promptkit', 'vendor/mod', 'dist', 'build')) {
    $dirPath = Join-Path $tree $skipDir
    New-Item -ItemType Directory -Path $dirPath -Force | Out-Null
    Set-FixtureText (Join-Path $dirPath 'README.md') ("# Ignored" + [Environment]::NewLine + "<!-- RELEASE-STATUS:START -->" + [Environment]::NewLine)
}
Set-FixtureText (Join-Path $tree 'docs/INLINE_MENTION.md') ("# Docs" + [Environment]::NewLine + 'Do not treat inline `<!-- RELEASE-STATUS:START -->` prose as a block.' + [Environment]::NewLine)
$outsideMd = Join-Path $TmpRoot ('outside-stale-' + [guid]::NewGuid().ToString('N') + '.md')
Set-FixtureText $outsideMd ("# Outside" + [Environment]::NewLine + "<!-- RELEASE-STATUS:START -->" + [Environment]::NewLine)
try {
    New-Item -ItemType SymbolicLink -Path (Join-Path $tree 'docs/LINKED_STALE.md') -Target $outsideMd -ErrorAction Stop | Out-Null
    $outsideDir = Join-Path $TmpRoot ('outside-dir-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $outsideDir -Force | Out-Null
    Set-FixtureText (Join-Path $outsideDir 'STALE.md') ("# Outside Dir" + [Environment]::NewLine + "<!-- RELEASE-STATUS:START -->" + [Environment]::NewLine)
    New-Item -ItemType SymbolicLink -Path (Join-Path $tree 'docs/linked-dir') -Target $outsideDir -ErrorAction Stop | Out-Null
} catch {
    # Symbolic links unavailable; ignored directories still tested below.
}
$r = Invoke-Validator @('--root', $tree)
Check "ignored directories and symlinks pass" 0 $r.ExitCode $r.Output
CheckNotContains "ignored directories emit no OWNER_UNREGISTERED" "OWNER_UNREGISTERED|" $r.Output

# 33. A stale visible Shipped:/Current release: line behind a fresh block fails (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'visible-readme-stale'
Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`nCurrent release: 1.2.2`nShipped: 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "stale visible README line fails" 1 $r.ExitCode $r.Output
CheckContains "stale visible line names README and old value" "OWNER_FIELD|README.md|visible-status|" $r.Output
CheckContains "stale visible line names the old version" "names 1.2.2, manifest version is 1.2.3" $r.Output

# 34. A stale STATE Status line outside the block fails (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'visible-state-stale'
$stateFile = Join-Path $tree 'docs/STATE.md'
$stateBody = [System.IO.File]::ReadAllText($stateFile)
Set-FixtureText $stateFile (("Status: PUBLISHED 1.2.2`n`n") + $stateBody)
$r = Invoke-Validator @('--root', $tree)
Check "stale visible STATE Status line fails" 1 $r.ExitCode $r.Output
CheckContains "stale STATE line names file and value" "OWNER_FIELD|docs/STATE.md|visible-status|" $r.Output

# 35. A stale release-note visible status fails (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'visible-note-stale'
Add-Content -LiteralPath (Join-Path $tree 'docs/releases/v1.2.3.md') ("`nStatus: SHIPPED 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "stale visible release-note line fails" 1 $r.ExitCode $r.Output
CheckContains "stale note line names file" "OWNER_FIELD|docs/releases/v1.2.3.md|visible-status|" $r.Output

# 36. An existing mandatory surface omitted from status_owners fails (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'mandatory-omitted'
$manifestFile = Join-Path $tree 'docs/releases/1.2.3.json'
$manifestText = [System.IO.File]::ReadAllText($manifestFile)
$manifestText = $manifestText -replace '"README\.md", ?', ''
Set-FixtureText $manifestFile $manifestText
$r = Invoke-Validator @('--root', $tree)
Check "omitted mandatory README fails" 1 $r.ExitCode $r.Output
CheckContains "omitted README emits OWNER_MISSING" "OWNER_MISSING|README.md|-|mandatory current-status surface exists but is not listed in status_owners|" $r.Output

# 37a. Status-projecting CHECKLIST/docs-index/PROMPTKIT surfaces must be registered (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'conditional-missing'
Set-FixtureText (Join-Path $tree 'CHECKLIST.md') ("# Checklist`n`nStatus: 1.2.2`n")
Set-FixtureText (Join-Path $tree 'docs/index.md') ("# Docs index`n`nCurrent release: 1.2.2`n")
Set-FixtureText (Join-Path $tree 'PROMPTKIT.md') ("profile: balanced`n`nShipped: 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "unregistered status-projecting surfaces fail" 1 $r.ExitCode $r.Output
CheckContains "CHECKLIST omission is named" "OWNER_MISSING|CHECKLIST.md|-|status-projecting surface exists" $r.Output
CheckContains "docs index omission is named" "OWNER_MISSING|docs/index.md|-|status-projecting surface exists" $r.Output
CheckContains "PROMPTKIT omission is named" "OWNER_MISSING|PROMPTKIT.md|-|status-projecting surface exists" $r.Output

# 37b. Conditional surfaces without status content do not force registration (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'conditional-quiet'
Set-FixtureText (Join-Path $tree 'CHECKLIST.md') ("# Checklist`n`nNo release status here.`n")
Set-FixtureText (Join-Path $tree 'PROMPTKIT.md') ("profile: balanced`n")
$r = Invoke-Validator @('--root', $tree)
Check "quiet conditional surfaces validate cleanly" 0 $r.ExitCode $r.Output

# 38. Historical mentions stay green: old release note + STATE-ARCHIVE are unscanned (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'historical-negative'
Set-FixtureText (Join-Path $tree 'docs/releases/1.2.2.md') ("# Release 1.2.2`n`nCurrent release: 1.2.2`nShipped: 1.2.2`nStatus: PUBLISHED 1.2.2`n")
Set-FixtureText (Join-Path $tree 'docs/STATE-ARCHIVE.md') ("# Archive`n`nStatus: PUBLISHED 1.2.2`nShipped: 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "historical mentions validate cleanly" 0 $r.ExitCode $r.Output
CheckNotContains "no visible-status diagnostic on historical files" "visible-status" $r.Output

# 39. Visible lines agreeing with the manifest pass (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'visible-clean'
Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`nCurrent release: 1.2.3`nShipped: 1.2.3`n")
$cleanState = Join-Path $tree 'docs/STATE.md'
$cleanBody = [System.IO.File]::ReadAllText($cleanState)
Set-FixtureText $cleanState (("Status: PUBLISHED 1.2.3`n`n") + $cleanBody)
$beforeReadme = [System.IO.File]::ReadAllText((Join-Path $tree 'README.md'))
$beforeState = [System.IO.File]::ReadAllText($cleanState)
$r = Invoke-Validator @('--root', $tree)
Check "matching visible lines validate" 0 $r.ExitCode $r.Output
if (([System.IO.File]::ReadAllText((Join-Path $tree 'README.md')) -ceq $beforeReadme) -and ([System.IO.File]::ReadAllText($cleanState) -ceq $beforeState)) {
    Write-Host "  ✅ PASS: visible-line validation leaves the fixture byte-identical"
    $script:Pass++
} else {
    Write-Host "  ❌ FAIL: visible-line validation modified the fixture"
    $script:Fail++
}

# 40. An unpublished-status claim fails even when the version agrees (#897).
# Regression: a Status line naming the manifest version but claiming it is
# not yet published must fail a published manifest; version agreement and
# unpublished wording are independent signals.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'unpublished-wording'
Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`nStatus: 1.2.3 - not yet published`n")
$r = Invoke-Validator @('--root', $tree)
Check "unpublished wording with agreeing version fails" 1 $r.ExitCode $r.Output
CheckContains "unpublished claim is named" "OWNER_FIELD|README.md|visible-status|" $r.Output
CheckContains "unpublished claim states the reason" "claims unpublished, manifest status is published" $r.Output

$tree = New-Tree (Join-Path $Fixtures 'valid') 'unpublished-word'
Add-Content -LiteralPath (Join-Path $tree 'docs/STATE.md') ("`nStatus: SHIPPED 1.2.3 but unpublished`n")
$r = Invoke-Validator @('--root', $tree)
Check "bare unpublished wording fails" 1 $r.ExitCode $r.Output
CheckContains "bare unpublished claim is named" "OWNER_FIELD|docs/STATE.md|visible-status|" $r.Output

# 41. Bold/italic visible labels are checked exactly like plain labels (#897).
$tree = New-Tree (Join-Path $Fixtures 'valid') 'bold-label-stale'
Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`n**Shipped**: 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "bold stale visible line fails" 1 $r.ExitCode $r.Output
CheckContains "bold stale line names the old version" "names 1.2.2, manifest version is 1.2.3" $r.Output

$tree = New-Tree (Join-Path $Fixtures 'valid') 'bold-label-clean'
Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`n**Status**: PUBLISHED 1.2.3`n")
$r = Invoke-Validator @('--root', $tree)
Check "bold agreeing visible line validates" 0 $r.ExitCode $r.Output

# Bold labels also count as status-projecting for conditional surfaces.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'bold-conditional'
Set-FixtureText (Join-Path $tree 'CHECKLIST.md') ("# Checklist`n`n**Status**: 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "unregistered bold status-projecting surface fails" 1 $r.ExitCode $r.Output
CheckContains "bold CHECKLIST omission is named" "OWNER_MISSING|CHECKLIST.md|-|status-projecting surface exists" $r.Output

# 42. Pre-publication lifecycle: last-published visible lines stay green (#897).
# While the manifest is candidate/approved/tagged, visible lines are not
# version-checked: owners still project the last published release, so an
# older version is not stale merely because a newer candidate exists, and
# not-published wording is expected. The published-manifest stale-version
# regression (test 4) still fails as before.
foreach ($candidateState in @('candidate', 'approved', 'tagged')) {
    $tree = New-Tree (Join-Path $Fixtures $candidateState) ('lifecycle-' + $candidateState)
    Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`nCurrent release: 1.2.3`nShipped: 1.2.3`nStatus: PUBLISHED 1.2.3`n")
    $r = Invoke-Validator @('--root', $tree)
    Check "$candidateState manifest keeps last-published visible lines green" 0 $r.ExitCode $r.Output
    CheckNotContains "no visible-status diagnostic under $candidateState" "visible-status" $r.Output
}

# 43. Non-canonical label case is ignored identically in both twins (#897).
# Only canonical `Current release:` / `Shipped:` / `Status:` labels project
# status; lowercase or uppercase variants are prose, not labels.
$tree = New-Tree (Join-Path $Fixtures 'valid') 'label-case'
Add-Content -LiteralPath (Join-Path $tree 'README.md') ("`nstatus: 1.2.2`nSTATUS: SHIPPED 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "non-canonical label case validates" 0 $r.ExitCode $r.Output
CheckNotContains "no visible-status diagnostic for label case" "visible-status" $r.Output

$tree = New-Tree (Join-Path $Fixtures 'valid') 'label-case-conditional'
Set-FixtureText (Join-Path $tree 'CHECKLIST.md') ("# Checklist`n`nstatus: 1.2.2`n")
$r = Invoke-Validator @('--root', $tree)
Check "lowercase-only CHECKLIST is not status-projecting" 0 $r.ExitCode $r.Output
CheckNotContains "no OWNER_MISSING for lowercase CHECKLIST" "OWNER_MISSING|CHECKLIST.md" $r.Output

# 44-64. Issue #898: schema v2 waivers, approval provenance, and split
# publication surfaces. Negative cases run with -PrintBlock so the manifest
# rules are exercised without owner noise; the valid case audits owners too.

# 44. A valid v2 waiver manifest validates and reports its waived gates.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'v2-waiver'
$r = Invoke-Validator @('--root', $tree)
Check "schema_version 2 waiver manifest validates" 0 $r.ExitCode $r.Output
CheckContains "waiver count is reported" "WAIVERS=1" $r.Output
CheckContains "waived gate is named" "WAIVED_GATES=W1" $r.Output
CheckContains "defer target is reported" "DEFERRED_TO=2.0.1" $r.Output

# 45. v1 keeps its fixed key set: v2 evidence keys are unknown fields.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'v2-as-v1'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"schema_version": "2"' '"schema_version": "1"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "schema_version 1 rejects v2 evidence keys" 1 $r.ExitCode $r.Output
CheckContains "v1 names waivers as unknown" '|waivers|unknown field|' $r.Output
CheckContains "v1 names source_published_at as unknown" '|source_published_at|unknown field|' $r.Output
CheckContains "v1 names approval_recorded_at as unknown" '|approval_recorded_at|unknown field|' $r.Output

# 46. Waiver missing defer_to fails naming the gate and field.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-no-defer'
Remove-FixtureLine (Join-Path $tree 'docs/releases/2.0.0.json') '"defer_to"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "waiver without defer_to fails" 1 $r.ExitCode $r.Output
CheckContains "missing defer_to names gate and field" 'waivers[W1].defer_to|missing required field defer_to' $r.Output

# 47. Waiver missing approved_by fails.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-no-approved-by'
Remove-FixtureLine (Join-Path $tree 'docs/releases/2.0.0.json') '"approved_by"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "waiver without approved_by fails" 1 $r.ExitCode $r.Output
CheckContains "missing approved_by names gate and field" 'waivers[W1].approved_by|missing required field approved_by' $r.Output

# 48. status passed is rejected: a waiver is never converted to a pass.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-status-passed'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"status": "waived"' '"status": "passed"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "waiver with status passed fails" 1 $r.ExitCode $r.Output
CheckContains "status passed names gate and field" 'waivers[W1].status|must be' $r.Output
CheckContains "status passed explains it is not a pass" 'a waiver is not a passed gate' $r.Output

# 49. defer_to equal to version is not a later release.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-defer-equal'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"defer_to": "2.0.1"' '"defer_to": "2.0.0"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "defer_to equal to version fails" 1 $r.ExitCode $r.Output
CheckContains "defer direction names gate and field" 'waivers[W1].defer_to|must be greater than version 2.0.0' $r.Output

# 50. defer_to older than version is rejected.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-defer-older'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"defer_to": "2.0.1"' '"defer_to": "1.9.9"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "defer_to older than version fails" 1 $r.ExitCode $r.Output
CheckContains "older defer names gate and field" 'waivers[W1].defer_to|must be greater than version 2.0.0' $r.Output

# 51. Duplicate waiver gate fails.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver-duplicate') 'v2-waiver-duplicate'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "duplicate waiver gate fails" 1 $r.ExitCode $r.Output
CheckContains "duplicate gate is named" 'waivers[W1].gate|duplicate waiver gate: W1' $r.Output

# 52. Source-only publication surface validates.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'surface-source-only'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"mirror_url": "https://example.com/consumer-app-2.0.0.tar.gz"' '"mirror_url": ""'
Remove-FixtureLine $m '"mirror_published_at"'
Replace-FixtureText $m '"published_at": "2026-02-01T03:05:00Z"' '"published_at": "2026-02-01T03:00:00Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "source-only publication surface validates" 0 $r.ExitCode $r.Output

# 53. Mirror-only surface timestamp fails when the source URL is recorded.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'surface-mirror-only'
Remove-FixtureLine (Join-Path $tree 'docs/releases/2.0.0.json') '"source_published_at"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "mirror-only surface timestamp fails" 1 $r.ExitCode $r.Output
CheckContains "mirror-only names source_published_at" 'source_published_at|required at published when source_url is recorded' $r.Output

# 54. Equal source and mirror times are allowed (mirror at or after source).
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'surface-equal'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"mirror_published_at": "2026-02-01T03:05:00Z"' '"mirror_published_at": "2026-02-01T03:00:00Z"'
Replace-FixtureText $m '"published_at": "2026-02-01T03:05:00Z"' '"published_at": "2026-02-01T03:00:00Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "equal publication surface times validate" 0 $r.ExitCode $r.Output

# 55. A mirror before its source is out of order.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'surface-out-of-order'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"mirror_published_at": "2026-02-01T03:05:00Z"' '"mirror_published_at": "2026-02-01T02:59:59Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "mirror before source fails" 1 $r.ExitCode $r.Output
CheckContains "out-of-order mirror names the field" 'mirror_published_at|must not precede source_published_at' $r.Output

# 56. A source before the tag is rejected.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'surface-before-tag'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"source_published_at": "2026-02-01T03:00:00Z"' '"source_published_at": "2026-02-01T01:59:59Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "source before tag fails" 1 $r.ExitCode $r.Output
CheckContains "source before tag names the field" 'source_published_at|must not precede tagged_at' $r.Output

# 57. Publication before approval is rejected.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'surface-before-approval'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"approved_at": "2026-02-01T01:00:00Z"' '"approved_at": "2026-02-01T02:00:00Z"'
Replace-FixtureText $m '"approval_recorded_at": "2026-02-01T01:00:00Z"' '"approval_recorded_at": "2026-02-01T02:00:00Z"'
Replace-FixtureText $m '"source_published_at": "2026-02-01T03:00:00Z"' '"source_published_at": "2026-02-01T01:30:00Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "publication before approval fails" 1 $r.ExitCode $r.Output
CheckContains "pre-approval publication names the field" 'source_published_at|must not precede approved_at' $r.Output

# 58. Missing approval time at published fails.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'missing-approval'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"approved_at": "2026-02-01T01:00:00Z"' '"approved_at": ""'
Replace-FixtureText $m '"approval_recorded_at": "2026-02-01T01:00:00Z"' '"approval_recorded_at": ""'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "missing approval time fails" 1 $r.ExitCode $r.Output
CheckContains "missing approval names approved_at" 'approved_at|required at published' $r.Output

# 59. Same-instant approval and tag need explicit approval_recorded_at.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'same-instant-no-record'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"approved_at": "2026-02-01T01:00:00Z"' '"approved_at": "2026-02-01T02:00:00Z"'
Remove-FixtureLine $m '"approval_recorded_at"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "same-instant approval without provenance fails" 1 $r.ExitCode $r.Output
CheckContains "same-instant names approval_recorded_at" 'approval_recorded_at|required when approved_at equals tagged_at' $r.Output

# 60. Same-instant approval and tag with matching provenance validates.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'same-instant-recorded'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"approved_at": "2026-02-01T01:00:00Z"' '"approved_at": "2026-02-01T02:00:00Z"'
Replace-FixtureText $m '"approval_recorded_at": "2026-02-01T01:00:00Z"' '"approval_recorded_at": "2026-02-01T02:00:00Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "same-instant approval with provenance validates" 0 $r.ExitCode $r.Output

# 61. approval_ref must point at evidence, not a bare owner label.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'bare-approval-ref'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"approval_ref": "docs/releases/2.0.0-approval.md#approval"' '"approval_ref": "owner"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "bare approval_ref fails" 1 $r.ExitCode $r.Output
CheckContains "bare approval_ref names the field" 'approval_ref|must reference human authorization evidence' $r.Output

# 62. Unknown waiver fields are a parse error naming the field.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-unknown-field'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
$oldGate = '      "gate": "W1",'
$newGate = $oldGate + "`n" + '      "extra": "x",'
Replace-FixtureText $m $oldGate $newGate
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "unknown waiver field fails" 2 $r.ExitCode $r.Output
CheckContains "unknown waiver field names the field" 'unknown waiver field: extra' $r.Output

# 63. Missing waiver evidence_ref fails.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-no-evidence'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"evidence_ref": "docs/releases/2.0.0-publication-plan.md#4-gate-1"' '"evidence_ref": ""'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "waiver without evidence_ref fails" 1 $r.ExitCode $r.Output
CheckContains "missing evidence_ref names gate and field" 'waivers[W1].evidence_ref|missing required field evidence_ref' $r.Output

# 64. published_at must equal the latest declared surface.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'published-at-mismatch'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"published_at": "2026-02-01T03:05:00Z"' '"published_at": "2026-02-01T03:00:00Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "published_at before the latest surface fails" 1 $r.ExitCode $r.Output
CheckContains "published_at names the completion rule" 'published_at|must equal the latest declared publication surface' $r.Output

# 65. The waiver list is bounded at 50 gates in both twins.
foreach ($total in 50, 51) {
    $tree = New-Tree (Join-Path $Fixtures 'v2-waiver') "waiver-cap-$total"
    $m = Join-Path $tree 'docs/releases/2.0.0.json'
    $d = Get-Content -LiteralPath $m -Raw | ConvertFrom-Json
    $d.waivers = @(1..$total | ForEach-Object {
            [ordered]@{
                gate         = "W$_"
                status       = 'waived'
                reason       = 'deferred verification'
                approved_by  = 'owner'
                approved_at  = '2026-02-01T01:00:00Z'
                defer_to     = '2.0.1'
                evidence_ref = 'docs/plan.md'
            }
        })
    [IO.File]::WriteAllText($m, (($d | ConvertTo-Json -Depth 10) + "`n"), $utf8)
    $r = Invoke-Validator @('--root', $tree, '-PrintBlock')
    if ($total -eq 50) {
        Check "50 waivers validate" 0 $r.ExitCode $r.Output
    } else {
        Check "51 waivers fail" 2 $r.ExitCode $r.Output
        CheckContains "waiver cap is named" 'waivers may list at most 50 gates' $r.Output
    }
}

# 66. Waiver literals are case-sensitive in both twins: "Waived" is not
# "waived", and HTTPS:// is not the required lowercase https:// scheme.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-case'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
Replace-FixtureText $m '"status": "waived"' '"status": "Waived"'
Replace-FixtureText $m '"evidence_ref": "docs/releases/2.0.0-publication-plan.md#4-gate-1"' '"evidence_ref": "HTTPS://example.com/evidence"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "case-variant waiver status fails" 1 $r.ExitCode $r.Output
CheckContains "case-variant status names the field" 'waivers[W1].status|must be "waived"' $r.Output
CheckContains "uppercase evidence scheme fails" 'waivers[W1].evidence_ref|must reference waiver evidence' $r.Output

# 67. Top-level JSON keys and waiver field names are case-sensitive.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-top-key-case'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"waivers": [' '"Waivers": ['
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "uppercase top-level Waivers fails" 1 $r.ExitCode $r.Output
CheckContains "uppercase top-level key is unknown" '|Waivers|unknown field|' $r.Output

$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-field-name-case'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '"gate": "W1"' '"Gate": "W1"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "uppercase waiver field name fails" 2 $r.ExitCode $r.Output
CheckContains "uppercase waiver field is unknown" 'unknown waiver field: Gate' $r.Output

# 68. Gate identity is case-sensitive: W1 and w1 are two distinct gates.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-gate-case'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
$d = Get-Content -LiteralPath $m -Raw | ConvertFrom-Json
$second = $d.waivers[0] | ConvertTo-Json -Depth 5 | ConvertFrom-Json
$second.gate = 'w1'
$d.waivers = @($d.waivers + $second)
[IO.File]::WriteAllText($m, (($d | ConvertTo-Json -Depth 10) + "`n"), $utf8)
$r = Invoke-Validator @('--root', $tree)
Check "case-distinct waiver gates validate" 0 $r.ExitCode $r.Output
CheckContains "case-distinct gates are both reported" 'WAIVED_GATES=W1,w1' $r.Output

# 69. A non-array waivers value is a schema error in both twins: exit 1
# with the field diagnostic, not a JSON parse error (exit 2).
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-not-array'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
$d = Get-Content -LiteralPath $m -Raw | ConvertFrom-Json
$d.waivers = @{}
[IO.File]::WriteAllText($m, (($d | ConvertTo-Json -Depth 10) + "`n"), $utf8)
$r = Invoke-Validator @('--root', $tree)
Check "non-array waivers is a schema error" 1 $r.ExitCode $r.Output
CheckContains "non-array waivers names the field" '|waivers|must be a JSON array of waiver objects|' $r.Output

# 70. An empty waiver entry reaches the per-field diagnostics in both twins.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-empty-entry'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
$d = Get-Content -LiteralPath $m -Raw | ConvertFrom-Json
$d.waivers = @([ordered]@{})
[IO.File]::WriteAllText($m, (($d | ConvertTo-Json -Depth 10) + "`n"), $utf8)
$r = Invoke-Validator @('--root', $tree)
Check "empty waiver entry is a schema error" 1 $r.ExitCode $r.Output
CheckContains "empty waiver entry names the gate field" 'waivers[#1].gate|waiver 1 is missing required field gate' $r.Output
CheckContains "empty waiver entry names the status field" 'waivers[#1].status|missing required field status' $r.Output

# 71. A malformed number under waivers stays a JSON parse error (exit 2) in
# both twins; the schema layer never sees a partially consumed number.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-malformed-number'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
$text = [IO.File]::ReadAllText($m)
$updated = [regex]::Replace($text, '"waivers"\s*:\s*\[.*?\n\s*\]', '"waivers": 1.2.3', 'Singleline')
if ($updated -eq $text) { throw 'waiver block not found' }
[IO.File]::WriteAllText($m, $updated, $utf8)
$r = Invoke-Validator @('--root', $tree)
Check "malformed waivers number is a parse error" 2 $r.ExitCode $r.Output
CheckContains "malformed waivers number reports a parse failure" 'MANIFEST_PARSE' $r.Output

# 72. Waivers are rejected at candidate in both twins.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-candidate'
$m = Join-Path $tree 'docs/releases/2.0.0.json'
$d = Get-Content -LiteralPath $m -Raw | ConvertFrom-Json
$d.status = 'candidate'
foreach ($key in 'approved_at', 'tagged_at', 'published_at', 'approval_recorded_at', 'source_published_at', 'mirror_published_at') {
    $d.$key = ''
}
[IO.File]::WriteAllText($m, (($d | ConvertTo-Json -Depth 10) + "`n"), $utf8)
$r = Invoke-Validator @('--root', $tree)
Check "waivers at candidate fail" 1 $r.ExitCode $r.Output
CheckContains "candidate waiver names the field" '|waivers|must be empty at candidate|' $r.Output

# 73. A waiver approved at the release approval instant validates.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-at-approval'
$r = Invoke-Validator @('--root', $tree)
Check "waiver at approval instant validates" 0 $r.ExitCode $r.Output
CheckContains "waiver at approval instant is counted" 'WAIVERS=1' $r.Output

# 74. A waiver approved after release approval is rejected as retrospective.
$tree = New-Tree (Join-Path $Fixtures 'v2-waiver') 'waiver-after-approval'
Replace-FixtureText (Join-Path $tree 'docs/releases/2.0.0.json') '      "approved_at": "2026-02-01T01:00:00Z"' '      "approved_at": "2026-02-01T02:00:00Z"'
$r = Invoke-Validator @('--root', $tree, '-PrintBlock')
Check "waiver after approval fails" 1 $r.ExitCode $r.Output
CheckContains "retrospective waiver names gate and field" 'waivers[W1].approved_at|must not be later than manifest approved_at' $r.Output

Remove-Item -LiteralPath $TmpRoot -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "Passed: $Pass | Failed: $Fail | Skipped: $Skip"
if ($Fail -gt 0) {
    exit 1
}
exit 0
