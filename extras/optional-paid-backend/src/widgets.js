// Widget feeds. The old widget said "No upcoming matches" because it only looked at today's
// date. These feeds ask the provider for the NEXT fixtures directly (`next=N`), with a dated
// range search across the current and next season as a fallback.
import { af } from './providers/apiFootball.js';
import { normalizeFixture } from './normalize.js';
import { currentSeasonFor } from './config.js';

const UPCOMING_OR_LIVE = new Set(['scheduled', 'firstHalf', 'halfTime', 'secondHalf', 'extraTime', 'extraTimeBreak', 'penalties', 'live', 'suspended', 'interrupted']);

/** Pure: keep live + future fixtures, sorted by kickoff, limited to `count`. */
export function selectUpcoming(fixtures, now = new Date(), count = 5) {
  const nowSec = Math.floor(now.getTime() / 1000);
  return fixtures
    .filter((f) => UPCOMING_OR_LIVE.has(f.status.phase))
    .filter((f) => f.status.isLive || f.timestamp >= nowSec - 60) // future, or kicked off <1 min ago awaiting status
    .sort((a, b) => a.timestamp - b.timestamp)
    .slice(0, count);
}

const isoDay = (d) => d.toISOString().slice(0, 10);

async function rangeFallback(filter, now, count) {
  const from = isoDay(now);
  const to = isoDay(new Date(now.getTime() + 120 * 86400_000));
  const season = currentSeasonFor(now);
  for (const s of [season, season + 1, now.getUTCFullYear()]) {
    const { response } = await af('/fixtures', { ...filter, season: s, from, to }, 1800);
    const picked = selectUpcoming(response.map(normalizeFixture), now, count);
    if (picked.length) return picked;
  }
  return [];
}

export async function teamUpcoming(teamId, count = 3, now = new Date()) {
  // One shared live=all call (cached 15s for every user), filtered to this team.
  const live = await af('/fixtures', { live: 'all' }, 15).catch(() => ({ response: [] }));
  const liveForTeam = live.response.filter((r) => r.teams.home.id === teamId || r.teams.away.id === teamId);
  const { response } = await af('/fixtures', { team: teamId, next: Math.max(count, 3) }, 600);
  let fixtures = selectUpcoming([...liveForTeam, ...response].map(normalizeFixture), now, count);
  if (!fixtures.length) fixtures = await rangeFallback({ team: teamId }, now, count);
  return dedupe(fixtures);
}

export async function leagueUpcoming(leagueId, count = 6, now = new Date()) {
  const { response } = await af('/fixtures', { league: leagueId, next: Math.max(count, 10) }, 600);
  let fixtures = selectUpcoming(response.map(normalizeFixture), now, count);
  if (!fixtures.length) fixtures = await rangeFallback({ league: leagueId }, now, count);
  return dedupe(fixtures);
}

function dedupe(list) {
  const seen = new Set();
  return list.filter((f) => (seen.has(f.id) ? false : seen.add(f.id)));
}
