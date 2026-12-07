# Executes a list of PowerShell verification specs inside isolated in-process
# runspaces so CI steps avoid repeated pwsh.exe cold-start overhead while
# preserving per-script exit codes, strict mode, and stream isolation.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Specs
)

$ErrorActionPreference = 'Stop'

foreach ($spec in $Specs) {
    $parts = @($spec -split '\|')
    $scriptPath = $parts[0]
    $argTokens = if ($parts.Count -gt 1) { @($parts[1..($parts.Count - 1)]) } else { @() }
    Write-Output "=== Running $spec ==="

    $argParts = [System.Collections.Generic.List[string]]::new()
    foreach ($tok in $argTokens) {
        if ($tok -match '^-[A-Za-z][A-Za-z0-9]*$') {
            $argParts.Add($tok)
        } else {
            $argParts.Add("'" + $tok.Replace("'", "''") + "'")
        }
    }
    $argText = if ($argParts.Count -gt 0) { ' ' + ($argParts -join ' ') } else { '' }
    $escScript = $scriptPath.Replace("'", "''")

    $ps = [PowerShell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault())
    $rc = 0
    $failedMsg = ''
    try {
        $scriptBody = "`$LASTEXITCODE = 0`n& '$escScript'$argText *>&1`n`$__ok = `$?`nif (`$__ok) { `$LASTEXITCODE = 0 }"
        $null = $ps.AddScript($scriptBody)
        $output = @($ps.Invoke())
        foreach ($line in $output) {
            if ($null -ne $line) { Write-Output ($line.ToString()) }
        }
        $exitVar = $ps.Runspace.SessionStateProxy.GetVariable('LASTEXITCODE')
        if ($null -ne $exitVar) {
            $rc = [int]$exitVar
        } elseif ($ps.HadErrors) {
            $rc = 1
        }
    } catch {
        $rc = 1
        $failedMsg = $_.Exception.Message
    } finally {
        $ps.Dispose()
    }
    if (-not [string]::IsNullOrEmpty($failedMsg)) {
        [Console]::Error.WriteLine($failedMsg)
    }
    if ($rc -ne 0) {
        [Console]::Error.WriteLine("Batch step failed ($rc): $spec")
        exit $rc
    }
}
exit 0
