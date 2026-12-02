<#
Script            : Consensus calculation
FileName          : Get-ShutdownConsensus.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Public
Version           : 1.0.0
Purpose           : Weighted log-odds pooling of source probabilities, plus median, mean, spread and confidence
#>

function Get-SourceWeight {
    <#
    Weight = BaseWeight x VolumeFactor
    VolumeFactor = clamp(log10(volume + 1) / log10(RefVolume + 1), 0.25, 1)
      - RefVolume 0 or missing -> 1 (source has no volume concept, e.g. Manual)
      - volume missing          -> 0.5
    #>
    [CmdletBinding()]
    param(
        [double]$BaseWeight = 1.0,
        $Volume,
        $RefVolume
    )
    $ref = ConvertTo-DoubleSafe -Value $RefVolume
    $vol = ConvertTo-DoubleSafe -Value $Volume
    if ($null -eq $ref -or $ref -le 0) { return [math]::Round($BaseWeight, 4) }
    if ($null -eq $vol) { return [math]::Round($BaseWeight * 0.5, 4) }

    $factor = [math]::Log10($vol + 1) / [math]::Log10($ref + 1)
    $factor = [math]::Min(1.0, [math]::Max(0.25, $factor))
    return [math]::Round($BaseWeight * $factor, 4)
}

function Get-ShutdownRiskLevel {
    <#
    Maps the consensus to the top-level KPI:
      p <  PossibleFrom               -> Unlikely (green)
      PossibleFrom <= p < LikelyFrom  -> Possible (yellow)
      p >= LikelyFrom                 -> Likely   (red)
    #>
    [CmdletBinding()]
    param(
        $Probability,
        [double]$PossibleFrom = 0.25,
        [double]$LikelyFrom = 0.60
    )
    $p = ConvertTo-DoubleSafe -Value $Probability
    if ($null -eq $p) { return [pscustomobject]@{ Label = 'No data'; Color = 'grey' } }
    if ($p -ge $LikelyFrom)   { return [pscustomobject]@{ Label = 'Likely';   Color = 'red' } }
    if ($p -ge $PossibleFrom) { return [pscustomobject]@{ Label = 'Possible'; Color = 'yellow' } }
    return [pscustomobject]@{ Label = 'Unlikely'; Color = 'green' }
}

function Get-ShutdownConsensus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Estimates
    )
    $valid = @($Estimates | Where-Object { $null -ne $_.Probability -and $_.Weight -gt 0 })
    if ($valid.Count -eq 0) {
        return [pscustomobject]@{
            Probability = $null; Median = $null; Mean = $null; Spread = $null
            SourceCount = 0; Confidence = 'None'; Method = 'Weighted log-odds pool'
        }
    }

    $eps = 0.01
    $sumW = 0.0
    $sumL = 0.0
    foreach ($e in $valid) {
        $p = [math]::Min(1 - $eps, [math]::Max($eps, [double]$e.Probability))
        $sumL += [double]$e.Weight * [math]::Log($p / (1 - $p))
        $sumW += [double]$e.Weight
    }
    $pooled = 1 / (1 + [math]::Exp(-($sumL / $sumW)))

    $sorted = @($valid | ForEach-Object { [double]$_.Probability } | Sort-Object)
    $n = $sorted.Count
    $median = if ($n % 2 -eq 1) { $sorted[[int][math]::Floor($n / 2)] } else { ($sorted[$n / 2 - 1] + $sorted[$n / 2]) / 2 }
    $mean   = ($sorted | Measure-Object -Average).Average
    $spread = $sorted[-1] - $sorted[0]

    $confidence = if ($n -ge 3 -and $spread -le 0.15) { 'High' }
                  elseif ($n -ge 2 -and $spread -le 0.30) { 'Medium' }
                  else { 'Low' }

    [pscustomobject]@{
        Probability = [math]::Round($pooled, 4)
        Median      = [math]::Round($median, 4)
        Mean        = [math]::Round($mean, 4)
        Spread      = [math]::Round($spread, 4)
        SourceCount = $n
        Confidence  = $confidence
        Method      = 'Weighted log-odds pool'
    }
}
