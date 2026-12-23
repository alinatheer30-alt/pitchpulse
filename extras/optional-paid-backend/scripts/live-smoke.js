// Real-data checks. Run against a running gateway with a real API key:
//   API_FOOTBALL_KEY=... npm start   (in one terminal)
//   BASE=http://localhost:8080 npm run smoke
// Prints PASS / FAIL / SKIP per check. Nothing here uses mock data.
const BASE = process.env.BASE ?? 'http://localhost:8080';
const KEY = process.env.PITCHPULSE_APP_KEY;
const get = async (p) => {
  const r = await fetch(BASE + p, { headers: KEY ? { 'x-pitchpulse-key': KEY } : {} });
  if (!r.ok) throw new Error(`${p} -> HTTP ${r.status} ${await r.text()}`);
  return r.json();
};
const results = [];
const check = async (name, fn) => {
  try { const note = await fn(); results.push(['PASS', name, note ?? '']); }
  catch (e) { results.push([e.skip ? 'SKIP' : 'FAIL', name, e.message]); }
};
const skip = (m) => Object.assign(new Error(m), { skip: true });
const fmt = (f) => `${f.home.name} v ${f.away.name} · ${f.league.name} · ${f.kickoff} · ${f.status.label}`;

await check('Gateway health + provider key', async () => {
  const h = await get('/v1/health');
  if (!h.providerConfigured) throw new Error('API_FOOTBALL_KEY missing');
  return `quota remaining ${h.quota.remainingToday ?? '?'}`;
});

await check('Live matches are flagged LIVE by provider status', async () => {
  const { fixtures } = await get('/v1/live');
  if (!fixtures.length) throw skip('no matches live right now — re-run during a match window');
  const wrong = fixtures.filter((f) => !f.status.isLive);
  if (wrong.length) throw new Error(`${wrong.length} live-feed fixtures not marked live`);
  const pt = fixtures.find((f) => [f.home.name, f.away.name].includes('Portugal'));
  return `${fixtures.length} live${pt ? `; Portugal live: ${fmt(pt)}` : ''}`;
});

await check("Barcelona widget shows Barcelona's next actual fixture", async () => {
  const { fixtures } = await get('/v1/teams/529/upcoming?count=1');
  if (!fixtures.length) throw new Error('no upcoming fixture returned');
  const f = fixtures[0];
  if (![f.home.id, f.away.id].includes(529)) throw new Error('fixture does not involve Barcelona');
  return fmt(f);
});

await check('League widget (LaLiga) shows future fixtures', async () => {
  const { fixtures } = await get('/v1/leagues/140/upcoming?count=5');
  if (!fixtures.length) throw new Error('none returned');
  if (fixtures.some((f) => f.league.id !== 140)) throw new Error('foreign league fixture in list');
  return fixtures.map(fmt).join(' | ');
});

await check('National team (Portugal) upcoming internationals', async () => {
  const { fixtures } = await get('/v1/teams/27/upcoming?count=3');
  if (!fixtures.length) throw skip('provider lists no scheduled Portugal fixture yet');
  return fixtures.map(fmt).join(' | ');
});

await check('Lineup portraits resolve and players open correct profile', async () => {
  const today = new Date().toISOString().slice(0, 10);
  const { fixtures } = await get(`/v1/fixtures?date=${today}`);
  const candidate = fixtures.find((f) => f.status.isLive || f.status.isFinished);
  if (!candidate) throw skip('no started match today');
  const mc = await get(`/v1/fixtures/${candidate.id}`);
  if (!mc.lineups.length) throw skip(`no lineups for ${fmt(candidate)}`);
  const sample = mc.lineups[0].startXI.slice(0, 3);
  for (const p of sample) {
    const img = await fetch(p.photo, { method: 'HEAD' });
    if (!img.ok) throw new Error(`photo ${p.photo} HTTP ${img.status}`);
    const prof = await get(`/v1/players/${p.id}`);
    if (prof.player.id !== p.id) throw new Error(`profile mismatch for ${p.name}`);
  }
  return `${sample.map((p) => p.name).join(', ')} (${fmt(candidate)})`;
});

await check('Player search finds retired players', async () => {
  const r = await get('/v1/search?q=zidane');
  if (!r.players.length) throw new Error('no players');
  return r.players.slice(0, 3).map((p) => p.name).join(', ');
});

await check('Bahrain broadcast rights for Premier League', async () => {
  const r = await get('/v1/broadcast/rights?country=BH');
  const pl = r.rights.find((x) => x.leagueId === 39);
  if (!pl) throw new Error('missing');
  return `${pl.broadcaster} until ${pl.validUntil}`;
});

for (const [s, n, note] of results) console.log(`${s.padEnd(4)}  ${n}${note ? `\n      ${note}` : ''}`);
process.exitCode = results.some(([s]) => s === 'FAIL') ? 1 : 0;
