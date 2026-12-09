# Regression tests for the digest-backed plan handoff validator (#900), PowerShell twin.
# Run from repository root: pwsh -NoProfile -File scripts/tests/run-plan-handoff-tests.ps1
$ErrorActionPreference = 'Continue'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir '../..')).Path
$Validator = Join-Path $RepoRoot 'scripts/validate-plan-handoff.ps1'

$script:Pass = 0; $script:Fail = 0; $script:Skip = 0
function Test-Pass($label) { Write-Output "  ✅ PASS: $label"; $script:Pass++ }
function Test-Fail($label, $detail = '') { Write-Output "  ❌ FAIL: $label"; if ($detail) { Write-Output "     Output: $detail" }; $script:Fail++ }
function Test-Skip($label) { Write-Output "  ⏭️ SKIP: $label"; $script:Skip++ }
function Check-Code($label, $expected, $actual, $out) {
  if ($actual -eq $expected) { Test-Pass $label } else { Test-Fail $label "expected exit $expected, got $actual :: $out" }
}
function Check-Contains($label, $needle, $out) {
  if ($out -match [regex]::Escape($needle)) { Test-Pass $label } else { Test-Fail $label "missing: $needle :: $out" }
}
function Check-NotContains($label, $needle, $out) {
  if ($out -match [regex]::Escape($needle)) { Test-Fail $label "unexpected: $needle :: $out" } else { Test-Pass $label }
}
$PwshExe = (Get-Process -Id $PID).Path
function Invoke-Validator([string[]]$ExtraArgs) {
  $output = & $PwshExe -NoProfile -File $Validator @ExtraArgs 2>&1 | Out-String
  return @{ Code = $LASTEXITCODE; Out = "$output" }
}
function Get-PlanSha($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() }

$TmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("pk-plan-handoff-" + [System.Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $TmpRoot | Out-Null
try {
  # T1 intact
  $D1 = Join-Path $TmpRoot 't1'; New-Item -ItemType Directory -Path "$D1/docs/specs" -Force | Out-Null
  $F1 = Join-Path $D1 'docs/specs/2026-12-08-spec-foo.md'
  [System.IO.File]::WriteAllText($F1, "# Plan`n`nApproved content here.`n")
  $B1 = (Get-Item -LiteralPath $F1).Length; $S1 = Get-PlanSha $F1
  $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/2026-12-08-spec-foo.md', '-Sha256', $S1, '-Bytes', "$B1", '-Approver', 'owner', '-ApprovalEvent', 'chat 2026-12-08')
  Check-Code 'T1 intact plan exits 0' 0 $r.Code $r.Out
  Check-Contains 'T1 reports VALID' 'PLAN-HANDOFF|VALID' $r.Out

  # T2 truncated file
  $D2 = Join-Path $TmpRoot 't2'; New-Item -ItemType Directory -Path "$D2/docs/specs" -Force | Out-Null
  $F2 = Join-Path $D2 'docs/specs/plan.md'
  [System.IO.File]::WriteAllText($F2, "# Plan`n`nApproved content here.`n")
  $B2 = (Get-Item -LiteralPath $F2).Length; $S2 = Get-PlanSha $F2
  $bytes = [System.IO.File]::ReadAllBytes($F2)
  [System.IO.File]::WriteAllBytes($F2, $bytes[0..($bytes.Length - 2)])
  $r = Invoke-Validator @('-Root', $D2, '-Plan', 'docs/specs/plan.md', '-Sha256', $S2, '-Bytes', "$B2", '-Approver', 'owner', '-ApprovalEvent', 'e')
  Check-Code 'T2 truncated file exits 1' 1 $r.Code $r.Out
  Check-Contains 'T2 names byte-mismatch' 'byte-mismatch' $r.Out

  # T3 truncated inline
  $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/2026-12-08-spec-foo.md', '-Sha256', $S1, '-Bytes', "$B1", '-Approver', 'owner', '-ApprovalEvent', 'e', '-InlineBytes', '3')
  Check-Code 'T3 truncated inline exits 1' 1 $r.Code $r.Out
  Check-Contains 'T3 names truncated-inline' 'truncated-inline' $r.Out

  # T4 changed heading same length
  $D4 = Join-Path $TmpRoot 't4'; New-Item -ItemType Directory -Path "$D4/docs" -Force | Out-Null
  $F4 = Join-Path $D4 'docs/plan.md'
  [System.IO.File]::WriteAllText($F4, 'AAAA')
  $B4 = (Get-Item -LiteralPath $F4).Length; $S4 = Get-PlanSha $F4
  [System.IO.File]::WriteAllText($F4, 'AAAB')
  $r = Invoke-Validator @('-Root', $D4, '-Plan', 'docs/plan.md', '-Sha256', $S4, '-Bytes', "$B4", '-Approver', 'owner', '-ApprovalEvent', 'e')
  Check-Code 'T4 changed heading exits 1' 1 $r.Code $r.Out
  Check-Contains 'T4 names digest-mismatch' 'digest-mismatch' $r.Out

  # T5 missing file
  $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/nope.md', '-Sha256', $S1, '-Bytes', "$B1", '-Approver', 'owner', '-ApprovalEvent', 'e')
  Check-Code 'T5 missing file exits 1' 1 $r.Code $r.Out
  Check-Contains 'T5 names missing-file' 'missing-file' $r.Out

  # T6 re-approval
  $D6 = Join-Path $TmpRoot 't6'; New-Item -ItemType Directory -Path "$D6/docs" -Force | Out-Null
  $F6 = Join-Path $D6 'docs/plan.md'
  [System.IO.File]::WriteAllText($F6, "version two!`n")
  $B6 = (Get-Item -LiteralPath $F6).Length; $S6 = Get-PlanSha $F6
  $r = Invoke-Validator @('-Root', $D6, '-Plan', 'docs/plan.md', '-Sha256', $S6, '-Bytes', "$B6", '-Approver', 'owner', '-ApprovalEvent', 're-approval 2026-12-08')
  Check-Code 'T6 re-approval exits 0' 0 $r.Code $r.Out
  Check-Contains 'T6 reports VALID' 'PLAN-HANDOFF|VALID' $r.Out

  # T7 traversal
  $r = Invoke-Validator @('-Root', $D1, '-Plan', '../outside.md', '-Sha256', $S1, '-Bytes', "$B1", '-Approver', 'o', '-ApprovalEvent', 'e')
  Check-Code 'T7 traversal exits 1' 1 $r.Code $r.Out
  Check-Contains 'T7 names unsafe-path' 'unsafe-path' $r.Out

  # T8 absolute
  $r = Invoke-Validator @('-Root', $D1, '-Plan', '/etc/passwd', '-Sha256', $S1, '-Bytes', "$B1", '-Approver', 'o', '-ApprovalEvent', 'e')
  Check-Code 'T8 absolute exits 1' 1 $r.Code $r.Out
  Check-Contains 'T8 names unsafe-path' 'unsafe-path' $r.Out

  # T9 symlink escape (best effort)
  try {
    $Outside = Join-Path $TmpRoot 'secret.md'
    [System.IO.File]::WriteAllText($Outside, "secret`n")
    $Link = Join-Path $D1 'docs/specs/link.md'
    New-Item -ItemType SymbolicLink -Path $Link -Target $Outside -ErrorAction Stop | Out-Null
    $linkItem = Get-Item -LiteralPath $Link -ErrorAction Stop
    if ([string]::IsNullOrEmpty($linkItem.Target)) { throw 'not-a-symlink' }
    $LB = (Get-Item -LiteralPath $Outside).Length; $LS = Get-PlanSha $Outside
    $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/link.md', '-Sha256', $LS, '-Bytes', "$LB", '-Approver', 'o', '-ApprovalEvent', 'e')
    Check-Code 'T9 symlink escape exits 1' 1 $r.Code $r.Out
    Check-Contains 'T9 names symlink-escape' 'symlink-escape' $r.Out
  } catch { Test-Skip 'T9 symlink escape (symlinks unavailable)' }

  # T10 legacy
  $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/2026-12-08-spec-foo.md', '-Legacy')
  Check-Code 'T10 legacy exits 0' 0 $r.Code $r.Out
  Check-Contains 'T10 reports LEGACY-UNVERIFIED' 'LEGACY-UNVERIFIED' $r.Out
  Check-NotContains 'T10 never VALID' 'PLAN-HANDOFF|VALID' $r.Out

  # T11 missing approver
  $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/2026-12-08-spec-foo.md', '-Sha256', $S1, '-Bytes', "$B1")
  Check-Code 'T11 missing identity exits 1' 1 $r.Code $r.Out
  Check-Contains 'T11 names incomplete-identity' 'incomplete-identity' $r.Out

  # T12 -Legacy must still reject a symlink escape (never LEGACY-UNVERIFIED)
  try {
    $Link12 = Join-Path $D1 'docs/specs/link.md'
    $linkItem12 = Get-Item -LiteralPath $Link12 -ErrorAction Stop
    if ($null -eq $linkItem12.ResolveLinkTarget($true)) { throw 'not-a-symlink' }
    $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/link.md', '-Legacy')
    Check-Code 'T12 legacy symlink escape exits 1' 1 $r.Code $r.Out
    Check-Contains 'T12 names symlink-escape' 'symlink-escape' $r.Out
    Check-NotContains 'T12 never LEGACY-UNVERIFIED' 'LEGACY-UNVERIFIED' $r.Out
  } catch { Test-Skip 'T12 legacy symlink escape (symlinks unavailable)' }

  # T13 whitespace-only approver
  $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/2026-12-08-spec-foo.md', '-Sha256', $S1, '-Bytes', "$B1", '-Approver', '   ', '-ApprovalEvent', 'e')
  Check-Code 'T13 whitespace approver exits 1' 1 $r.Code $r.Out
  Check-Contains 'T13 names incomplete-identity' 'incomplete-identity' $r.Out

  # T14 chained symlink escape (link -> link -> outside)
  try {
    $ChainOutside = Join-Path $TmpRoot 'chain-secret.md'
    [System.IO.File]::WriteAllText($ChainOutside, "chain-secret`n")
    $ChainA = Join-Path $D1 'docs/specs/chain-a.md'
    $ChainB = Join-Path $D1 'docs/specs/chain-b.md'
    if (Test-Path -LiteralPath $ChainA) { Remove-Item -Force $ChainA }
    if (Test-Path -LiteralPath $ChainB) { Remove-Item -Force $ChainB }
    New-Item -ItemType SymbolicLink -Path $ChainA -Target $ChainOutside -ErrorAction Stop | Out-Null
    New-Item -ItemType SymbolicLink -Path $ChainB -Target $ChainA -ErrorAction Stop | Out-Null
    $chainItem = Get-Item -LiteralPath $ChainB -ErrorAction Stop
    if ($null -eq $chainItem.ResolveLinkTarget($true)) { throw 'not-a-symlink' }
    $CB = (Get-Item -LiteralPath $ChainOutside).Length; $CS = Get-PlanSha $ChainOutside
    $r = Invoke-Validator @('-Root', $D1, '-Plan', 'docs/specs/chain-b.md', '-Sha256', $CS, '-Bytes', "$CB", '-Approver', 'o', '-ApprovalEvent', 'e')
    Check-Code 'T14 chained symlink escape exits 1' 1 $r.Code $r.Out
    Check-Contains 'T14 names symlink-escape' 'symlink-escape' $r.Out
  } catch { Test-Skip 'T14 chained symlink escape (symlinks unavailable)' }
} finally {
  Remove-Item -Recurse -Force $TmpRoot -ErrorAction SilentlyContinue
}

Write-Output ""
Write-Output "Passed: $script:Pass | Failed: $script:Fail | Skipped: $script:Skip"
if ($script:Fail -ne 0) { exit 1 }
exit 0
