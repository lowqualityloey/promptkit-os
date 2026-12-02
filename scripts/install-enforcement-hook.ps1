<#
.SYNOPSIS
    Thin forwarder for the opt-in PromptKit OS consumer enforcement hook pack.

.DESCRIPTION
    This script defines no install logic. scripts/install-enforcement-hook.mjs is
    the single implementation; this forwarder exists so the PowerShell front door
    and the Bash front door cannot drift (T1 invariant I5).

    Nothing calls this by default. init.sh, init.ps1 and the npm courier never
    install the hook (T1 invariant I3).

    Every argument is forwarded verbatim to the Node module, exactly as the Bash
    forwarder does, so the two front doors accept the same command lines.

.PARAMETER Root
    Project root. Defaults to the current directory.

.PARAMETER WithHooks
    Install the managed block into the pre-commit hook.

.PARAMETER Remove
    Restore the pre-existing hook byte-for-byte and mode-for-mode.

.PARAMETER Check
    Report drift without writing; exits 1 when the installed region differs.

.EXAMPLE
    pwsh -NoProfile -File scripts/install-enforcement-hook.ps1 -Root . -WithHooks

.EXAMPLE
    pwsh -NoProfile -File scripts/install-enforcement-hook.ps1 -Root . -Remove
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Arguments
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$module = Join-Path $scriptDir "install-enforcement-hook.mjs"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    [Console]::Error.WriteLine("install-enforcement-hook: node is required but was not found on PATH")
    exit 2
}

if (-not (Test-Path -LiteralPath $module -PathType Leaf)) {
    [Console]::Error.WriteLine("install-enforcement-hook: missing module $module")
    exit 2
}

if ($null -eq $Arguments) { $Arguments = @() }

& node $module @Arguments
exit $LASTEXITCODE
