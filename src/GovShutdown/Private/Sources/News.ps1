<#
Script            : Breaking news headlines
FileName          : News.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 16:10 EST
Modified          : 2026-12-02 16:10 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.1
Purpose           : Latest shutdown headlines (title, outlet, link only) from a Google News RSS search - display only, not used in the consensus
#>

function ConvertFrom-NewsRss {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Xml,
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [int]$MaxItems = 5,
        [int]$MaxAgeHours = 48
    )
    [xml]$doc = $Xml
    $items = foreach ($item in @($doc.rss.channel.item)) {
        if ($null -eq $item) { continue }
        $published = ConvertTo-DateTimeOffsetSafe -Value ([string]$item.pubDate)
        if ($null -eq $published -or ($Now - $published).TotalHours -gt $MaxAgeHours) { continue }

        $source = if ($item.source -is [System.Xml.XmlElement]) { [string]$item.source.InnerText } else { [string]$item.source }
        $title  = [string]$item.title
        # Google News appends " - Outlet" to every title
        if ($source -and $title.EndsWith(" - $($source)")) {
            $title = $title.Substring(0, $title.Length - $source.Length - 3)
        }
        [pscustomobject]@{
            Title     = $title.Trim()
            Url       = [string]$item.link
            Source    = $source
            Published = $published
        }
    }
    # Newest first, one headline per title
    return @($items | Sort-Object -Property Published -Descending | Sort-Object -Property Title -Unique |
            Sort-Object -Property Published -Descending | Select-Object -First $MaxItems)
}

function Get-ShutdownHeadlines {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Settings,
        [Parameter(Mandatory)][datetimeoffset]$Now
    )
    $xml = Invoke-TextRequest -Uri ([string]$Settings.News.Url) -Settings $Settings
    return @(ConvertFrom-NewsRss -Xml $xml -Now $Now -MaxItems ([int]$Settings.News.MaxItems) -MaxAgeHours ([int]$Settings.News.MaxAgeHours))
}
