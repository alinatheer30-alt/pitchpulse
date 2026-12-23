// Live notification engine.
// Quota-aware: it looks at today's schedule (cached 15 min) and only polls a match while it is in
// its window (90 min before kick-off → finished). Each poll is ONE call (`fixtures?id=`), which
// returns status, events, line-ups and player ratings together.
import { af } from '../providers/apiFootball.js';
import { normalizeFixture, normalizeEvents, normalizeLineups, normalizeMatchPlayers } from '../normalize.js';
import { diffSnapshots } from './diff.js';
import { sendAlert } from './apns.js';
import { config } from '../config.js';

export class NotificationEngine {
  constructor(store, { send = sendAlert, log = console, fetcher = af } = {}) {
    this.store = store;
    this.send = send;
    this.log = log;
    this.af = fetcher;
    this.snapshots = new Map(); // fixtureId -> snapshot
    this.done = new Set(); // finished fixtures already handled
    this.timer = null;
    this.lastRun = null;
  }

  watchedTeams() {
    const ids = new Set();
    for (const d of this.store.devices()) {
      Object.keys(d.teams ?? {}).forEach((id) => ids.add(Number(id)));
      if (d.myClubId) ids.add(Number(d.myClubId));
      for (const p of Object.values(d.players ?? {})) if (p.teamId) ids.add(Number(p.teamId));
    }
    return ids;
  }

  start() {
    const loop = async () => {
      try { await this.tick(); } catch (e) { this.log.error('[engine]', e.message); }
      this.timer = setTimeout(loop, config.pollSeconds * 1000);
    };
    loop();
    setInterval(() => this.store.pruneSent(), 6 * 3600_000).unref();
  }

  /** Fixtures of watched teams whose notification window is open right now. */
  async inWindow(now) {
    const teams = this.watchedTeams();
    if (!teams.size) return [];
    const day = (offset) => new Date(now.getTime() + offset * 86400_000).toISOString().slice(0, 10);
    const lists = await Promise.all([day(-1), day(0)].map((date) => this.af('/fixtures', { date }, 900).then((r) => r.response, () => [])));
    const t = now.getTime();
    return lists.flat().map(normalizeFixture).filter((f) => {
      if (!(teams.has(f.home.id) || teams.has(f.away.id))) return false;
      if (this.done.has(f.id)) return false;
      const ko = f.timestamp * 1000;
      if (this.snapshots.has(f.id)) return true; // keep following until we see it finish
      return t >= ko - 90 * 60_000 && t <= ko + 4 * 3600_000 && !f.status.isFinished && !['postponed', 'cancelled'].includes(f.status.phase);
    });
  }

  async tick(now = new Date()) {
    this.lastRun = now.toISOString();
    const devices = this.store.devices();
    if (!devices.length) return;

    for (const scheduled of await this.inWindow(now)) {
      const prev = this.snapshots.get(scheduled.id);
      const res = await this.af('/fixtures', { id: scheduled.id }, 10).catch(() => null);
      const raw = res?.response?.[0];
      if (!raw) continue;
      const fixture = normalizeFixture(raw);
      const rawLineups = raw.lineups ?? [];
      const curr = {
        fixture,
        lineups: rawLineups.length ? normalizeLineups(rawLineups, raw.players ?? []) : null,
        events: normalizeEvents(raw.events ?? [], rawLineups),
        players: (raw.players ?? []).length ? normalizeMatchPlayers(raw.players) : null,
      };

      // First sighting of a match that is already live (e.g. after a server restart): record only,
      // so past events are not re-sent. The persistent dedupe store is a second safety net.
      if (prev || !fixture.status.isLive) {
        const alerts = diffSnapshots(prev, curr, devices, { ratingDelta: config.ratingDelta });
        for (const a of alerts) {
          if (!this.store.markSent(a.dedupeKey)) continue;
          const r = await this.send({ ...a, collapseId: a.dedupeKey });
          if (r.status === 410 || r.reason === 'BadDeviceToken') this.store.removeDevice(a.token);
        }
      }

      if (fixture.status.isFinished || ['postponed', 'cancelled', 'abandoned'].includes(fixture.status.phase)) {
        this.snapshots.delete(fixture.id);
        this.done.add(fixture.id);
      } else {
        this.snapshots.set(fixture.id, curr);
      }
    }
  }
}
