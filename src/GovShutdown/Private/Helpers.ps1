<#
Script            : Shared helper functions
FileName          : Helpers.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 16:40 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private
Version           : 1.0.2
Purpose           : HTTP with retry, fixture loading, safe type conversion, local time, market object factory
#>

function Get-LocalNow {
    [CmdletBinding()]
    param(
        [string]$TimeZoneId
    )
    # Rule: never UTC. Use the configured zone (the GitHub runner itself runs in UTC),
    # otherwise the local machine zone.
    if ([string]::IsNullOrWhiteSpace($TimeZoneId)) {
        return [datetimeoffset]::Now
    }
    $tz = [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
    return [System.TimeZoneInfo]::ConvertTime([datetimeoffset]::UtcNow, $tz)
}

function Format-LocalTime {
    [CmdletBinding()]
    param(
        $Value,
        [string]$TimeZoneId
    )
    $dto = ConvertTo-DateTimeOffsetSafe -Value $Value
    if ($null -eq $dto) { return $null }
    if (-not [string]::IsNullOrWhiteSpace($TimeZoneId)) {
        $tz  = [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
        $dto = [System.TimeZoneInfo]::ConvertTime($dto, $tz)
    }
    else {
        $dto = $dto.ToLocalTime()
    }
    return $dto.ToString('yyyy-MM-ddTHH:mm:sszzz', [cultureinfo]::InvariantCulture)
}

function ConvertTo-DoubleSafe {
    [CmdletBinding()]
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [double] -or $Value -is [int] -or $Value -is [long] -or $Value -is [decimal]) { return [double]$Value }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    $parsed = 0.0
    if ([double]::TryParse($text, [System.Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function ConvertTo-DateTimeOffsetSafe {
    [CmdletBinding()]
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetimeoffset]) { return $Value }
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [System.DateTimeKind]::Unspecified) {
            $Value = [datetime]::SpecifyKind($Value, [System.DateTimeKind]::Utc)
        }
        return [datetimeoffset]$Value
    }
    if ($Value -is [long] -or $Value -is [int] -or $Value -is [double] -or $Value -is [decimal]) {
        # Epoch milliseconds (Manifold closeTime)
        return [datetimeoffset]::FromUnixTimeMilliseconds([long]$Value)
    }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text) -or $text -eq 'N/A') { return $null }
    $parsed = [datetimeoffset]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal
    if ([datetimeoffset]::TryParse($text, [cultureinfo]::InvariantCulture, $styles, [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function Get-MarketPrice {
    <#
    Returns the best probability estimate for a YES contract:
    bid/ask midpoint when the spread is tight, otherwise last trade.
    #>
    [CmdletBinding()]
    param(
        $Bid,
        $Ask,
        $Last,
        [double]$MaxSpread = 0.15
    )
    $b = ConvertTo-DoubleSafe -Value $Bid
    $a = ConvertTo-DoubleSafe -Value $Ask
    $l = ConvertTo-DoubleSafe -Value $Last

    $hasBook = ($null -ne $b -and $null -ne $a -and $b -gt 0 -and $a -gt 0 -and $a -lt 1 -and $a -ge $b)
    if ($hasBook -and (($a - $b) -le $MaxSpread)) { return ($a + $b) / 2 }
    if ($null -ne $l -and $l -gt 0) { return $l }
    if ($hasBook) { return ($a + $b) / 2 }
    return $null
}

function New-MarketEstimate {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Source,
        [string]$Title,
        [string]$Url,
        $Probability,
        $EndDate,
        $Volume,
        [string]$VolumeUnit = 'USD'
    )
    $prob = ConvertTo-DoubleSafe -Value $Probability
    if ($null -ne $prob) { $prob = [math]::Round($prob, 4) }
    [pscustomobject]@{
        Source      = $Source
        Title       = $Title
        Url         = $Url
        Probability = $prob
        EndDate     = ConvertTo-DateTimeOffsetSafe -Value $EndDate
        Volume      = ConvertTo-DoubleSafe -Value $Volume
        VolumeUnit  = $VolumeUnit
    }
}

function Invoke-JsonRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Uri,
        [Parameter(Mandatory)]$Settings,
        [hashtable]$Headers = @{},
        [string]$FixtureName,
        [string]$FixtureDirectory
    )
    # Offline mode: return the fixture file instead of calling the network
    if (-not [string]::IsNullOrWhiteSpace($FixtureDirectory)) {
        $fixturePath = Join-Path $FixtureDirectory "$($FixtureName).json"
        if (-not (Test-Path -LiteralPath $fixturePath)) {
            throw "Fixture not found: $($fixturePath)"
        }
        return (Get-Content -LiteralPath $fixturePath -Raw | ConvertFrom-Json)
    }

    $maxRetries = [int]$Settings.Http.MaxRetries
    if ($maxRetries -lt 1) { $maxRetries = 1 }
    $attempt = 0
    while ($true) {
        $attempt++
        try {
            return Invoke-RestMethod -Uri $Uri -Method Get -Headers $Headers `
                -TimeoutSec ([int]$Settings.Http.TimeoutSec) `
                -UserAgent ([string]$Settings.Http.UserAgent) -ErrorAction Stop
        }
        catch {
            if ($attempt -ge $maxRetries) {
                throw "Request failed after $($attempt) attempt(s): $($Uri) - $($_.Exception.Message)"
            }
            Start-Sleep -Seconds ([math]::Pow(2, $attempt))
        }
    }
}

function Invoke-TextRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Uri,
        [Parameter(Mandatory)]$Settings
    )
    $maxRetries = [math]::Max(1, [int]$Settings.Http.MaxRetries)
    for ($attempt = 1; ; $attempt++) {
        try {
            return (Invoke-WebRequest -Uri $Uri -Method Get -TimeoutSec ([int]$Settings.Http.TimeoutSec) `
                    -UserAgent ([string]$Settings.Http.UserAgent) -ErrorAction Stop).Content
        }
        catch {
            if ($attempt -ge $maxRetries) {
                throw "Request failed after $($attempt) attempt(s): $($Uri) - $($_.Exception.Message)"
            }
            Start-Sleep -Seconds ([math]::Pow(2, $attempt))
        }
    }
}

function ConvertTo-IsoDate {
    # ConvertFrom-Json may turn "2026-11-30" into [datetime]; always hand back yyyy-MM-dd
    [CmdletBinding()]
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture) }
    return ([string]$Value).Substring(0, [math]::Min(10, ([string]$Value).Length))
}
