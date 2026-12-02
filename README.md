<!-- Gov-Shutdown | Version 1.0.2 -->
# US Gov Shutdown Sentiment (Gov-Shutdown)

**Version 1.0.2**. This GitHub Page updates every day with the chance of a US federal government shutdown in the **next 4 weeks**. It shows a consensus figure first, then up to 10 individual source estimates.

## How it works

1. **GitHub Action** (`.github/workflows/daily-update.yml`) runs daily at 6:17 AM Eastern. It also runs on demand from the Actions tab.
2. **PowerShell 7 collector** (`src/GovShutdown`) queries each source's public API. It keeps open markets whose title asks "shutdown by/on <date>" and whose date falls inside `now + HorizonDays + WindowGraceDays`. It then picks one market per source, the one with the latest qualifying date. "Shutdown by X" contracts are cumulative, so that market comes closest to "within 4 weeks".
3. **Weighting**: `BaseWeight x VolumeFactor`. VolumeFactor is `log10(volume+1) / log10(RefVolume+1)`, clamped to 0.25 - 1.
4. **Consensus**: a weighted average in log-odds space, with each input clamped to 1% - 99%. The JSON also records the median, the mean, the spread and a confidence label (High needs 3+ sources within 15 points).
5. **KPI**: a green/yellow/red badge at the top of the page. Under 25% shows **Unlikely**, 25% to under 60% shows **Possible**, and 60% or more shows **Likely**. Change the cut-offs in `Kpi.PossibleFrom` / `Kpi.LikelyFrom` in `config/settings.json`.
6. **Breaking news**: up to 5 headlines from the last 48 hours, pulled from a Google News RSS search and shown as title, outlet and link. They are for display only and do not feed the consensus. Turn this off with `News.Enabled`.
7. **Fiscal footer**: total federal debt, the statutory debt limit, room left under it, and Treasury cash (the Treasury General Account). The figures come from the public U.S. Treasury Fiscal Data API, which needs no key. They are context only: a shutdown is a lapse in appropriations, not a cash shortage, so they do not feed the odds. Turn this off with `Fiscal.Enabled`.
8. The collector writes `docs/data/latest.json` and `docs/data/history.json` (one point per day, 180 days kept). The Action commits them, and Pages republishes.

## Sources

| Source | Auth | Default weight | Notes |
|---|---|---|---|
| Kalshi | none | 1.0 | Series `KXGOVTSHUTDOWN` (2026+) and `KXGOVSHUT` (older), plus a keyword scan of open events |
| Polymarket | none | 1.0 | Gamma `public-search` |
| PredictIt | none | 0.7 | Single-contract markets only; the feed has no volume, so the factor is fixed |
| Metaculus | **token** | 0.8 | Set repo secret `METACULUS_TOKEN`; skipped when it is not set |
| Manifold | none | 0.5 | Play money, so lower weight |
| Manual | n/a | 0.5 | Analyst or bank estimates you enter in `config/settings.json`; dropped after `MaxAgeDays` |

Manual entry example (`Sources.Manual.Entries`):

```json
{ "Name": "Goldman Sachs note", "Probability": 0.40, "Url": "https://...", "AsOf": "2026-12-01", "EndDate": "2026-12-12" }
```

## Folder tree

```
Gov-Shutdown/
  .github/workflows/daily-update.yml   Daily scan + commit
  config/settings.json                 Horizon, weights, matching patterns, deadline
  docs/                                GitHub Pages root
    index.html                         Page (version at top)
    assets/css/site.css
    assets/js/app.js
    data/latest.json                   Written by the collector
    data/history.json                  Written by the collector
  scripts/
    Update-ShutdownData.ps1            Entry point (Action + local)
    Initialize-Repo.ps1                One-time git init / first commit / push
  src/GovShutdown/                     PowerShell module
    GovShutdown.psd1 / .psm1
    Public/                            Invoke-ShutdownScan, Get-ShutdownConsensus, Export-ShutdownReport
    Private/                           Helpers, Select-BestMarket
    Private/Sources/                   One file per source
  tests/
    GovShutdown.Tests.ps1              Pester 5
    fixtures/*.json                    Offline API samples
```

## Local use (PowerShell 7.2+)

```powershell
cd C:\Users\phili\source\repos\Gov-Shutdown

# Tests
Invoke-Pester ./tests -Output Detailed

# Offline run on fixtures, nothing written
./scripts/Update-ShutdownData.ps1 -FixtureDirectory ./tests/fixtures -NoWrite

# Live scan, print only
./scripts/Update-ShutdownData.ps1 -NoWrite

# Live scan and write docs/data
./scripts/Update-ShutdownData.ps1
```

## First-time GitHub setup

1. Create an empty repo named `Gov-Shutdown` on GitHub. Do not add a README.
2. `./scripts/Initialize-Repo.ps1 -RemoteUrl https://github.com/<you>/Gov-Shutdown.git`
3. Go to repo **Settings -> Pages -> Build and deployment -> Deploy from a branch -> `main` / `/docs`**.
4. Go to **Settings -> Actions -> General -> Workflow permissions -> Read and write**.
5. (Optional) In **Settings -> Secrets -> Actions**, add `METACULUS_TOKEN`.
6. Go to **Actions -> Daily shutdown odds update -> Run workflow** for the first run.

## Maintenance

- **Next deadline**: update `NextFundingDeadline.Date` in `config/settings.json` whenever Congress passes a new CR. The page counts down to this date.
- **Kalshi series renamed**: add the new ticker to `SeriesTickers`. The keyword scan should catch it in the meantime.
- **Wrong market picked**: tighten the `Matching.Exclude` regex list.
- **Time zone**: `TimeZoneId` (IANA). All timestamps are written in that zone, never UTC. If it is left empty, the machine's local zone is used.
