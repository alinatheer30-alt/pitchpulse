// End-to-end through the HTTP layer against a local fake of the API-Football endpoints.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { rawFixture, rawLineups } from './fixtures/samples.js';

let fake, app, base, calls = [];
const sec = (iso) => Math.floor(new Date(iso) / 1000);

before(async () => {
  fake = http.createServer((req, res) => {
    const u = new URL(req.url, 'http://x');
    calls.push(u.pathname + u.search);
    const q = Object.fromEntries(u.searchParams);
    let response = [];
    if (u.pathname === '/fixtures' && q.live) response = [rawFixture({ id: 1001, short: '2H', elapsed: 67, gh: 2, ga: 0 })];
    else if (u.pathname === '/fixtures' && q.date) response = [rawFixture({ id: 1001, short: 'NS' }), rawFixture({ id: 1002, short: 'FT', homeName: 'Spain', homeId: 9 })];
    else if (u.pathname === '/fixtures' && q.id) response = [{ ...rawFixture({ id: Number(q.id), short: '2H', elapsed: 67 }), events: [], lineups: rawLineups, statistics: [], players: [] }];
    else if (u.pathname === '/fixtures' && q.team && q.next) response = [rawFixture({ id: 2001, short: 'NS', homeId: 529, homeName: 'Barcelona', timestamp: sec('2027-01-10T20:00:00Z') })];
    res.writeHead(200, { 'content-type': 'application/json', 'x-ratelimit-requests-remaining': '7400', 'x-ratelimit-requests-limit': '7500' });
    res.end(JSON.stringify({ errors: [], response }));
  }).listen(0);
  process.env.API_FOOTBALL_KEY = 'test';
  process.env.API_FOOTBALL_BASE = `http://127.0.0.1:${fake.address().port}`;
  process.env.DATA_DIR = mkdtempSync(`${tmpdir()}/pp-`);
  const { server } = await import('../src/server.js');
  app = server.listen(0);
  base = `http://127.0.0.1:${app.address().port}`;
});
after(() => { fake.close(); app.close(); });

const get = async (p) => (await fetch(base + p)).json();

test('today list shows the Portugal match as LIVE via live overlay', async () => {
  const today = new Date().toISOString().slice(0, 10);
  const body = await get(`/v1/fixtures?date=${today}&tz=Asia/Bahrain`);
  const portugal = body.fixtures.find((f) => f.id === 1001);
  assert.equal(portugal.status.isLive, true);
  assert.equal(portugal.status.clock, "67'");
  assert.ok(calls.some((c) => c.includes('timezone=Asia%2FBahrain')));
});

test('match centre returns lineups with formation rows', async () => {
  const body = await get('/v1/fixtures/1001');
  assert.equal(body.lineups[0].formation, '4-3-3');
  assert.equal(body.lineups[0].rows.length, 4);
});

test('team widget feed returns the next real fixture weeks ahead', async () => {
  const body = await get('/v1/teams/529/upcoming?count=1');
  assert.equal(body.fixtures[0].id, 2001);
  assert.ok(calls.some((c) => c.includes('team=529') && c.includes('next=')));
});

test('health reports provider quota from response headers', async () => {
  const h = await get('/v1/health');
  assert.equal(h.quota.remainingToday, 7400);
});
