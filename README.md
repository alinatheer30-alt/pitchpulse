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

## What's verified, honestly
- ✅ I checked ESPN's field names and these exact values by reading live ESPN responses (Dec 2026): status, scores, key events, line-ups with formation and position codes, headshot URLs, attendance, officials, commentary, search and player profile.
- ✅ The formation-layout logic was simulated and gives the expected rows.
- ❌ **The app has not been compiled or run yet.** There was no Xcode in my environment. Expect possibly a few compile errors on the first build. The GitHub workflow or Xcode will show them.

## Limits of the free data (hidden in the app, never faked)
- **Player match ratings and rating-change alerts:** no free source has them, so they're hidden.
- **Heatmaps, xG and predicted line-ups:** not in the free feeds.
- **UAE, Qatar and Bahrain domestic leagues:** not covered by ESPN. The Saudi Pro League, Gulf national teams, AFC competitions, World Cup qualifiers and Asian Cup are covered.
- **TV:** per-match channel confirmations exist free only for the US, via ESPN. For Bahrain the app shows verified *competition* rights: beIN SPORTS for the Premier League, LaLiga, and the Champions, Europa and Conference Leagues. It labels them as rights, not as confirmed for that match.
- **Data source:** ESPN's feeds are public but undocumented, so ESPN could change them. All parsing is defensive, so missing fields show as unavailable rather than crashing.

`extras/optional-paid-backend/` holds the earlier server version (API-Football + push). You don't need it.
