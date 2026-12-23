import { test } from 'node:test';
import assert from 'node:assert/strict';
import { NotificationEngine } from '../src/notifications/engine.js';
import { rawFixture, rawLineups } from './fixtures/samples.js';

class MemStore {
  constructor(devices) { this.d = devices; this.sent = new Set(); }
  devices() { return this.d; }
  markSent(k) { if (this.sent.has(k)) return false; this.sent.add(k); return true; }
  removeDevice() {}
  pruneSent() {}
}

const KO = Date.parse('2026-12-05T19:00:00Z');
const device = { token: 'c'.repeat(64), teams: { 27: { kickoff: true, lineups: true, goals: true, fullTime: true } }, players: { 10: { teamId: 27, ratingChanges: true, finalRating: true } } };

function scenario() {
  let state = { short: 'NS', gh: null, ga: null, elapsed: null, lineups: [], events: [], rating: null };
  const calls = [];
  const fetcher = async (path, params) => {
    calls.push(`${path}?${new URLSearchParams(params)}`);
    const base = rawFixture({ id: 1001, short: state.short, gh: state.gh, ga: state.ga, elapsed: state.elapsed, timestamp: KO / 1000 });
    if (params.date) return { response: [base] };
    if (params.id) return { response: [{ ...base, lineups: state.lineups, events: state.events, players: state.rating == null ? [] : [{ team: { id: 27 }, players: [{ player: { id: 10, name: 'Cristiano Ronaldo' }, statistics: [{ games: { rating: String(state.rating), minutes: 30 }, goals: {} }] }] }] }] };
    return { response: [] };
  };
  return { set: (s) => (state = { ...state, ...s }), calls, fetcher };
}

test('engine stays idle outside the match window (quota)', async () => {
  const sc = scenario();
  const sent = [];
  const e = new NotificationEngine(new MemStore([device]), { fetcher: sc.fetcher, send: async (a) => (sent.push(a), { status: 200 }) });
  await e.tick(new Date(KO - 5 * 3600_000));
  assert.ok(!sc.calls.some((c) => c.includes('id=')), 'no per-match polling 5h before kick-off');
  assert.equal(sent.length, 0);
});

test('engine sends line-ups, kick-off, goal, rating and FT exactly once', async () => {
  const sc = scenario();
  const sent = [];
  const e = new NotificationEngine(new MemStore([device]), { fetcher: sc.fetcher, send: async (a) => (sent.push(a.title), { status: 200 }) });

  await e.tick(new Date(KO - 80 * 60_000)); // in window, no line-ups yet
  sc.set({ lineups: rawLineups });
  await e.tick(new Date(KO - 60 * 60_000));
  sc.set({ short: '1H', elapsed: 1 });
  await e.tick(new Date(KO + 60_000));
  sc.set({ elapsed: 23, gh: 1, ga: 0, rating: 7.0, events: [{ time: { elapsed: 23, extra: null }, team: { id: 27 }, type: 'Goal', detail: 'Normal Goal', player: { id: 10, name: 'Cristiano Ronaldo' }, assist: {} }] });
  await e.tick(new Date(KO + 23 * 60_000));
  await e.tick(new Date(KO + 24 * 60_000)); // nothing new
  sc.set({ elapsed: 40, rating: 7.6 });
  await e.tick(new Date(KO + 40 * 60_000));
  sc.set({ short: 'FT', elapsed: 90, rating: 7.8 });
  await e.tick(new Date(KO + 115 * 60_000));
  await e.tick(new Date(KO + 116 * 60_000)); // finished: engine stops polling this match

  assert.deepEqual(sent, [
    'Portugal line-up',
    'Kick-off',
    'GOAL — Portugal',
    'Cristiano Ronaldo ▲ 7.6',
    'Full-time',
    'Cristiano Ronaldo: 7.8',
  ]);
  const idCallsAfterFT = sc.calls.slice(-2).filter((c) => c.includes('id='));
  assert.equal(idCallsAfterFT.length, 0, 'stops polling after full-time');
});
