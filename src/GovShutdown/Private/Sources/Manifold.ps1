<#
Script            : Manifold source
FileName          : Manifold.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.0
Purpose           : Pulls binary shutdown markets from the public Manifold API (play money - lower weight)
#>

function ConvertFrom-ManifoldSearch {
    [CmdletBinding()]
    param([object[]]$Response)
    foreach ($m in @($Response)) {
        if ($null -eq $m) { continue }
        if ($m.isResolved -eq $true) { continue }
        if ($m.outcomeType -ne 'BINARY') { continue }

        New-MarketEstimate -Source 'Manifold' `
            -Title $m.question `
            -Url $m.url `
            -Probability $m.probability `
            -EndDate $m.closeTime `
            -Volume $m.volume `
            -VolumeUnit 'mana'
    }
}

function Get-ManifoldMarkets {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Settings,
        [string]$FixtureDirectory
    )
    $uri  = "$(([string]$Config.BaseUrl).TrimEnd('/'))/search-markets?term=$([uri]::EscapeDataString([string]$Config.Query))&filter=open&limit=50"
    $resp = Invoke-JsonRequest -Uri $uri -Settings $Settings -FixtureName 'manifold' -FixtureDirectory $FixtureDirectory
    return @(ConvertFrom-ManifoldSearch -Response @($resp))
}
