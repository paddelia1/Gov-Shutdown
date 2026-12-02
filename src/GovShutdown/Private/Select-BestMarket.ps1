<#
Script            : Market filtering and selection
FileName          : Select-BestMarket.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private
Version           : 1.0.0
Purpose           : Keeps markets that ask "shutdown within the horizon" and picks one per source
#>

function Test-MarketTitle {
    [CmdletBinding()]
    param(
        [string]$Title,
        [string[]]$Include,
        [string[]]$Exclude
    )
    if ([string]::IsNullOrWhiteSpace($Title)) { return $false }
    $included = $false
    foreach ($pattern in $Include) {
        if ($Title -match $pattern) { $included = $true; break }
    }
    if (-not $included) { return $false }
    foreach ($pattern in $Exclude) {
        if ($Title -match $pattern) { return $false }
    }
    return $true
}

function Test-MarketInWindow {
    [CmdletBinding()]
    param(
        $EndDate,
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [int]$HorizonDays = 28,
        [int]$GraceDays = 3
    )
    $end = ConvertTo-DateTimeOffsetSafe -Value $EndDate
    if ($null -eq $end) { return $false }
    $windowEnd = $Now.AddDays($HorizonDays + $GraceDays)
    return ($end -ge $Now -and $end -le $windowEnd)
}

function Select-BestMarket {
    <#
    Rules:
      - probability strictly between 0 and 1
      - end date inside [now, now + horizon + grace]
      - volume >= MinVolume when the source reports volume
      - title passes include/exclude patterns (unless SkipTitleMatch)
    "Shutdown by <date>" contracts are cumulative, so the latest end date inside the
    window best answers "shutdown in the next N weeks". Ties go to higher volume.
    #>
    [CmdletBinding()]
    param(
        [object[]]$Markets,
        [Parameter(Mandatory)]$Settings,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [switch]$SkipTitleMatch
    )
    $minVolume = ConvertTo-DoubleSafe -Value $Config.MinVolume
    if ($null -eq $minVolume) { $minVolume = 0 }

    $candidates = foreach ($m in @($Markets)) {
        if ($null -eq $m) { continue }
        if ($null -eq $m.Probability -or $m.Probability -le 0 -or $m.Probability -ge 1) { continue }
        if (-not (Test-MarketInWindow -EndDate $m.EndDate -Now $Now -HorizonDays ([int]$Settings.HorizonDays) -GraceDays ([int]$Settings.WindowGraceDays))) { continue }
        if ($null -ne $m.Volume -and $m.Volume -lt $minVolume) { continue }
        if (-not $SkipTitleMatch -and -not (Test-MarketTitle -Title $m.Title -Include $Settings.Matching.Include -Exclude $Settings.Matching.Exclude)) { continue }
        $m
    }

    return @($candidates) |
        Sort-Object -Property @{ Expression = { $_.EndDate }; Descending = $true }, @{ Expression = { [double]($_.Volume ?? 0) }; Descending = $true } |
        Select-Object -First 1
}
