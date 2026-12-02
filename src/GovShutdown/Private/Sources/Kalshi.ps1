<#
Script            : Kalshi source
FileName          : Kalshi.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 16:10 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.1
Purpose           : Pulls open shutdown markets from the public Kalshi trade API (no auth)
#>

function ConvertFrom-KalshiMarkets {
    [CmdletBinding()]
    param(
        [object[]]$Markets,
        [string]$EventTitle,
        [double]$MaxSpread = 0.15
    )
    foreach ($m in @($Markets)) {
        if ($null -eq $m) { continue }
        if ($m.status -and $m.status -notin @('open', 'active')) { continue }

        $title = @($EventTitle, $m.title, $m.yes_sub_title) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1
        # Series markets can carry only a date label (e.g. "Dec 12, 2026") - make the title self-describing
        if ([string]$title -notmatch 'shut ?down') { $title = "Government shutdown: $($title)" }
        $series = ([string]$m.event_ticker).Split('-')[0].ToLowerInvariant()
        $volume = $m.volume_fp ?? $m.volume

        New-MarketEstimate -Source 'Kalshi' `
            -Title $title `
            -Url "https://kalshi.com/markets/$($series)" `
            -Probability (Get-MarketPrice -Bid $m.yes_bid_dollars -Ask $m.yes_ask_dollars -Last $m.last_price_dollars -MaxSpread $MaxSpread) `
            -EndDate $m.close_time `
            -Volume $volume `
            -VolumeUnit 'contracts'
    }
}

function Get-KalshiMarkets {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Settings,
        [string]$FixtureDirectory
    )
    $base    = ([string]$Config.BaseUrl).TrimEnd('/')
    $results = [System.Collections.Generic.List[object]]::new()
    $seen    = [System.Collections.Generic.HashSet[string]]::new()

    # 1. Known series tickers
    foreach ($series in @($Config.SeriesTickers)) {
        $uri  = "$($base)/markets?series_ticker=$([uri]::EscapeDataString($series))&status=open&limit=200"
        $resp = Invoke-JsonRequest -Uri $uri -Settings $Settings -FixtureName 'kalshi' -FixtureDirectory $FixtureDirectory
        foreach ($est in (ConvertFrom-KalshiMarkets -Markets $resp.markets -MaxSpread ([double]$Config.MaxSpread))) {
            $results.Add($est)
        }
        foreach ($m in @($resp.markets)) { if ($m.ticker) { [void]$seen.Add([string]$m.ticker) } }
    }

    # 2. Keyword scan of open events - catches a renamed series. Skipped in fixture mode.
    if ($Config.KeywordScan -and [string]::IsNullOrWhiteSpace($FixtureDirectory)) {
        $cursor = ''
        for ($page = 1; $page -le [int]$Config.KeywordScanMaxPages; $page++) {
            $uri = "$($base)/events?status=open&with_nested_markets=true&limit=200"
            if ($cursor) { $uri = "$($uri)&cursor=$([uri]::EscapeDataString($cursor))" }
            $resp = Invoke-JsonRequest -Uri $uri -Settings $Settings

            foreach ($evt in @($resp.events)) {
                $hit = $false
                foreach ($kw in @($Config.Keywords)) {
                    if ([string]$evt.title -match $kw) { $hit = $true; break }
                }
                if (-not $hit) { continue }
                $fresh = @($evt.markets) | Where-Object { $_.ticker -and -not $seen.Contains([string]$_.ticker) }
                foreach ($est in (ConvertFrom-KalshiMarkets -Markets $fresh -EventTitle $evt.title -MaxSpread ([double]$Config.MaxSpread))) {
                    $results.Add($est)
                }
                foreach ($m in @($fresh)) { [void]$seen.Add([string]$m.ticker) }
            }

            $cursor = [string]$resp.cursor
            if ([string]::IsNullOrWhiteSpace($cursor)) { break }
        }
    }
    return $results.ToArray()
}
