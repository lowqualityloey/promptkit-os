# PromptKit OS - consumer enforcement entry point (thin forwarder).
#
# The implementation lives in scripts/check-consumer-enforcement.mjs so the Bash
# and PowerShell front doors cannot drift apart. This script only guards the
# runtime and hands the process over; it defines no check logic.
#
# Exit codes are the module's contract: 0 pass, 1 violation, 2 error. A missing
# node is an error, so it exits 2 rather than silently passing.

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$module = Join-Path $scriptDir "check-consumer-enforcement.mjs"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    [Console]::Error.WriteLine("check-consumer-enforcement: node is required but was not found on PATH")
    exit 2
}

if (-not (Test-Path -LiteralPath $module -PathType Leaf)) {
    [Console]::Error.WriteLine("check-consumer-enforcement: missing module $module")
    exit 2
}

& node $module @args
exit $LASTEXITCODE
