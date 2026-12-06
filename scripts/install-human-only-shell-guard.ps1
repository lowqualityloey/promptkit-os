$ErrorActionPreference = "Stop"

$module = Join-Path $PSScriptRoot "install-human-only-shell-guard.mjs"
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    [Console]::Error.WriteLine("human-only-shell-guard-install|ERROR|node is required for the opt-in shell guard installer")
    exit 2
}

& $node.Source $module @args
exit $LASTEXITCODE
