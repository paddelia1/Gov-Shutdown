<#
Script            : Manual analyst estimates
FileName          : Manual.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.0
Purpose           : Turns hand-entered estimates (bank notes, analysts) in settings.json into source rows; stale entries drop out
#>

function Get-ManualMarkets {
    <#
    Entry format in settings.json -> Sources.Manual.Entries:
      { "Name": "Goldman Sachs note", "Probability": 0.40, "Url": "https://...", "AsOf": "2026-12-01", "EndDate": "2026-12-12" }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][datetimeoffset]$Now
    )
    $maxAge = [int]($Config.MaxAgeDays ?? 7)
    foreach ($e in @($Config.Entries)) {
        if ($null -eq $e) { continue }
        $asOf = ConvertTo-DateTimeOffsetSafe -Value $e.AsOf
        if ($null -eq $asOf -or ($Now - $asOf).TotalDays -gt $maxAge) { continue }

        New-MarketEstimate -Source "Manual - $($e.Name)" `
            -Title $e.Name `
            -Url $e.Url `
            -Probability $e.Probability `
            -EndDate $e.EndDate `
            -Volume $null `
            -VolumeUnit 'n/a'
    }
}
