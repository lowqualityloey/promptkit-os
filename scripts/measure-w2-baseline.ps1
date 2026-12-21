<#
.SYNOPSIS
    W2.1a offline real-world baseline measurement forwarder.

.DESCRIPTION
    Thin forwarder. The implementation lives in scripts/measure-w2-baseline.mjs,
    which the Bash twin (scripts/measure-w2-baseline.sh) invokes as well.
    One implementation keeps Bash and PowerShell output identical by construction.
    Offline only: no network, model, GitHub API, or credentials are used.

.EXAMPLE
    pwsh -NoProfile -File scripts/measure-w2-baseline.ps1 corpus --rev c4749502dbe13b672dffc64b52b6b4fd30e34435 --strict
#>
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Engine = Join-Path $ScriptDir "measure-w2-baseline.mjs"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    [Console]::Error.WriteLine("measure-w2-baseline: node is required but was not found on PATH")
    exit 2
}

if (-not (Test-Path -LiteralPath $Engine -PathType Leaf)) {
    [Console]::Error.WriteLine("measure-w2-baseline: engine module not found: $Engine")
    exit 2
}

& node $Engine @args
exit $LASTEXITCODE
