<#
Script            : Shutdown scan orchestrator
FileName          : Invoke-ShutdownScan.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 15:08 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Public
Version           : 1.0.0
Purpose           : Runs every enabled source, selects one in-window market per source, weights it and builds the consensus
#>

function Invoke-ShutdownScan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SettingsPath,
        # Offline/test mode: read <source>.json from this folder instead of the network
        [string]$FixtureDirectory,
        # Override "now" for deterministic tests
        [Nullable[datetimeoffset]]$Now
    )
    $settings = Get-Content -LiteralPath $SettingsPath -Raw | ConvertFrom-Json
    # PowerShell unwraps [Nullable[T]] parameters, so $Now is already a [datetimeoffset] (no .Value)
    $nowValue = if ($null -ne $Now) { [datetimeoffset]$Now } else { Get-LocalNow -TimeZoneId $settings.TimeZoneId }

    $accepted = [System.Collections.Generic.List[object]]::new()
    $skipped  = [System.Collections.Generic.List[object]]::new()

    $order = @('Kalshi', 'Polymarket', 'PredictIt', 'Metaculus', 'Manifold', 'Manual')
    foreach ($name in $order) {
        $cfg = $settings.Sources.$name
        if ($null -eq $cfg -or -not $cfg.Enabled) {
            $skipped.Add([pscustomobject]@{ Source = $name; Reason = 'Disabled in settings' })
            continue
        }
        try {
            if ($name -eq 'Manual') {
                $rows = @(Get-ManualMarkets -Config $cfg -Now $nowValue)
                foreach ($row in $rows) {
                    $best = Select-BestMarket -Markets @($row) -Settings $settings -Config $cfg -Now $nowValue -SkipTitleMatch
                    if ($best) {
                        $best | Add-Member -NotePropertyName Weight -NotePropertyValue (Get-SourceWeight -BaseWeight ([double]$cfg.BaseWeight) -Volume $null -RefVolume $cfg.RefVolume)
                        $accepted.Add($best)
                    }
                }
                continue
            }

            $markets = @(& "Get-$($name)Markets" -Config $cfg -Settings $settings -FixtureDirectory $FixtureDirectory)
            $best    = Select-BestMarket -Markets $markets -Settings $settings -Config $cfg -Now $nowValue
            if ($null -eq $best) {
                $skipped.Add([pscustomobject]@{
                    Source = $name
                    Reason = "No open market inside the $($settings.HorizonDays)-day window ($($markets.Count) scanned)"
                })
                continue
            }
            $best | Add-Member -NotePropertyName Weight -NotePropertyValue (Get-SourceWeight -BaseWeight ([double]$cfg.BaseWeight) -Volume $best.Volume -RefVolume $cfg.RefVolume)
            $accepted.Add($best)
        }
        catch {
            $skipped.Add([pscustomobject]@{ Source = $name; Reason = $_.Exception.Message })
        }
    }

    $top = @($accepted | Sort-Object -Property Weight -Descending | Select-Object -First ([int]$settings.MaxSources))

    [pscustomobject]@{
        Settings    = $settings
        GeneratedAt = $nowValue
        WindowEnd   = $nowValue.AddDays([int]$settings.HorizonDays)
        Consensus   = Get-ShutdownConsensus -Estimates $top
        Sources     = $top
        Skipped     = $skipped.ToArray()
    }
}
