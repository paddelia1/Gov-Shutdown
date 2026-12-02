<#
Script            : GovShutdown Pester tests
FileName          : GovShutdown.Tests.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 16:40 EST
Preferred Location: Gov-Shutdown\tests
Version           : 1.0.2
Purpose           : Unit tests for helpers, matching, consensus, and an offline end-to-end run on fixtures
Run               : Invoke-Pester ./tests -Output Detailed   (Pester 5.5+)
#>

BeforeAll {
    $script:RepoRoot     = Resolve-Path (Join-Path $PSScriptRoot '..')
    $script:SettingsPath = Join-Path $script:RepoRoot 'config/settings.json'
    $script:FixtureDir   = Join-Path $PSScriptRoot 'fixtures'
    $script:FixedNow     = [datetimeoffset]::Parse('2026-12-02T14:30:00-05:00', [cultureinfo]::InvariantCulture)
    Import-Module (Join-Path $script:RepoRoot 'src/GovShutdown/GovShutdown.psd1') -Force
}

Describe 'Helpers' {
    It 'parses invariant-culture number strings' {
        InModuleScope GovShutdown { ConvertTo-DoubleSafe -Value '0.185' | Should -Be 0.185 }
    }
    It 'returns null for N/A dates' {
        InModuleScope GovShutdown { ConvertTo-DateTimeOffsetSafe -Value 'N/A' | Should -BeNullOrEmpty }
    }
    It 'converts epoch milliseconds' {
        InModuleScope GovShutdown {
            (ConvertTo-DateTimeOffsetSafe -Value ([long]1797310800000)).UtcDateTime | Should -Be ([datetime]'2026-12-15T05:00:00')
        }
    }
    It 'uses the midpoint when the spread is tight' {
        InModuleScope GovShutdown { [math]::Round((Get-MarketPrice -Bid '0.34' -Ask '0.36' -Last '0.30'), 4) | Should -Be 0.35 }
    }
    It 'falls back to last trade when the spread is wide' {
        InModuleScope GovShutdown { Get-MarketPrice -Bid 0.10 -Ask 0.50 -Last 0.27 | Should -Be 0.27 }
    }
    It 'treats ask 1.00 as an empty book' {
        InModuleScope GovShutdown { Get-MarketPrice -Bid 0.20 -Ask 1.00 -Last 0.22 | Should -Be 0.22 }
    }
}

Describe 'Title matching' {
    It 'accepts <Title>' -ForEach @(
        @{ Title = 'Government shutdown by December 31?' }
        @{ Title = 'Will the federal government shut down before January 1, 2027?' }
    ) {
        InModuleScope GovShutdown -Parameters @{ T = $Title; S = (Get-Content $SettingsPath -Raw | ConvertFrom-Json) } {
            Test-MarketTitle -Title $T -Include $S.Matching.Include -Exclude $S.Matching.Exclude | Should -BeTrue
        }
    }
    It 'rejects <Title>' -ForEach @(
        @{ Title = 'How long will the government shutdown last?' }
        @{ Title = 'Will there be exactly 1 government shutdown by December 31, 2027?' }
        @{ Title = 'Will there be no government shutdown by December 31, 2027?' }
        @{ Title = 'DHS shutdown by December 20?' }
        @{ Title = 'Will Trump meet with Pope Leo in 2026?' }
    ) {
        InModuleScope GovShutdown -Parameters @{ T = $Title; S = (Get-Content $SettingsPath -Raw | ConvertFrom-Json) } {
            Test-MarketTitle -Title $T -Include $S.Matching.Include -Exclude $S.Matching.Exclude | Should -BeFalse
        }
    }
}

Describe 'Horizon window' {
    It 'includes a market ending inside horizon + grace' {
        InModuleScope GovShutdown -Parameters @{ N = $FixedNow } {
            Test-MarketInWindow -EndDate '2027-01-01T04:59:00Z' -Now $N -HorizonDays 28 -GraceDays 3 | Should -BeTrue
        }
    }
    It 'excludes a market ending after horizon + grace' {
        InModuleScope GovShutdown -Parameters @{ N = $FixedNow } {
            Test-MarketInWindow -EndDate '2027-01-10T00:00:00Z' -Now $N -HorizonDays 28 -GraceDays 3 | Should -BeFalse
        }
    }
    It 'excludes a market that already closed' {
        InModuleScope GovShutdown -Parameters @{ N = $FixedNow } {
            Test-MarketInWindow -EndDate '2026-10-01T14:00:00Z' -Now $N | Should -BeFalse
        }
    }
}

Describe 'Get-ShutdownConsensus' {
    It 'returns 50 percent for symmetric equal-weight inputs' {
        $r = Get-ShutdownConsensus -Estimates @(
            [pscustomobject]@{ Probability = 0.2; Weight = 1 }
            [pscustomobject]@{ Probability = 0.8; Weight = 1 }
        )
        $r.Probability | Should -Be 0.5
        $r.Confidence  | Should -Be 'Low'
    }
    It 'returns the single input unchanged' {
        (Get-ShutdownConsensus -Estimates @([pscustomobject]@{ Probability = 0.3; Weight = 0.7 })).Probability | Should -Be 0.3
    }
    It 'handles an empty list' {
        $r = Get-ShutdownConsensus -Estimates @()
        $r.SourceCount | Should -Be 0
        $r.Probability | Should -BeNullOrEmpty
    }
}

Describe 'Get-ShutdownRiskLevel' {
    It '<P> maps to <Label>' -ForEach @(
        @{ P = 0.10; Label = 'Unlikely'; Color = 'green' }
        @{ P = 0.25; Label = 'Possible'; Color = 'yellow' }
        @{ P = 0.59; Label = 'Possible'; Color = 'yellow' }
        @{ P = 0.60; Label = 'Likely';   Color = 'red' }
    ) {
        $r = Get-ShutdownRiskLevel -Probability $P -PossibleFrom 0.25 -LikelyFrom 0.60
        $r.Label | Should -Be $Label
        $r.Color | Should -Be $Color
    }
    It 'returns No data for a null consensus' {
        (Get-ShutdownRiskLevel -Probability $null).Label | Should -Be 'No data'
    }
}

Describe 'Offline end-to-end scan' {
    BeforeAll {
        $script:Result = Invoke-ShutdownScan -SettingsPath $SettingsPath -FixtureDirectory $FixtureDir -Now $FixedNow
        $script:BySource = @{}
        foreach ($s in $script:Result.Sources) { $script:BySource[$s.Source] = $s }
    }
    It 'accepts all five market sources' {
        $Result.Sources.Count | Should -Be 5
    }
    It 'Kalshi picks the Dec 12 deadline market at the midpoint' {
        $BySource['Kalshi'].Probability | Should -Be 0.35
    }
    It 'Polymarket picks the latest in-window market (by Dec 31)' {
        $BySource['Polymarket'].Title | Should -Be 'Government shutdown by December 31?'
        $BySource['Polymarket'].Probability | Should -Be 0.225
    }
    It 'PredictIt uses the bid/ask midpoint and ignores multi-contract markets' {
        $BySource['PredictIt'].Probability | Should -Be 0.295
    }
    It 'Manifold ignores the 2027 market outside the window' {
        $BySource['Manifold'].Probability | Should -Be 0.30
    }
    It 'Metaculus reads the recency-weighted center' {
        $BySource['Metaculus'].Probability | Should -Be 0.27
    }
    It 'pools to about 28.6 percent' {
        $Result.Consensus.Probability | Should -BeGreaterOrEqual 0.284
        $Result.Consensus.Probability | Should -BeLessOrEqual 0.288
        $Result.Consensus.Median | Should -Be 0.295
        $Result.Consensus.Confidence | Should -Be 'High'
    }
    It 'writes latest.json and history.json' {
        $out = Export-ShutdownReport -Result $Result -RepoRoot $TestDrive
        Test-Path $out.LatestPath  | Should -BeTrue
        $latest = Get-Content $out.LatestPath -Raw | ConvertFrom-Json
        $latest.sources.Count | Should -Be 5
        $latest.kpi.label     | Should -Be 'Possible'
        $latest.kpi.color     | Should -Be 'yellow'
        Get-Content $out.LatestPath -Raw | Should -Match '"generatedAt": "2026-12-02T14:30:00-05:00"'
        @(Get-Content $out.HistoryPath -Raw | ConvertFrom-Json).Count | Should -Be 1
    }
    It 'replaces, not duplicates, a second run on the same day' {
        $out = Export-ShutdownReport -Result $Result -RepoRoot $TestDrive
        @(Get-Content $out.HistoryPath -Raw | ConvertFrom-Json).Count | Should -Be 1
    }
}

Describe 'Manual entries' {
    It 'keeps fresh entries and drops stale ones' {
        InModuleScope GovShutdown -Parameters @{ N = $FixedNow } {
            $cfg = [pscustomobject]@{
                MaxAgeDays = 7
                Entries    = @(
                    [pscustomobject]@{ Name = 'Fresh note'; Probability = 0.4; Url = 'https://example.com/a'; AsOf = '2026-12-01'; EndDate = '2026-12-12' }
                    [pscustomobject]@{ Name = 'Stale note'; Probability = 0.9; Url = 'https://example.com/b'; AsOf = '2026-11-01'; EndDate = '2026-12-12' }
                )
            }
            $rows = @(Get-ManualMarkets -Config $cfg -Now $N)
            $rows.Count | Should -Be 1
            $rows[0].Source | Should -Be 'Manual - Fresh note'
        }
    }
}

Describe 'Kalshi title normalization' {
    It 'prefixes a date-only series market title' {
        InModuleScope GovShutdown {
            $m = [pscustomobject]@{ ticker = 'KXGOVTSHUTDOWN-26DEC12'; event_ticker = 'KXGOVTSHUTDOWN-26DEC12'; status = 'active'
                yes_sub_title = 'Dec 12, 2026'; close_time = '2026-12-12T15:00:00Z'; yes_bid_dollars = '0.15'; yes_ask_dollars = '0.17'; volume_fp = '900000' }
            $est = @(ConvertFrom-KalshiMarkets -Markets @($m))
            $est[0].Title | Should -Be 'Government shutdown: Dec 12, 2026'
            $est[0].Url   | Should -Be 'https://kalshi.com/markets/kxgovtshutdown'
            $est[0].Probability | Should -Be 0.16
        }
    }
}

Describe 'News headlines' {
    It 'keeps headlines from the last 48 hours, newest first, with the outlet suffix removed' {
        InModuleScope GovShutdown -Parameters @{ X = (Get-Content (Join-Path $FixtureDir 'news.xml') -Raw); N = $FixedNow } {
            $h = @(ConvertFrom-NewsRss -Xml $X -Now $N -MaxItems 5 -MaxAgeHours 48)
            $h.Count | Should -Be 2
            $h[0].Title  | Should -Be 'Senate Democrats weigh stopgap terms ahead of Dec. 11 deadline'
            $h[0].Source | Should -Be 'Example Wire'
        }
    }
}

Describe 'Fiscal snapshot' {
    BeforeAll {
        $script:Fiscal = InModuleScope GovShutdown -Parameters @{ S = (Get-Content $SettingsPath -Raw | ConvertFrom-Json); F = $FixtureDir } {
            Get-FiscalSnapshot -Settings $S -FixtureDirectory $F
        }
    }
    It 'reads total debt from Debt to the Penny' {
        $Fiscal.DebtTotal | Should -Be 40906043927527.08
        $Fiscal.DebtDate  | Should -Be '2026-11-30'
    }
    It 'computes debt-limit headroom from the latest day only' {
        $Fiscal.DebtLimit | Should -Be 41103996e6
        $Fiscal.Headroom  | Should -Be 457282e6
        $Fiscal.LimitDate | Should -Be '2026-12-01'
    }
    It 'reads TGA cash from open_today_bal when close_today_bal is null' {
        $Fiscal.Cash     | Should -Be 1031763e6
        $Fiscal.CashDate | Should -Be '2026-11-30'
    }
}
