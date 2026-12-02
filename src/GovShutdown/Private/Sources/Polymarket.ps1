<#
Script            : Polymarket source
FileName          : Polymarket.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.0
Purpose           : Pulls shutdown markets from the public Polymarket Gamma API (no auth)
#>

function Get-PolymarketYesPrice {
    [CmdletBinding()]
    param($Outcomes, $OutcomePrices)
    # The raw API returns both fields as JSON-encoded strings, e.g. "[\"Yes\", \"No\"]"
    $names  = if ($Outcomes -is [string]) { @($Outcomes | ConvertFrom-Json) } else { @($Outcomes) }
    $prices = if ($OutcomePrices -is [string]) { @($OutcomePrices | ConvertFrom-Json) } else { @($OutcomePrices) }
    for ($i = 0; $i -lt $names.Count; $i++) {
        if ([string]$names[$i] -eq 'Yes' -and $i -lt $prices.Count) {
            return ConvertTo-DoubleSafe -Value $prices[$i]
        }
    }
    return $null
}

function ConvertFrom-PolymarketSearch {
    [CmdletBinding()]
    param(
        $Response,
        [double]$MaxSpread = 0.15
    )
    foreach ($evt in @($Response.events)) {
        if ($null -eq $evt -or $evt.closed -eq $true) { continue }
        foreach ($m in @($evt.markets)) {
            if ($null -eq $m -or $m.closed -eq $true) { continue }

            # Tight book -> midpoint; otherwise the displayed outcome price, then last trade
            $displayed = Get-PolymarketYesPrice -Outcomes $m.outcomes -OutcomePrices $m.outcomePrices
            $prob = Get-MarketPrice -Bid $m.bestBid -Ask $m.bestAsk -Last ($displayed ?? $m.lastTradePrice) -MaxSpread $MaxSpread

            New-MarketEstimate -Source 'Polymarket' `
                -Title $m.question `
                -Url "https://polymarket.com/event/$($evt.slug)" `
                -Probability $prob `
                -EndDate $m.endDate `
                -Volume ($m.volumeNum ?? $m.volume) `
                -VolumeUnit 'USD'
        }
    }
}

function Get-PolymarketMarkets {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Settings,
        [string]$FixtureDirectory
    )
    $uri  = "$(([string]$Config.BaseUrl).TrimEnd('/'))/public-search?q=$([uri]::EscapeDataString([string]$Config.Query))"
    $resp = Invoke-JsonRequest -Uri $uri -Settings $Settings -FixtureName 'polymarket' -FixtureDirectory $FixtureDirectory
    return @(ConvertFrom-PolymarketSearch -Response $resp -MaxSpread ([double]$Config.MaxSpread))
}
