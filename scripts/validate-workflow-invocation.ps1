# PromptKit OS - workflow invocation-class validator (thin forwarder).
#
# The implementation lives in scripts/validate-workflow-invocation.mjs so the Bash
# and PowerShell front doors cannot drift apart. This script only guards the runtime
# and hands the process over; it defines no validation logic.
#
# Exit codes are the module's contract: 0 pass, 1 drift, 2 error. A missing node is
# an error, so it exits 2 rather than silently passing.

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$module = Join-Path $scriptDir "validate-workflow-invocation.mjs"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    [Console]::Error.WriteLine("validate-workflow-invocation: node is required but was not found on PATH")
    exit 2
}

if (-not (Test-Path -LiteralPath $module -PathType Leaf)) {
    [Console]::Error.WriteLine("validate-workflow-invocation: missing module $module")
    exit 2
}

& node $module @args
exit $LASTEXITCODE
