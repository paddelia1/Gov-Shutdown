<#
Script            : Daily shutdown odds update
FileName          : Update-ShutdownData.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\scripts
Version           : 1.0.0
Purpose           : Entry point used by the GitHub Action and for local runs - scans sources, prints a table, writes docs/data
#>
#Requires -Version 7.2
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$SettingsPath = (Join-Path $PSScriptRoot '../config/settings.json'),
    # Offline run against test fixtures, e.g. -FixtureDirectory .\tests\fixtures
    [string]$FixtureDirectory,
    # Scan and print only - do not touch docs/data
    [switch]$NoWrite
)

$ErrorActionPreference = 'Stop'
$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
Import-Module (Join-Path $repoRoot 'src/GovShutdown/GovShutdown.psd1') -Force

$result = Invoke-ShutdownScan -SettingsPath (Resolve-Path $SettingsPath) -FixtureDirectory $FixtureDirectory

Write-Host ''
Write-Host "Gov-Shutdown $($result.Settings.Version) - scan at $($result.GeneratedAt.ToString('yyyy-MM-dd HH:mm zzz'))"
Write-Host "Window: next $($result.Settings.HorizonDays) days (to $($result.WindowEnd.ToString('yyyy-MM-dd')))"

$columns = @(
    'Source',
    @{ Name = 'Pct'; Expression = { '{0:N1}' -f ($_.Probability * 100) } },
    'Weight',
    @{ Name = 'Ends'; Expression = { if ($_.EndDate) { $_.EndDate.ToString('yyyy-MM-dd') } } },
    @{ Name = 'Volume'; Expression = { if ($null -ne $_.Volume) { '{0:N0} {1}' -f $_.Volume, $_.VolumeUnit } } },
    'Title'
)
$result.Sources | Select-Object -Property $columns |
    Format-Table -AutoSize | Out-String | Write-Host

if ($result.Skipped.Count -gt 0) {
    Write-Host 'Skipped:'
    $result.Skipped | Format-Table -AutoSize -Wrap | Out-String | Write-Host
}

$c = $result.Consensus
if ($c.SourceCount -eq 0) {
    Write-Warning 'No usable sources - data files left unchanged.'
    exit 1
}
$risk = Get-ShutdownRiskLevel -Probability $c.Probability -PossibleFrom ([double]$result.Settings.Kpi.PossibleFrom) -LikelyFrom ([double]$result.Settings.Kpi.LikelyFrom)
Write-Host "KPI: $($risk.Label.ToUpperInvariant()) ($($risk.Color))"
Write-Host "CONSENSUS: $('{0:N1}' -f ($c.Probability * 100))% (median $('{0:N1}' -f ($c.Median * 100))%, $($c.SourceCount) sources, confidence $($c.Confidence))"

if (-not $NoWrite) {
    $out = Export-ShutdownReport -Result $result -RepoRoot $repoRoot
    Write-Host "Wrote $($out.LatestPath) and $($out.HistoryPath) ($($out.HistoryPoints) history points)"
}
