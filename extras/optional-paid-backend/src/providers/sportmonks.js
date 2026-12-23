// Optional secondary provider: confirmed per-fixture TV stations and text commentary.
// Sportmonks uses its own IDs, so fixtures are matched to API-Football fixtures by
// kickoff date + normalised team names. Unmatched fixtures simply show no confirmed channel.
import { config } from '../config.js';
import { cache } from '../cache.js';

export const sportmonksEnabled = () => Boolean(config.sportmonks.token);

async function sm(path, params = {}, ttl = 600) {
  const qs = new URLSearchParams(params);
  const key = `sm:${path}?${qs}`;
  return cache.wrap(key, ttl, async () => {
    const res = await fetch(`${config.sportmonks.baseURL}${path}?${qs}`, {
      headers: { Authorization: config.sportmonks.token },
      signal: AbortSignal.timeout(10_000),
    });
    if (!res.ok) throw new Error(`Sportmonks HTTP ${res.status}`);
    return (await res.json()).data;
  });
}

export function normaliseTeamName(name = '') {
  return name
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/\b(fc|cf|sc|afc|ac|club|de|cd|ud|sad|ssc|as|the)\b/g, ' ')
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

export function teamsMatch(a, b) {
  const x = normaliseTeamName(a), y = normaliseTeamName(b);
  if (!x || !y) return false;
  return x === y || x.includes(y) || y.includes(x);
}

/** Find the Sportmonks fixture that corresponds to a normalised PitchPulse fixture. */
export async function findSportmonksFixture(fixture) {
  if (!sportmonksEnabled()) return null;
  const date = fixture.kickoff.slice(0, 10);
  const list = await sm(`/fixtures/date/${date}`, { include: 'participants', per_page: 50 }, 3600);
  return (
    list?.find((f) => {
      const home = f.participants?.find((p) => p.meta?.location === 'home');
      const away = f.participants?.find((p) => p.meta?.location === 'away');
      return home && away && teamsMatch(home.name, fixture.home.name) && teamsMatch(away.name, fixture.away.name);
    }) ?? null
  );
}

/** Confirmed TV stations for a fixture, grouped by country ID. */
export async function confirmedStations(fixture) {
  const smFixture = await findSportmonksFixture(fixture);
  if (!smFixture) return { matched: false, stations: [] };
  const data = await sm(`/fixtures/${smFixture.id}`, { include: 'tvStations.tvStation;tvStations.country' }, 1800);
  const stations = (data?.tvstations ?? data?.tvStations ?? []).map((t) => ({
    name: t.tvstation?.name ?? t.tvStation?.name ?? null,
    url: t.tvstation?.url ?? t.tvStation?.url ?? null,
    logo: t.tvstation?.image_path ?? t.tvStation?.image_path ?? null,
    type: t.tvstation?.type ?? t.tvStation?.type ?? null,
    countryId: t.country_id ?? null,
    country: t.country?.name ?? null,
  })).filter((s) => s.name);
  return { matched: true, sportmonksFixtureId: smFixture.id, stations };
}

export async function commentary(fixture) {
  const smFixture = await findSportmonksFixture(fixture);
  if (!smFixture) return null;
  const data = await sm(`/fixtures/${smFixture.id}`, { include: 'comments' }, fixture.status.isLive ? 20 : 3600);
  const items = (data?.comments ?? [])
    .map((c) => ({ minute: c.minute, extra: c.extra_minute ?? null, text: c.comment, important: !!c.is_important, goal: !!c.is_goal }))
    .sort((a, b) => b.minute - a.minute || (b.extra ?? 0) - (a.extra ?? 0));
  return items.length ? items : null;
}
