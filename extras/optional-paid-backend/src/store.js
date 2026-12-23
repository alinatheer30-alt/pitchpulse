// Tiny durable JSON store for device registrations and sent-notification keys.
// Atomic writes (tmp file + rename). Good for one user / a few hundred devices; swap for
// Postgres/SQLite if PitchPulse ever goes public.
import { readFileSync, writeFileSync, renameSync, existsSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { config } from './config.js';

export class JsonStore {
  constructor(file = join(config.dataDir, 'state.json')) {
    this.file = file;
    mkdirSync(config.dataDir, { recursive: true });
    this.state = existsSync(file) ? JSON.parse(readFileSync(file, 'utf8')) : { devices: {}, sent: {} };
    this.state.devices ??= {};
    this.state.sent ??= {};
    this.timer = null;
  }

  save() {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => {
      const tmp = `${this.file}.tmp`;
      writeFileSync(tmp, JSON.stringify(this.state));
      renameSync(tmp, this.file);
    }, 250);
  }

  upsertDevice(device) {
    if (!/^[0-9a-f]{64,200}$/i.test(device.token ?? '')) throw new Error('invalid APNs token');
    this.state.devices[device.token] = {
      token: device.token,
      myClubId: device.myClubId ?? null,
      country: device.country ?? 'BH',
      teams: device.teams ?? {},
      players: device.players ?? {},
      updatedAt: new Date().toISOString(),
    };
    this.save();
  }

  removeDevice(token) {
    delete this.state.devices[token];
    this.save();
  }

  devices() {
    return Object.values(this.state.devices);
  }

  /** Returns true the first time a key is seen; false afterwards (cross-restart de-duplication). */
  markSent(key) {
    if (this.state.sent[key]) return false;
    this.state.sent[key] = Date.now();
    this.save();
    return true;
  }

  pruneSent(maxAgeMs = 3 * 86400_000) {
    const cutoff = Date.now() - maxAgeMs;
    for (const [k, t] of Object.entries(this.state.sent)) if (t < cutoff) delete this.state.sent[k];
    this.save();
  }
}
