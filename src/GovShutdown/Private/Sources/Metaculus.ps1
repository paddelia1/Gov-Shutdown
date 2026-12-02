<#
Script            : Metaculus source
FileName          : Metaculus.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.0
Purpose           : Pulls binary shutdown questions from Metaculus (API token required, read from env var)
#>

function ConvertFrom-MetaculusPosts {
    [CmdletBinding()]
    param($Response)
    foreach ($post in @($Response.results)) {
        if ($null -eq $post -or $null -eq $post.question) { continue }
        $q = $post.question
        if ($q.type -and $q.type -ne 'binary') { continue }

        $latest = $q.aggregations.recency_weighted.latest
        $prob   = $null
        if ($null -ne $latest -and $null -ne $latest.centers) { $prob = @($latest.centers)[0] }

        New-MarketEstimate -Source 'Metaculus' `
            -Title ($post.title ?? $q.title) `
            -Url "https://www.metaculus.com/questions/$($post.id)/" `
            -Probability $prob `
            -EndDate ($q.scheduled_resolve_time ?? $q.scheduled_close_time) `
            -Volume ($post.nr_forecasters ?? $q.nr_forecasters) `
            -VolumeUnit 'forecasters'
    }
}

function Get-MetaculusMarkets {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Settings,
        [string]$FixtureDirectory
    )
    $headers = @{}
    if ([string]::IsNullOrWhiteSpace($FixtureDirectory)) {
        $token = [Environment]::GetEnvironmentVariable([string]$Config.TokenEnvVar)
        if ([string]::IsNullOrWhiteSpace($token)) {
            throw "Skipped - no API token in env var $($Config.TokenEnvVar)"
        }
        $headers['Authorization'] = "Token $($token)"
    }
    $uri  = "$(([string]$Config.BaseUrl).TrimEnd('/'))/posts/?search=$([uri]::EscapeDataString([string]$Config.Query))&statuses=open&forecast_type=binary&limit=20"
    $resp = Invoke-JsonRequest -Uri $uri -Settings $Settings -Headers $headers -FixtureName 'metaculus' -FixtureDirectory $FixtureDirectory
    return @(ConvertFrom-MetaculusPosts -Response $resp)
}
