<#
Script            : PredictIt source
FileName          : PredictIt.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.0
Purpose           : Pulls binary shutdown markets from the public PredictIt market data feed
#>

function ConvertFrom-PredictItFeed {
    [CmdletBinding()]
    param(
        $Response,
        [string[]]$Include,
        [double]$MaxSpread = 0.15
    )
    foreach ($mkt in @($Response.markets)) {
        if ($null -eq $mkt) { continue }
        if ($mkt.status -and $mkt.status -ne 'Open') { continue }

        $nameHit = $false
        foreach ($pattern in $Include) { if ([string]$mkt.name -match $pattern) { $nameHit = $true; break } }
        if (-not $nameHit) { continue }

        # Only single-contract (Yes/No) markets map cleanly to one probability
        $contracts = @($mkt.contracts)
        if ($contracts.Count -ne 1) { continue }
        $c = $contracts[0]

        # PredictIt: bestBuyYesCost = ask, bestSellYesCost = bid. No volume in the feed.
        New-MarketEstimate -Source 'PredictIt' `
            -Title $mkt.name `
            -Url $mkt.url `
            -Probability (Get-MarketPrice -Bid $c.bestSellYesCost -Ask $c.bestBuyYesCost -Last $c.lastTradePrice -MaxSpread $MaxSpread) `
            -EndDate $c.dateEnd `
            -Volume $null `
            -VolumeUnit 'USD'
    }
}

function Get-PredictItMarkets {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Settings,
        [string]$FixtureDirectory
    )
    $resp = Invoke-JsonRequest -Uri ([string]$Config.Url) -Settings $Settings -FixtureName 'predictit' -FixtureDirectory $FixtureDirectory
    return @(ConvertFrom-PredictItFeed -Response $resp -Include $Settings.Matching.Include -MaxSpread ([double]$Config.MaxSpread))
}
