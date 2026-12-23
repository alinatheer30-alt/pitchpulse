# PitchPulse (free edition)

A native iOS football app (SwiftUI + WidgetKit). **It costs nothing to run.** There's no server, no API key, no subscription and no paid Apple account.

| What | Free source |
|---|---|
| Live scores, fixtures, results, line-ups and formations, timeline, live text commentary, stats, standings, head-to-head, odds, player profiles and headshots, search | ESPN's public feeds (no key needed) |
| News | ESPN + BBC Sport + The Guardian RSS |
| Kick-off weather | Open-Meteo (no key) |
| TV rights in Bahrain/GCC | Built-in list. Every entry links to its source |
| Notifications | On-device: exact-time kick-off alerts + live checks |
| Installing on your iPhone | Free Apple ID in Xcode |
| Checking it compiles | GitHub Actions (free) |

## Install on your iPhone (about 10 minutes, all free)

1. On your Mac, install **Xcode** from the App Store (free).
2. Open **Xcode → Settings → Accounts → +** and add your normal Apple ID.
3. In Terminal:
   ```bash
   cd ~/Downloads/PitchPulse/ios && ./setup.sh
   ```
   This installs XcodeGen if needed and opens the project.
4. Plug in your iPhone and select it at the top of Xcode. In each target's **Signing & Capabilities** tab, choose your Apple ID as the Team. Then press **▶ Run**.
5. On the iPhone, go to **Settings → General → VPN & Device Management**, tap your Apple ID and choose **Trust**. Also turn on **Settings → Privacy & Security → Developer Mode**.

**Free Apple ID limit (Apple's rule):** the app stops opening after 7 days. Re-run step 4 to renew it in one click. To renew automatically with no Mac, use the free **SideStore** app. Alternatively, Apple's $99/yr program removes the limit, but you don't need it.

## Notifications without paying for a server
- **Kick-off:** scheduled on the phone for the exact kick-off time of every followed team's next matches. These fire even if the app is closed.
- **Goals, red cards, VAR, substitutions, line-ups, half-time, full-time:** checked every 60 seconds while PitchPulse is open. When it's closed, they're checked whenever iOS allows a background refresh, usually every 15–30 minutes. iOS controls that timing. Instant background goal alerts would need Apple's paid push service.

## Check that it builds, free, without your Mac
Push this folder to a GitHub repository. The included workflow (`.github/workflows/ios.yml`) builds the app and widgets on GitHub's Macs and runs the tests on every push. The tests include real-data checks against a known finished match (Everton 2–0 Southampton: scorer, minute, attendance, referee, and the player ID behind each line-up face), Barcelona's next fixture, the league widget feed and player search. If you connect GitHub in Claude's settings, I can push it and fix any build errors myself.

## Match analysis, predictions and ratings
- **Analysis** (button on every match): what happened, what worked and what didn't for each side, and a prediction for each team's next match. Rules in `ios/Shared/MatchAnalysis.swift`; every line is backed by a number in the feed.
- **Predictions**: a goals model using the last 10 results and the league table, blended with bookmaker prices when the feed has them. Estimates, not betting advice.
- **PitchPulse ratings**: our own score from goals, assists, shots, fouls, cards, saves and goals conceded. The free feed has no per-player passes, tackles or duels.

## What's verified (23 December 2026)
- Tested on Linux with live ESPN data (`.github/workflows/linux.yml`): day fixtures, tables, teams, squads, search, news, analysis, predictions, TV rights.
- **Not yet verified: the screens, widgets and notifications.** They need a Mac build (`.github/workflows/ios.yml`).

## Limits of the free data
- No xG, heatmaps or predicted line-ups, and no Bahrain, UAE or Qatar domestic leagues.
- Exact channels come from `data/channels.json`, which has to be kept up to date. Without an entry the app shows the rights holder only (`ios/Shared/Broadcasts.swift`).
- ESPN's feeds are public but undocumented and do change: in December 2026 they stopped accepting date ranges.

`extras/optional-paid-backend/` holds the earlier server version (API-Football + push). You don't need it.
