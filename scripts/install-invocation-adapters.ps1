<#
.SYNOPSIS
    Thin forwarder for the opt-in PromptKit OS host invocation-adapter installer.

.DESCRIPTION
    This script defines no install logic. scripts/install-invocation-adapters.mjs is
    the single implementation; this forwarder exists so the PowerShell front door
    and the Bash front door cannot drift (T1 invariant I5).

    Nothing calls this by default. init.sh, init.ps1 and the npm courier never
    install an invocation adapter (T1 invariant I3).

    Every argument is forwarded verbatim to the Node module, exactly as the Bash
    forwarder does, so the two front doors accept the same command lines.

.PARAMETER Root
    Project root. Defaults to the current directory.

.PARAMETER Host
    Host to render for: claude, cursor, codex, or opencode.

.PARAMETER Install
    Create or refresh the managed adapters.

.PARAMETER Check
    Report drift without writing; exits 1 when a managed adapter differs.

.PARAMETER Remove
    Delete the managed adapters that are still byte-identical to the rendered form.

.PARAMETER PrintOpencodeSnippet
    Print the JSON permission.skill block for opencode.json and exit.

.EXAMPLE
    pwsh -NoProfile -File scripts/install-invocation-adapters.ps1 -Root . -Host claude -Install

.EXAMPLE
    pwsh -NoProfile -File scripts/install-invocation-adapters.ps1 -Root . -PrintOpencodeSnippet
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Arguments
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$module = Join-Path $scriptDir "install-invocation-adapters.mjs"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    [Console]::Error.WriteLine("install-invocation-adapters: node is required but was not found on PATH")
    exit 2
}

if (-not (Test-Path -LiteralPath $module -PathType Leaf)) {
    [Console]::Error.WriteLine("install-invocation-adapters: missing module $module")
    exit 2
}

if ($null -eq $Arguments) { $Arguments = @() }

& node $module @Arguments
exit $LASTEXITCODE
