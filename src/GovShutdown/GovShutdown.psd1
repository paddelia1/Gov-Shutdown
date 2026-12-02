<#
Script            : GovShutdown module manifest
FileName          : GovShutdown.psd1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown
Version           : 1.0.0
Purpose           : Manifest for the US government shutdown odds collector module
#>
@{
    RootModule        = 'GovShutdown.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5f0d7c2e-8a41-4b6e-9d3c-2f6a1e7b9c40'
    Author            = 'Philippe Addelia'
    Description       = 'Collects US government shutdown probabilities from prediction markets and builds a weighted consensus.'
    PowerShellVersion = '7.2'
    FunctionsToExport = @(
        'Invoke-ShutdownScan',
        'Get-ShutdownConsensus',
        'Export-ShutdownReport',
        'Get-ShutdownRiskLevel'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
