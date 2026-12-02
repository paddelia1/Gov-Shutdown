<#
Script            : Report writer
FileName          : Export-ShutdownReport.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 16:40 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Public
Version           : 1.0.2
Purpose           : Writes docs/data/latest.json and upserts today into docs/data/history.json for the GitHub Page
#>

function Export-ShutdownReport {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]$Result,
        [Parameter(Mandatory)][string]$RepoRoot
    )
    $s    = $Result.Settings
    $tzId = [string]$s.TimeZoneId

    $possibleFrom = [double]($s.Kpi.PossibleFrom ?? 0.25)
    $likelyFrom   = [double]($s.Kpi.LikelyFrom ?? 0.60)
    $risk = Get-ShutdownRiskLevel -Probability $Result.Consensus.Probability -PossibleFrom $possibleFrom -LikelyFrom $likelyFrom

    $latest = [ordered]@{
        version     = [string]$s.Version
        generatedAt = Format-LocalTime -Value $Result.GeneratedAt -TimeZoneId $tzId
        timeZone    = $tzId
        horizonDays = [int]$s.HorizonDays
        windowEnd   = Format-LocalTime -Value $Result.WindowEnd -TimeZoneId $tzId
        nextDeadline = [ordered]@{
            date  = [string]$s.NextFundingDeadline.Date
            label = [string]$s.NextFundingDeadline.Label
        }
        kpi         = [ordered]@{
            label        = $risk.Label
            color        = $risk.Color
            possibleFrom = $possibleFrom
            likelyFrom   = $likelyFrom
        }
        consensus   = [ordered]@{
            probability = $Result.Consensus.Probability
            median      = $Result.Consensus.Median
            mean        = $Result.Consensus.Mean
            spread      = $Result.Consensus.Spread
            sourceCount = $Result.Consensus.SourceCount
            confidence  = $Result.Consensus.Confidence
            method      = $Result.Consensus.Method
        }
        sources     = @(foreach ($src in $Result.Sources) {
            [ordered]@{
                source      = $src.Source
                market      = $src.Title
                url         = $src.Url
                probability = [math]::Round([double]$src.Probability, 4)
                endDate     = Format-LocalTime -Value $src.EndDate -TimeZoneId $tzId
                volume      = if ($null -ne $src.Volume) { [math]::Round([double]$src.Volume, 0) } else { $null }
                volumeUnit  = $src.VolumeUnit
                weight      = $src.Weight
            }
        })
        headlines   = @(foreach ($n in @($Result.Headlines)) {
            [ordered]@{
                title     = $n.Title
                url       = $n.Url
                source    = $n.Source
                published = Format-LocalTime -Value $n.Published -TimeZoneId $tzId
            }
        })
        fiscal      = if ($null -ne $Result.Fiscal) {
            [ordered]@{
                debtTotal          = $Result.Fiscal.DebtTotal
                debtDate           = $Result.Fiscal.DebtDate
                debtLimit          = $Result.Fiscal.DebtLimit
                debtSubjectToLimit = $Result.Fiscal.DebtSubjectToLimit
                headroom           = $Result.Fiscal.Headroom
                limitDate          = $Result.Fiscal.LimitDate
                cash               = $Result.Fiscal.Cash
                cashDate           = $Result.Fiscal.CashDate
            }
        } else { $null }
        skipped     = @(foreach ($sk in $Result.Skipped) { [ordered]@{ source = $sk.Source; reason = $sk.Reason } })
    }

    $latestPath  = Join-Path $RepoRoot ([string]$s.Output.LatestPath)
    $historyPath = Join-Path $RepoRoot ([string]$s.Output.HistoryPath)

    # History: one point per local calendar day, today replaces any earlier run today
    $today   = ([datetimeoffset]$Result.GeneratedAt).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $history = @()
    if (Test-Path -LiteralPath $historyPath) {
        $raw = Get-Content -LiteralPath $historyPath -Raw
        if (-not [string]::IsNullOrWhiteSpace($raw)) { $history = @($raw | ConvertFrom-Json) }
    }
    # ConvertFrom-Json (PS 7.0-7.4) turns ISO date strings into [datetime] - normalize back to yyyy-MM-dd
    $history = @(foreach ($h in $history) {
        $d = if ($h.date -is [datetime]) { $h.date.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture) } else { [string]$h.date }
        [pscustomobject]@{ date = $d; probability = $h.probability; sourceCount = $h.sourceCount }
    })
    $history = @($history | Where-Object { $_.date -ne $today })
    $history += [pscustomobject]@{
        date        = $today
        probability = $Result.Consensus.Probability
        sourceCount = $Result.Consensus.SourceCount
    }
    $history = @($history | Sort-Object -Property { [string]$_.date } | Select-Object -Last ([int]$s.Output.HistoryMaxDays))

    if ($PSCmdlet.ShouldProcess($latestPath, 'Write latest.json and history.json')) {
        foreach ($p in @($latestPath, $historyPath)) {
            $dir = Split-Path -Parent $p
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        }
        $latest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $latestPath -Encoding utf8NoBOM
        ConvertTo-Json -InputObject @($history) -Depth 4 | Set-Content -LiteralPath $historyPath -Encoding utf8NoBOM
    }

    [pscustomobject]@{ LatestPath = $latestPath; HistoryPath = $historyPath; HistoryPoints = $history.Count }
}
