$ErrorActionPreference = "Stop"

$module = Join-Path $PSScriptRoot "check-human-only-shell-guard.mjs"
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    [Console]::Error.WriteLine("human-only-shell-guard|ERROR|node is required for the opt-in shell guard")
    exit 2
}

$piped = @($input)
if ($piped.Count -gt 0) {
    $payload = ($piped -join "`n")
} elseif ([Console]::IsInputRedirected) {
    $payload = [Console]::In.ReadToEnd()
} else {
    $payload = ""
}

$payload | & $node.Source $module @args
exit $LASTEXITCODE
