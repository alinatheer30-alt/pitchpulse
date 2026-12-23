import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mapStatus, normalizeFixture, overlayLive, normalizeLineups, normalizeEvents, buildFormationRows, normalizeOdds } from '../src/normalize.js';
import { selectUpcoming } from '../src/widgets.js';
import { diffSnapshots, eventKey } from '../src/notifications/diff.js';
import { rightsFor, loadRights, broadcastForFixture } from '../src/broadcast.js';
import { parseRSS, classify, rankNews } from '../src/news.js';
import { teamsMatch } from '../src/providers/sportmonks.js';
import { TTLCache } from '../src/cache.js';
import { makeJWT } from '../src/notifications/apns.js';
import { generateKeyPairSync, verify } from 'node:crypto';
import { rawFixture, rawLineups } from './fixtures/samples.js';

// ---------- Status (the Portugal bug) ----------
test('a provider-live match is LIVE even if kickoff is in the future by the device clock', () => {
  const future = Math.floor(Date.now() / 1000) + 3600; // device clock says "not started yet"
  const f = normalizeFixture(rawFixture({ short: '1H', elapsed: 23, timestamp: future }));
  assert.equal(f.status.isLive, true);
  assert.equal(f.status.phase, 'firstHalf');
  assert.equal(f.status.clock, "23'");
});

test('every documented status code maps to the right phase', () => {
  const expect = { NS: 'scheduled', '1H': 'firstHalf', HT: 'halfTime', '2H': 'secondHalf', ET: 'extraTime', P: 'penalties', FT: 'fullTime', AET: 'afterExtraTime', PEN: 'afterPenalties', PST: 'postponed', CANC: 'cancelled', SUSP: 'suspended', ABD: 'abandoned', INT: 'interrupted' };
  for (const [code, phase] of Object.entries(expect)) assert.equal(mapStatus(code).phase, phase, code);
  assert.equal(mapStatus('HT', 45).clock, null, 'no running clock at half-time');
  assert.equal(mapStatus('2H', 90, 4).clock, "90+4'");
  assert.equal(mapStatus('PST').isLive, false);
  assert.equal(mapStatus('SUSP').isLive, true);
});

test('live feed overrides a stale day list', () => {
  const day = [normalizeFixture(rawFixture({ short: 'NS' }))];
  const live = [normalizeFixture(rawFixture({ short: '2H', elapsed: 61, gh: 1, ga: 0 }))];
  const merged = overlayLive(day, live);
  assert.equal(merged[0].status.isLive, true);
  assert.equal(merged[0].goals.home, 1);
});

// ---------- Widgets ("No upcoming matches" bug) ----------
test('widget picks future fixtures that are days away, not just today', () => {
  const now = new Date('2026-12-05T12:00:00Z');
  const sec = (iso) => Math.floor(new Date(iso) / 1000);
  const list = [
    normalizeFixture(rawFixture({ id: 1, short: 'FT', timestamp: sec('2026-12-01T20:00:00Z') })),
    normalizeFixture(rawFixture({ id: 2, short: 'NS', timestamp: sec('2026-12-13T20:00:00Z') })),
    normalizeFixture(rawFixture({ id: 3, short: 'NS', timestamp: sec('2026-12-09T20:00:00Z') })),
    normalizeFixture(rawFixture({ id: 4, short: 'PST', timestamp: sec('2026-12-07T20:00:00Z') })),
  ];
  assert.deepEqual(selectUpcoming(list, now, 3).map((f) => f.id), [3, 2]);
});

test('widget keeps a live match as the "next" match', () => {
  const now = new Date('2026-12-05T20:30:00Z');
  const ko = Math.floor(new Date('2026-12-05T20:00:00Z') / 1000);
  const list = [normalizeFixture(rawFixture({ id: 9, short: '1H', elapsed: 30, timestamp: ko }))];
  assert.equal(selectUpcoming(list, now, 1)[0].id, 9);
});

// ---------- Lineups ----------
test('formation rows follow the provider grid (GK first, ordered by column)', () => {
  const [l] = normalizeLineups(rawLineups);
  assert.equal(l.formation, '4-3-3');
  assert.deepEqual(l.rows.map((r) => r.length), [1, 4, 3, 3]);
  assert.deepEqual(l.rows[1], [5, 4, 3, 2]);
  assert.equal(l.kind, 'confirmed');
});

test('portraits are addressed by player id, never by name', () => {
  const [l] = normalizeLineups(rawLineups);
  const ronaldo = l.startXI.find((p) => p.name === 'Cristiano Ronaldo');
  assert.equal(ronaldo.photo, 'https://media.api-sports.io/football/players/10.png');
});

test('formation rows are withheld if any starter lacks a grid position', () => {
  assert.equal(buildFormationRows([{ id: 1, grid: { row: 1, col: 1 } }, { id: 2, grid: null }]), null);
});

// ---------- Timeline ----------
test('substitution direction is resolved from who is on the pitch, in either field order', () => {
  const ev = (player, assist, minute) => ({ time: { elapsed: minute, extra: null }, team: { id: 27 }, type: 'subst', detail: 'Substitution 1', player, assist });
  const events = normalizeEvents(
    [ev({ id: 10, name: 'Ronaldo' }, { id: 12, name: 'Ramos' }, 70), ev({ id: 13, name: 'Félix' }, { id: 11, name: 'Neto' }, 80)],
    rawLineups,
  );
  assert.equal(events[0].playerOut.name, 'Ronaldo');
  assert.equal(events[0].playerIn.name, 'Ramos');
  assert.equal(events[1].playerOut.name, 'Neto', 'reversed field order still resolves');
  assert.equal(events[1].playerIn.name, 'Félix');
  assert.ok(events.every((e) => e.directionCertain));
});

test('goal kinds and cards are classified', () => {
  const mk = (type, detail, minute) => ({ time: { elapsed: minute, extra: minute === 90 ? 3 : null }, team: { id: 27 }, type, detail, player: { id: 10, name: 'Ronaldo' }, assist: { id: 8, name: 'Bruno' } });
  const e = normalizeEvents([mk('Goal', 'Normal Goal', 10), mk('Goal', 'Penalty', 20), mk('Goal', 'Own Goal', 30), mk('Goal', 'Missed Penalty', 40), mk('Card', 'Yellow Card', 50), mk('Card', 'Red Card', 90), mk('Var', 'Goal cancelled', 60)]);
  assert.deepEqual(e.map((x) => x.kind), ['goal', 'penaltyGoal', 'ownGoal', 'missedPenalty', 'yellowCard', 'var', 'redCard']);
  assert.equal(e[0].assist.name, 'Bruno');
  assert.equal(e[1].assist, null, 'penalties carry no assist');
  assert.equal(e[6].clock, "90+3'");
});

// ---------- Notifications ----------
const device = { token: 'a'.repeat(64), teams: { 27: { goals: true, kickoff: true, fullTime: true, lineups: true } }, players: { 10: { teamId: 27, ratingChanges: true, finalRating: true, goals: true } } };
const snap = (over) => ({ fixture: normalizeFixture(rawFixture(over.f)), events: over.events ?? [], lineups: over.lineups ?? null, players: over.players ?? null });

test('kick-off, goal and rating notifications fire once and only for followers', () => {
  const prev = snap({ f: { short: 'NS' } });
  const goal = { id: 'g', kind: 'goal', minute: 12, extra: null, clock: "12'", teamId: 27, player: { id: 10, name: 'Ronaldo' }, assist: null };
  const curr = snap({ f: { short: '1H', elapsed: 12, gh: 1, ga: 0 }, events: [goal], players: [{ id: 10, name: 'Ronaldo', rating: 7.4 }] });
  const out = diffSnapshots(prev, curr, [device, { token: 'b'.repeat(64), teams: {}, players: {} }]);
  assert.deepEqual(out.map((n) => n.title).sort(), ['GOAL — Portugal', 'Kick-off'].sort());
  assert.ok(out.every((n) => n.token === device.token));

  const later = snap({ f: { short: '1H', elapsed: 30, gh: 1, ga: 0 }, events: [goal], players: [{ id: 10, name: 'Ronaldo', rating: 7.9 }] });
  const out2 = diffSnapshots(curr, later, [device]);
  assert.equal(out2.length, 1, 'same goal is not re-sent');
  assert.match(out2[0].title, /Ronaldo ▲ 7\.9/);

  const tiny = snap({ f: { short: '1H', elapsed: 31, gh: 1, ga: 0 }, events: [goal], players: [{ id: 10, name: 'Ronaldo', rating: 8.0 }] });
  assert.equal(diffSnapshots(later, tiny, [device]).length, 0, 'sub-threshold rating moves are ignored');
});

test('event keys are stable across polls', () => {
  const e = { kind: 'goal', minute: 12, extra: null, teamId: 27, player: { id: 10 } };
  assert.equal(eventKey(1, e), eventKey(1, { ...e, id: 'different-index' }));
});

test('final rating fires at full-time', () => {
  const prev = snap({ f: { short: '2H', elapsed: 90 }, players: [{ id: 10, name: 'Ronaldo', rating: 7.1 }] });
  const curr = snap({ f: { short: 'FT', elapsed: 90 }, players: [{ id: 10, name: 'Ronaldo', rating: 7.3 }] });
  const titles = diffSnapshots(prev, curr, [device]).map((n) => n.title);
  assert.ok(titles.includes('Full-time'));
  assert.ok(titles.includes('Ronaldo: 7.3'));
});

// ---------- Broadcasting ----------
test('rights file rejects unsourced entries and returns Bahrain rights in-window only', () => {
  const { rights } = loadRights();
  assert.ok(rights.every((r) => r.source.startsWith('https://')));
  assert.equal(rightsFor(39, 'BH', new Date('2026-12-05'))[0].broadcaster, 'beIN SPORTS');
  assert.equal(rightsFor(39, 'BH', new Date('2028-08-01')).length, 0, 'expired deal not shown');
  assert.equal(rightsFor(2, 'BH', new Date('2027-09-01')).length, 0, 'UEFA deal ends 2026/27');
  assert.equal(rightsFor(135, 'BH').length, 0, 'unverified competitions return nothing');
});

test('rights are never presented as a confirmed match broadcast', async () => {
  const f = normalizeFixture(rawFixture({ leagueId: 39, timestamp: Math.floor(new Date('2026-12-06T15:00:00Z') / 1000) }));
  const none = await broadcastForFixture(f, 'BH', { stationsLoader: async () => ({ matched: true, stations: [] }) });
  assert.equal(none.summary, 'rightsOnly');
  assert.match(none.disclaimer, /not been confirmed/);
  const yes = await broadcastForFixture(f, 'BH', { stationsLoader: async () => ({ matched: true, stations: [{ name: 'beIN SPORTS 1', country: 'Bahrain' }, { name: 'Sky Sports', country: 'United Kingdom' }] }) });
  assert.equal(yes.summary, 'confirmed');
  assert.deepEqual(yes.confirmed.stations.map((s) => s.name), ['beIN SPORTS 1']);
});

test('team name matching across providers', () => {
  assert.ok(teamsMatch('FC Barcelona', 'Barcelona'));
  assert.ok(teamsMatch('Atlético Madrid', 'Atletico Madrid'));
  assert.ok(!teamsMatch('Real Madrid', 'Real Sociedad'));
});

// ---------- Odds ----------
test('odds keep bookmaker, market and update time; unknown markets dropped', () => {
  const o = normalizeOdds([{ update: '2026-12-05T10:00:00+00:00', bookmakers: [{ id: 8, name: 'Bet365', bets: [{ name: 'Match Winner', values: [{ value: 'Home', odd: '1.80' }, { value: 'Draw', odd: '3.60' }, { value: 'Away', odd: '4.50' }] }, { name: 'Weird Market', values: [] }] }] }]);
  assert.equal(o.updatedAt, '2026-12-05T10:00:00+00:00');
  assert.equal(o.bookmakers[0].markets.length, 1);
  assert.equal(o.bookmakers[0].markets[0].outcomes[0].price, 1.8);
  assert.equal(normalizeOdds([]), null, 'no odds -> null, never invented');
});

// ---------- News ----------
test('RSS parsing and speculation labelling', () => {
  const xml = `<rss><channel><item><title><![CDATA[Barcelona linked with move for striker]]></title><link>https://example.com/a</link><description>Talks reportedly ongoing</description><pubDate>Sat, 05 Dec 2026 10:00:00 GMT</pubDate><media:thumbnail url="https://img/x.jpg"/></item><item><title>Barcelona confirm signing of new keeper</title><link>https://example.com/b</link></item></channel></rss>`;
  const items = parseRSS(xml, 'Test');
  assert.equal(items.length, 2);
  assert.equal(items[0].kind, 'speculation');
  assert.equal(items[1].kind, 'report');
  assert.equal(items[0].image, 'https://img/x.jpg');
  assert.equal(classify('Will Arsenal sign him?'), 'report');
  const ranked = rankNews([{ headline: 'Real Madrid win', summary: '', publishedAt: '2026-12-05' }, ...items], [{ name: 'Barcelona', weight: 5 }]);
  assert.equal(ranked[0].matchedTopics[0], 'Barcelona');
});

// ---------- Cache ----------
test('cache de-duplicates concurrent loads and expires', async () => {
  let t = 0, calls = 0;
  const c = new TTLCache({ now: () => t });
  const loader = async () => { calls++; await new Promise((r) => setTimeout(r, 5)); return 42; };
  const [a, b] = await Promise.all([c.wrap('k', 10, loader), c.wrap('k', 10, loader)]);
  assert.equal(a + b, 84);
  assert.equal(calls, 1);
  t = 11_000;
  await c.wrap('k', 10, loader);
  assert.equal(calls, 2);
});

// ---------- APNs ----------
test('APNs JWT is a valid ES256 signature', () => {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const jwt = makeJWT({ keyId: 'ABC123', teamId: 'TEAM', keyPem: privateKey.export({ type: 'pkcs8', format: 'pem' }) }, 1000);
  const [h, c, s] = jwt.split('.');
  const ok = verify('sha256', Buffer.from(`${h}.${c}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url'));
  assert.ok(ok);
  assert.deepEqual(JSON.parse(Buffer.from(h, 'base64url')), { alg: 'ES256', kid: 'ABC123' });
});
