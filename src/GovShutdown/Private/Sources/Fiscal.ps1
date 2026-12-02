<#
Script            : Federal debt and cash snapshot
FileName          : Fiscal.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 16:40 EST
Modified          : 2026-12-02 16:40 EST
Preferred Location: Gov-Shutdown\src\GovShutdown\Private\Sources
Version           : 1.0.2
Purpose           : Footer data from the public Treasury Fiscal Data API (no key): total debt, debt limit headroom, TGA cash.
                    Context only - debt-limit and cash figures do not feed the shutdown consensus.
#>

function ConvertFrom-FiscalDebt {
    [CmdletBinding()]
    param($Response)
    $row = @($Response.data)[0]
    if ($null -eq $row) { return $null }
    [pscustomobject]@{
        DebtTotal = ConvertTo-DoubleSafe -Value $row.tot_pub_debt_out_amt
        DebtDate  = ConvertTo-IsoDate -Value $row.record_date
    }
}

function ConvertFrom-FiscalLimit {
    <#
    DTS Table III-C, amounts in millions of USD, latest record_date only:
      subject to limit = Held by the Public + Intragovernmental - Not Subject to Limit + Other Debt Subject to Limit
    #>
    [CmdletBinding()]
    param($Response)
    $rows = @($Response.data)
    if ($rows.Count -eq 0) { return $null }
    $latest = ($rows | ForEach-Object { ConvertTo-IsoDate -Value $_.record_date } | Sort-Object -Descending | Select-Object -First 1)
    $today  = @($rows | Where-Object { (ConvertTo-IsoDate -Value $_.record_date) -eq $latest })

    $sum = { param($catg) [double](($today | Where-Object { $_.debt_catg -eq $catg } | ForEach-Object { ConvertTo-DoubleSafe -Value $_.close_today_bal } | Measure-Object -Sum).Sum) }

    $limitM   = & $sum 'Statutory Debt Limit'
    $subjectM = (& $sum 'Debt Held by the Public') + (& $sum 'Intragovernmental Holdings') - (& $sum 'Debt Not Subject to Limit') + (& $sum 'Other Debt Subject to Limit')
    if ($limitM -le 0) { return $null }

    [pscustomobject]@{
        DebtLimit          = $limitM * 1e6
        DebtSubjectToLimit = $subjectM * 1e6
        Headroom           = ($limitM - $subjectM) * 1e6
        LimitDate          = $latest
    }
}

function ConvertFrom-FiscalCash {
    [CmdletBinding()]
    param($Response)
    $row = @($Response.data | Where-Object { $_.account_type -eq 'Treasury General Account (TGA) Closing Balance' }) | Select-Object -First 1
    if ($null -eq $row) { return $null }
    # DTS quirk: the closing balance is published in open_today_bal (close_today_bal is "null")
    $m = ConvertTo-DoubleSafe -Value $row.close_today_bal
    if ($null -eq $m) { $m = ConvertTo-DoubleSafe -Value $row.open_today_bal }
    [pscustomobject]@{
        Cash     = $m * 1e6
        CashDate = ConvertTo-IsoDate -Value $row.record_date
    }
}

function Get-FiscalSnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Settings,
        [string]$FixtureDirectory
    )
    $base = ([string]$Settings.Fiscal.BaseUrl).TrimEnd('/')
    $tga  = [uri]::EscapeDataString('Treasury General Account (TGA) Closing Balance')

    $debt  = ConvertFrom-FiscalDebt -Response (Invoke-JsonRequest -Settings $Settings -FixtureName 'fiscal_debt' -FixtureDirectory $FixtureDirectory `
                -Uri "$($base)/v2/accounting/od/debt_to_penny?sort=-record_date&page[size]=1")
    $limit = ConvertFrom-FiscalLimit -Response (Invoke-JsonRequest -Settings $Settings -FixtureName 'fiscal_limit' -FixtureDirectory $FixtureDirectory `
                -Uri "$($base)/v1/accounting/dts/debt_subject_to_limit?sort=-record_date&page[size]=20")
    $cash  = ConvertFrom-FiscalCash -Response (Invoke-JsonRequest -Settings $Settings -FixtureName 'fiscal_cash' -FixtureDirectory $FixtureDirectory `
                -Uri "$($base)/v1/accounting/dts/operating_cash_balance?filter=account_type:eq:$($tga)&sort=-record_date&page[size]=1")

    [pscustomobject]@{
        DebtTotal          = $debt.DebtTotal
        DebtDate           = $debt.DebtDate
        DebtLimit          = $limit.DebtLimit
        DebtSubjectToLimit = $limit.DebtSubjectToLimit
        Headroom           = $limit.Headroom
        LimitDate          = $limit.LimitDate
        Cash               = $cash.Cash
        CashDate           = $cash.CashDate
    }
}
