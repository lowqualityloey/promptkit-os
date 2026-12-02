<#
.SYNOPSIS
    Deterministic PSScriptAnalyzer gate over every tracked PowerShell script.
.DESCRIPTION
    Imports a pinned PSScriptAnalyzer version, loads the repository's
    PSScriptAnalyzerSettings.psd1 rule envelope, and analyzes each file returned
    by `git ls-files '*.ps1'`. Exits non-zero when discovery finds no scripts
    (the sweep must not pass vacuously), when the pinned module or settings file
    is missing, or when any file reports a finding.
.PARAMETER Root
    Repository root to analyze. Defaults to the current directory.
.PARAMETER SettingsPath
    Settings file to use. Defaults to PSScriptAnalyzerSettings.psd1 at the root.
.PARAMETER RequiredVersion
    Exact PSScriptAnalyzer version the gate pins. Defaults to 1.23.0.
.EXAMPLE
    pwsh -NoProfile -File ./scripts/lint-powershell.ps1 -Root .
#>
[CmdletBinding()]
param(
    [string]$Root = '.',
    [string]$SettingsPath = '',
    [string]$RequiredVersion = '1.23.0'
)

$ErrorActionPreference = 'Stop'

Push-Location -LiteralPath $Root
try {
    $files = @(git ls-files '*.ps1')
    if ($files.Count -eq 0) {
        Write-Error "No tracked PowerShell scripts were discovered under $Root; the analyzer sweep cannot pass vacuously."
        exit 1
    }

    $settings = if ([string]::IsNullOrWhiteSpace($SettingsPath)) {
        Join-Path (Get-Location).Path 'PSScriptAnalyzerSettings.psd1'
    } else {
        $SettingsPath
    }
    if (-not (Test-Path -LiteralPath $settings -PathType Leaf)) {
        Write-Error "PSScriptAnalyzer settings file not found: $settings"
        exit 1
    }

    Import-Module PSScriptAnalyzer -RequiredVersion $RequiredVersion -ErrorAction Stop
    $analyzerVersion = (Get-Module PSScriptAnalyzer).Version.ToString()

    $findings = @()
    foreach ($file in $files) {
        $findings += @(Invoke-ScriptAnalyzer -Path $file -Settings $settings -ErrorAction Stop)
    }

    if ($findings.Count -gt 0) {
        foreach ($finding in $findings) {
            Write-Host ("{0}:{1} [{2}] {3}" -f $finding.ScriptName, $finding.Line, $finding.RuleName, $finding.Message) -ForegroundColor Red
        }
        Write-Error ("PSScriptAnalyzer {0} reported {1} finding(s) across {2} tracked scripts." -f $analyzerVersion, $findings.Count, $files.Count)
        exit 1
    }

    Write-Host ("PSScriptAnalyzer {0}: 0 findings across {1} tracked PowerShell scripts." -f $analyzerVersion, $files.Count) -ForegroundColor Green
} finally {
    Pop-Location
}
