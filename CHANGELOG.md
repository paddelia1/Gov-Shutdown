# Changelog

## 1.0.3 - 2026-12-02
- New: Open Graph and Twitter card meta tags plus docs/assets/img/og-card.png (1200x627) so LinkedIn and other sites show a preview image.

## 1.0.2 - 2026-12-02
- New: Fiscal footer (Treasury Fiscal Data API) - total debt, debt limit, room under the limit, TGA cash. Display only.

## 1.0.1 - 2026-12-02
- Fix: Kalshi series renamed to KXGOVTSHUTDOWN; the keyword scan now matches "shut down" as well as "shutdown"; date-only Kalshi titles get a "Government shutdown:" prefix.
- Fix: the -Now parameter (Nullable unwrap) in Invoke-ShutdownScan.
- Skip reasons now name the nearest rejected market and its end date.
- New: Breaking news section (Google News RSS, last 48 hours, display only).

## 1.0.0 - 2026-12-02
- Initial scaffold: PowerShell 7 collector module, 5 market sources plus manual entries, weighted log-odds consensus.
- GitHub Pages site in docs/ with consensus meter, source table, and daily trend line.
- Top-level KPI badge: Unlikely (green) / Possible (yellow) / Likely (red), thresholds in settings.json.
- Daily GitHub Action with Pester gate and data commit.
