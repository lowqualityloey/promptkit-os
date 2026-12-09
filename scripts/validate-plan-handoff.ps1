<#
.SYNOPSIS
  Verify a digest-backed approved-plan handoff (#900). Read-only twin of
  scripts/validate-plan-handoff.sh with identical flags, exit codes, and
  output contract.
#>
param(
  [string]$Root = ".",
  [string]$Plan = "",
  [string]$Sha256 = "",
  [string]$Bytes = "",
  [string]$InlineBytes = "",
  [string]$Approver = "",
  [string]$ApprovalEvent = "",
  [switch]$Legacy,
  [switch]$Help
)

function Show-Usage {
  @'
Usage: validate-plan-handoff.ps1 -Root PATH -Plan RELPATH -Sha256 HEX -Bytes N [options]

  -Root PATH            Repository root (default: current directory).
  -Plan RELPATH         Repository-relative plan path.
  -Sha256 HEX           Expected SHA-256 of the approved plan bytes (64 hex chars).
  -Bytes N              Expected approved plan byte length.
  -InlineBytes M        Byte length of the inline handoff copy, when supplied.
  -Approver NAME        Approver identity (required unless -Legacy).
  -ApprovalEvent TEXT   Approval record reference (required unless -Legacy).
  -Legacy               Historical plan without a digest: LEGACY-UNVERIFIED, exit 0.
  -Help                 Show this help.

Exit codes: 0 valid or legacy-unverified, 1 blocked, 2 usage/input error.
'@
}

function Emit-Blocked($plan, $reason, $remediation) {
  "PLAN-HANDOFF|BLOCKED|plan=$plan|reason=$reason|remediation=$remediation"
  exit 1
}

if ($Help) { Show-Usage; exit 0 }

if ([string]::IsNullOrEmpty($Plan)) { Write-Error "ERROR: -Plan is required"; exit 2 }
if (-not (Test-Path -LiteralPath $Root -PathType Container)) { Write-Error "ERROR: root not found: $Root"; exit 2 }
$RootAbs = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\', '/')

# --- Safe repo-relative path validation ---
$unsafe = $false
if ($Plan -match '\\') { $unsafe = $true }
if ($Plan.StartsWith('/') -or $Plan -match '^[A-Za-z]:[/\\]' -or $Plan.StartsWith('\\')) { $unsafe = $true }
$segments = $Plan -split '/'
foreach ($s in $segments) { if ($s -eq '..') { $unsafe = $true } }
if ([string]::IsNullOrEmpty($Plan) -or $Plan -eq '.' -or $Plan -eq '..') { $unsafe = $true }
if ($unsafe) { Emit-Blocked $Plan "unsafe-path" "record a repo-relative path with no .. segments, no leading slash, and no backslashes" }

$Cand = Join-Path $RootAbs ($Plan -replace '/', [System.IO.Path]::DirectorySeparatorChar)
$prefix = $RootAbs.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
$fullCand = [System.IO.Path]::GetFullPath($Cand)
if (-not ($fullCand.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) -or $fullCand -eq $RootAbs)) {
  Emit-Blocked $Plan "unsafe-path" "record a path that resolves inside the repository root"
}

# --- Symlink / reparse escape: resolved target must stay inside the root ---
# Runs before -Legacy so a historical path that escapes via a symlink is
# BLOCKED, never LEGACY-UNVERIFIED. Fails closed when resolution fails.
# Resolves chained links (link -> link -> target) and every ancestor directory.
function Get-ChainedTarget([string]$LiteralPath) {
  $cur = $LiteralPath
  for ($i = 0; $i -lt 32; $i++) {
    $node = Get-Item -LiteralPath $cur -ErrorAction Stop
    $link = $node.ResolveLinkTarget($true)
    if ($null -eq $link) { return $cur }
    $next = $link.FullName
    if ([string]::IsNullOrEmpty($next)) { throw "empty link target for $cur" }
    $cur = $next
  }
  throw "too many link hops for $LiteralPath"
}
function Test-InsideRoot([string]$ResolvedPath) {
  $r = [System.IO.Path]::GetFullPath($ResolvedPath)
  return ($r.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) -or $r -eq $RootAbs)
}
try {
  if (Test-Path -LiteralPath $fullCand) {
    $finalTarget = Get-ChainedTarget $fullCand
    if (-not (Test-InsideRoot $finalTarget)) {
      Emit-Blocked $Plan "symlink-escape" "record a plan_path that resolves inside the repository root; the current path escapes via a symlink"
    }
  }
  $ancestor = Split-Path -Parent $fullCand
  while (-not [string]::IsNullOrEmpty($ancestor)) {
    if (-not ($ancestor.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) -or $ancestor -eq $RootAbs)) { break }
    if ($ancestor -eq $RootAbs) { break }
    if (Test-Path -LiteralPath $ancestor) {
      $ancestorFinal = Get-ChainedTarget $ancestor
      if (-not (Test-InsideRoot $ancestorFinal)) {
        Emit-Blocked $Plan "symlink-escape" "record a plan_path that resolves inside the repository root; the current path escapes via a symlink"
      }
    }
    $ancestor = Split-Path -Parent $ancestor
  }
} catch {
  Emit-Blocked $Plan "symlink-escape" "cannot resolve the plan path to a canonical location; record a plan_path that resolves inside the repository root"
}

# --- Legacy historical plans ---
if ($Legacy) {
  if (-not [string]::IsNullOrEmpty($Sha256) -or -not [string]::IsNullOrEmpty($Bytes)) {
    Write-Error "ERROR: -Legacy takes no -Sha256/-Bytes; record a fresh approval instead"
    exit 2
  }
  if (-not (Test-Path -LiteralPath $fullCand -PathType Leaf)) {
    Emit-Blocked $Plan "missing-file" "restore the historical plan file or record a new approved plan"
  }
  "PLAN-HANDOFF|LEGACY-UNVERIFIED|plan=$Plan|note=historical plan without a recorded digest; readable but never execution authority — record a fresh (plan_path, plan_sha256, plan_bytes, approver, approval_event) approval before executing Level 2/3 work"
  exit 0
}

# --- Approval identity completeness ---
if ([string]::IsNullOrEmpty($Sha256) -or [string]::IsNullOrEmpty($Bytes)) {
  Emit-Blocked $Plan "incomplete-identity" "record plan_path, plan_sha256, plan_bytes, approver, and approval_event together; a digest without the full identity cannot authorize execution"
}
if ([string]::IsNullOrWhiteSpace($Approver) -or [string]::IsNullOrWhiteSpace($ApprovalEvent)) {
  Emit-Blocked $Plan "incomplete-identity" "record the approver and approval event alongside plan_path, plan_sha256, and plan_bytes; a digest proves content identity, not authorization by itself"
}
if ($Sha256.Length -ne 64 -or $Sha256 -notmatch '^[0-9a-fA-F]{64}$') {
  Emit-Blocked $Plan "bad-digest" "record the SHA-256 hex (64 chars, case-insensitive input; canonical output is lowercase) of the exact approved bytes"
}
$bytesInt = 0
if ($Bytes -notmatch '^[0-9]+$' -or -not [int]::TryParse($Bytes, [ref]$bytesInt)) {
  Emit-Blocked $Plan "bad-bytes" "record the approved plan byte length as a non-negative integer"
}
if (-not [string]::IsNullOrEmpty($InlineBytes)) {
  $inlineInt = 0
  if ($InlineBytes -notmatch '^[0-9]+$' -or -not [int]::TryParse($InlineBytes, [ref]$inlineInt)) {
    Emit-Blocked $Plan "bad-inline-bytes" "pass -InlineBytes as the byte length of the supplied inline copy"
  }
  if ($inlineInt -lt $bytesInt) {
    Emit-Blocked $Plan "truncated-inline" "re-send the handoff with the recorded plan_path and digest and read the file from disk instead of relying on the inline copy (inline $inlineInt < approved $bytesInt bytes)"
  }
}

if (-not (Test-Path -LiteralPath $fullCand)) {
  Emit-Blocked $Plan "missing-file" "restore the approved plan at the recorded path or record a new approval; never execute from an inline copy alone"
}
$item = Get-Item -LiteralPath $fullCand -ErrorAction SilentlyContinue
if ($null -eq $item -or $item.PSIsContainer) {
  Emit-Blocked $Plan "not-a-file" "record a plan_path that names a regular file inside the repository"
}

try {
  $measurePath = Get-ChainedTarget $fullCand
  $actualBytes = (Get-Item -LiteralPath $measurePath -ErrorAction Stop).Length
} catch {
  Emit-Blocked $Plan "symlink-escape" "cannot resolve the plan path to a canonical location; record a plan_path that resolves inside the repository root"
}
if ($actualBytes -ne $bytesInt) {
  if ($actualBytes -lt $bytesInt) {
    Emit-Blocked $Plan "byte-mismatch" "the plan file is shorter than approved ($actualBytes < $bytesInt bytes); re-fetch the approved bytes or record a new approval — never execute a truncated plan"
  } else {
    Emit-Blocked $Plan "byte-mismatch" "the plan file changed after approval ($actualBytes != $bytesInt bytes); record a new approval for the edited plan before executing"
  }
}

$actualSha = (Get-FileHash -LiteralPath $fullCand -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualSha -ne $Sha256.ToLowerInvariant()) {
  Emit-Blocked $Plan "digest-mismatch" "the plan file differs from the approved bytes (sha256 mismatch); record a new approval for the edited plan before executing"
}

"PLAN-HANDOFF|VALID|plan=$Plan|sha256=$actualSha|bytes=$actualBytes|approver=$Approver"
exit 0
