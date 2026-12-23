// PitchPulse API gateway. Zero dependencies — Node 22 standard library only.
import http from 'node:http';
import { gzipSync } from 'node:zlib';
import { config, currentSeasonFor } from './config.js';
import { af, afAllPages, quota } from './providers/apiFootball.js';
import { commentary, sportmonksEnabled } from './providers/sportmonks.js';
import {
  normalizeFixture, overlayLive, normalizeEvents, normalizeLineups, normalizeTeamStats, normalizeMatchPlayers,
  normalizeOdds, normalizeStandings, normalizePlayer, normalizeTeamRef, media,
} from './normalize.js';
import { broadcastForFixture, loadRights } from './broadcast.js';
import { teamUpcoming, leagueUpcoming } from './widgets.js';
import { newsFor } from './news.js';
import { kickoffWeather } from './weather.js';
import { JsonStore } from './store.js';
import { NotificationEngine } from './notifications/engine.js';
import { cache } from './cache.js';

const T = config.ttl;
const routes = [];
const route = (method, pattern, handler) => {
  const keys = [];
  const rx = new RegExp('^' + pattern.replace(/:(\w+)/g, (_, k) => (keys.push(k), '([^/]+)')) + '$');
  routes.push({ method, rx, keys, handler });
};

// ---------------- Fixtures ----------------
route('GET', '/v1/fixtures', async ({ q }) => {
  const date = q.date ?? new Date().toISOString().slice(0, 10);
  const tz = q.tz ?? 'UTC';
  const isToday = Math.abs(new Date(date) - Date.now()) < 2 * 86400_000;
  const [day, live] = await Promise.all([
    af('/fixtures', { date, timezone: tz }, isToday ? T.fixturesToday : T.fixturesOtherDay),
    isToday ? af('/fixtures', { live: 'all' }, T.live) : { response: [] },
  ]);
  const fixtures = overlayLive(day.response.map(normalizeFixture), live.response.map(normalizeFixture));
  return { date, timezone: tz, stale: !!day.stale, fetchedAt: day.fetchedAt, fixtures };
});

route('GET', '/v1/live', async () => {
  const live = await af('/fixtures', { live: 'all' }, T.live);
  return { fetchedAt: live.fetchedAt, fixtures: live.response.map(normalizeFixture) };
});

async function loadFixture(id) {
  const r = await af('/fixtures', { id }, T.fixtureDetail);
  if (!r.response[0]) throw Object.assign(new Error('Fixture not found'), { status: 404 });
  return { raw: r.response[0], fixture: normalizeFixture(r.response[0]), stale: !!r.stale };
}

// Core match centre (fast path): one provider call — the `id` lookup embeds events, lineups,
// statistics and players.
route('GET', '/v1/fixtures/:id', async ({ p }) => {
  const { raw, fixture, stale } = await loadFixture(p.id);
  return {
    stale,
    fixture,
    events: normalizeEvents(raw.events ?? [], raw.lineups ?? []),
    lineups: (raw.lineups ?? []).length ? normalizeLineups(raw.lineups, raw.players ?? []) : [],
    statistics: normalizeTeamStats(raw.statistics),
    players: normalizeMatchPlayers(raw.players ?? []),
  };
});

// Secondary match-centre data, loaded progressively by the app.
route('GET', '/v1/fixtures/:id/extras', async ({ p, q }) => {
  const country = (q.country ?? 'BH').toUpperCase();
  const { fixture } = await loadFixture(p.id);
  const live = fixture.status.isLive;
  const settled = (pr) => pr.then((v) => v, () => null);
  const [h2h, injuries, odds, liveOdds, standings, weather, broadcast, comments, homeForm, awayForm] = await Promise.all([
    settled(af('/fixtures/headtohead', { h2h: `${fixture.home.id}-${fixture.away.id}`, last: 10 }, 3600)),
    settled(af('/injuries', { fixture: fixture.id }, 1800)),
    settled(af('/odds', { fixture: fixture.id }, T.odds)),
    live ? settled(af('/odds/live', { fixture: fixture.id }, T.liveOdds)) : null,
    settled(af('/standings', { league: fixture.league.id, season: fixture.league.season }, T.standings)),
    settled(kickoffWeather(fixture.venue?.city, fixture.kickoff)),
    settled(broadcastForFixture(fixture, country)),
    sportmonksEnabled() ? settled(commentary(fixture)) : null,
    settled(af('/fixtures', { team: fixture.home.id, last: 5 }, 1800)),
    settled(af('/fixtures', { team: fixture.away.id, last: 5 }, 1800)),
  ]);
  const table = standings ? normalizeStandings(standings.response) : [];
  const teamRows = table.flat().filter((r) => [fixture.home.id, fixture.away.id].includes(r.team.id));
  const form = (res, teamId) =>
    (res?.response ?? []).map(normalizeFixture).map((f) => {
      const us = f.home.id === teamId ? f.goals.home : f.goals.away;
      const them = f.home.id === teamId ? f.goals.away : f.goals.home;
      return { fixtureId: f.id, result: us > them ? 'W' : us < them ? 'L' : 'D', score: `${f.goals.home}-${f.goals.away}`, opponent: f.home.id === teamId ? f.away : f.home, kickoff: f.kickoff };
    });
  return {
    headToHead: (h2h?.response ?? []).map(normalizeFixture),
    injuries: (injuries?.response ?? []).map((i) => ({ player: { id: i.player.id, name: i.player.name, photo: media.player(i.player.id) }, teamId: i.team.id, type: i.player.type, reason: i.player.reason })),
    odds: { preMatch: normalizeOdds(odds?.response), live: liveOdds ? normalizeOdds(liveOdds.response, { live: true }) : null },
    table, tableRows: teamRows,
    form: { home: form(homeForm, fixture.home.id), away: form(awayForm, fixture.away.id) },
    weather,
    broadcast,
    commentary: comments,
    capabilities: { commentary: sportmonksEnabled(), heatmaps: false, predictedLineups: false },
  };
});

// ---------------- Teams ----------------
route('GET', '/v1/teams/:id', async ({ p }) => {
  const [info, next, last, squad] = await Promise.all([
    af('/teams', { id: p.id }, T.teams),
    af('/fixtures', { team: p.id, next: 8 }, 600),
    af('/fixtures', { team: p.id, last: 8 }, 600),
    af('/players/squads', { team: p.id }, T.players).catch(() => ({ response: [] })),
  ]);
  const t = info.response[0];
  if (!t) throw Object.assign(new Error('Team not found'), { status: 404 });
  return {
    team: { id: t.team.id, name: t.team.name, code: t.team.code, country: t.team.country, founded: t.team.founded, national: t.team.national, logo: t.team.logo ?? media.team(t.team.id) },
    venue: t.venue ? { id: t.venue.id, name: t.venue.name, city: t.venue.city, capacity: t.venue.capacity, image: t.venue.image } : null,
    upcoming: next.response.map(normalizeFixture).sort((a, b) => a.timestamp - b.timestamp),
    recent: last.response.map(normalizeFixture).sort((a, b) => b.timestamp - a.timestamp),
    squad: (squad.response[0]?.players ?? []).map((pl) => ({ id: pl.id, name: pl.name, age: pl.age, number: pl.number, position: pl.position, photo: media.player(pl.id) })),
  };
});

route('GET', '/v1/teams/:id/upcoming', async ({ p, q }) => ({ fixtures: await teamUpcoming(Number(p.id), Number(q.count ?? 3)), generatedAt: new Date().toISOString() }));

// ---------------- Competitions ----------------
route('GET', '/v1/leagues', async ({ q }) => {
  const r = await af('/leagues', { current: 'true', ...(q.country ? { country: q.country } : {}), ...(q.type ? { type: q.type } : {}) }, T.leagues);
  return {
    leagues: r.response.map((l) => ({
      id: l.league.id, name: l.league.name, type: l.league.type, logo: l.league.logo,
      country: l.country.name, countryCode: l.country.code, flag: l.country.flag,
      season: l.seasons?.find((s) => s.current)?.year ?? null,
    })),
  };
});

route('GET', '/v1/leagues/:id/teams', async ({ p, q }) => {
  const season = await seasonFor(p.id, q.season);
  const r = await af('/teams', { league: p.id, season }, T.teams);
  return { season, teams: r.response.map((t) => ({ id: t.team.id, name: t.team.name, logo: t.team.logo, national: t.team.national, country: t.team.country })) };
});

route('GET', '/v1/leagues/:id/standings', async ({ p, q }) => {
  const season = await seasonFor(p.id, q.season);
  const r = await af('/standings', { league: p.id, season }, T.standings);
  return { season, groups: normalizeStandings(r.response) };
});

route('GET', '/v1/leagues/:id/fixtures', async ({ p, q }) => {
  const season = await seasonFor(p.id, q.season);
  const from = q.from ?? new Date().toISOString().slice(0, 10);
  const to = q.to ?? new Date(Date.now() + 14 * 86400_000).toISOString().slice(0, 10);
  const r = await af('/fixtures', { league: p.id, season, from, to, timezone: q.tz ?? 'UTC' }, 300);
  return { season, fixtures: r.response.map(normalizeFixture) };
});

route('GET', '/v1/leagues/:id/upcoming', async ({ p, q }) => ({ fixtures: await leagueUpcoming(Number(p.id), Number(q.count ?? 6)), generatedAt: new Date().toISOString() }));

async function seasonFor(leagueId, explicit) {
  if (explicit) return Number(explicit);
  const r = await af('/leagues', { id: leagueId, current: 'true' }, T.leagues).catch(() => null);
  return r?.response?.[0]?.seasons?.find((s) => s.current)?.year ?? currentSeasonFor();
}

// ---------------- Players ----------------
route('GET', '/v1/players/:id', async ({ p, q }) => {
  const seasons = (await af('/players/seasons', { player: p.id }, T.players)).response;
  const latest = q.season ? Number(q.season) : Math.max(...seasons, currentSeasonFor());
  const tryStats = async (s) => (await af('/players', { id: p.id, season: s }, T.players)).response[0];
  let raw = await tryStats(latest);
  if (!raw && seasons.length) raw = await tryStats(Math.max(...seasons.filter((s) => s < latest)));
  const [profile, career, transfers] = await Promise.all([
    raw ? null : af('/players/profiles', { player: p.id }, T.players),
    af('/players/teams', { player: p.id }, T.players).catch(() => ({ response: [] })),
    af('/transfers', { player: p.id }, T.players).catch(() => ({ response: [] })),
  ]);
  const player = raw ? normalizePlayer(raw) : profile?.response?.[0] ? normalizePlayer({ player: profile.response[0].player, statistics: [] }) : null;
  if (!player) throw Object.assign(new Error('Player not found'), { status: 404 });
  return {
    player: { ...player, position: profile?.response?.[0]?.player?.position ?? player.seasons[0]?.position ?? null, number: profile?.response?.[0]?.player?.number ?? player.seasons[0]?.number ?? null },
    availableSeasons: seasons.sort((a, b) => b - a),
    career: career.response.map((c) => ({ team: normalizeTeamRef(c.team), seasons: c.seasons })),
    transfers: (transfers.response[0]?.transfers ?? []).map((t) => ({ date: t.date, type: t.type, from: normalizeTeamRef(t.teams.out), to: normalizeTeamRef(t.teams.in) })),
    capabilities: { heatmap: false, xg: player.seasons.some((s) => s.shots) },
  };
});

route('GET', '/v1/fixtures/:id/players/:pid', async ({ p }) => {
  const { raw } = await loadFixture(p.id);
  const perf = normalizeMatchPlayers(raw.players ?? []).find((x) => x.id === Number(p.pid));
  if (!perf) throw Object.assign(new Error('No match data for this player'), { status: 404 });
  return { performance: perf };
});

// ---------------- Search ----------------
route('GET', '/v1/search', async ({ q }) => {
  const term = (q.q ?? '').trim();
  if (term.length < 3) return { teams: [], leagues: [], players: [], note: 'Type at least 3 characters' };
  const safe = (pr) => pr.then((r) => r.response, () => []);
  const [teams, leagues, players] = await Promise.all([
    safe(af('/teams', { search: term }, T.search)),
    safe(af('/leagues', { search: term }, T.search)),
    safe(af('/players/profiles', { search: term }, T.search)),
  ]);
  return {
    teams: teams.slice(0, 20).map((t) => ({ id: t.team.id, name: t.team.name, country: t.team.country, national: t.team.national, logo: t.team.logo })),
    leagues: leagues.slice(0, 15).map((l) => ({ id: l.league.id, name: l.league.name, type: l.league.type, logo: l.league.logo, country: l.country.name })),
    players: players.slice(0, 25).map((x) => ({ id: x.player.id, name: x.player.name, age: x.player.age, nationality: x.player.nationality, position: x.player.position, photo: media.player(x.player.id) })),
  };
});

// ---------------- News / broadcast / devices ----------------
route('GET', '/v1/news', async ({ q }) => {
  const parse = (s, w) => (s ? s.split(',').map((n) => ({ name: n.trim(), weight: w })).filter((t) => t.name) : []);
  const topics = [...parse(q.myClub, 5), ...parse(q.teams, 3), ...parse(q.players, 3), ...parse(q.competitions, 2), { name: 'World Cup', weight: 1 }];
  return { articles: await newsFor(topics), classification: 'Speculation labels are keyword-based; open the article to judge.' };
});

route('GET', '/v1/broadcast/rights', async ({ q }) => {
  const { lastReviewed, rights } = loadRights();
  const country = (q.country ?? 'BH').toUpperCase();
  return { country, lastReviewed, rights: rights.filter((r) => r.countries.includes(country)) };
});

const store = new JsonStore();
const engine = new NotificationEngine(store);

route('POST', '/v1/devices', async ({ body }) => {
  store.upsertDevice(body);
  return { ok: true };
});
route('DELETE', '/v1/devices/:token', async ({ p }) => {
  store.removeDevice(p.token);
  return { ok: true };
});

route('GET', '/v1/health', async () => ({
  ok: true, providerConfigured: !!config.apiFootball.key, sportmonks: sportmonksEnabled(), quota, cache: cache.stats,
  engine: { lastRun: engine.lastRun, devices: store.devices().length },
}));

// ---------------- HTTP plumbing ----------------
function send(req, res, status, payload) {
  let body = Buffer.from(JSON.stringify(payload));
  const headers = { 'content-type': 'application/json; charset=utf-8', 'cache-control': status === 200 ? 'private, max-age=10' : 'no-store' };
  if (body.length > 1024 && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '')) {
    body = gzipSync(body);
    headers['content-encoding'] = 'gzip';
  }
  res.writeHead(status, headers).end(body);
}

export const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://local');
  if (config.appKey && url.pathname !== '/v1/health' && req.headers['x-pitchpulse-key'] !== config.appKey) return send(req, res, 401, { error: 'unauthorised' });
  const match = routes.find((r) => r.method === req.method && r.rx.test(url.pathname));
  if (!match) return send(req, res, 404, { error: 'not found' });
  const values = url.pathname.match(match.rx).slice(1).map(decodeURIComponent);
  const p = Object.fromEntries(match.keys.map((k, i) => [k, values[i]]));
  let body = null;
  if (req.method === 'POST') {
    let raw = '';
    for await (const chunk of req) { raw += chunk; if (raw.length > 100_000) return send(req, res, 413, { error: 'too large' }); }
    try { body = JSON.parse(raw); } catch { return send(req, res, 400, { error: 'invalid JSON' }); }
  }
  try {
    send(req, res, 200, await match.handler({ p, q: Object.fromEntries(url.searchParams), body }));
  } catch (e) {
    send(req, res, e.status ?? 500, { error: e.message });
  }
});

if (process.argv[1] && import.meta.url.endsWith(process.argv[1].split('/').pop())) {
  server.listen(config.port, () => console.log(`PitchPulse API on :${config.port}`));
  if (config.apiFootball.key) engine.start();
}
