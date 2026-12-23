// Minimal APNs client: token-based auth (ES256 JWT) over HTTP/2. No third-party packages.
import http2 from 'node:http2';
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { config } from '../config.js';

let jwtCache = { token: null, issuedAt: 0 };
const b64url = (buf) => Buffer.from(buf).toString('base64').replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');

export function apnsConfigured() {
  const a = config.apns;
  return Boolean(a.keyId && a.teamId && a.keyPath);
}

export function makeJWT({ keyId, teamId, keyPem }, nowSec = Math.floor(Date.now() / 1000)) {
  const header = b64url(JSON.stringify({ alg: 'ES256', kid: keyId }));
  const claims = b64url(JSON.stringify({ iss: teamId, iat: nowSec }));
  const input = `${header}.${claims}`;
  const sig = sign('sha256', Buffer.from(input), { key: createPrivateKey(keyPem), dsaEncoding: 'ieee-p1363' });
  return `${input}.${b64url(sig)}`;
}

function bearer() {
  const now = Math.floor(Date.now() / 1000);
  if (!jwtCache.token || now - jwtCache.issuedAt > 50 * 60) {
    jwtCache = {
      token: makeJWT({ keyId: config.apns.keyId, teamId: config.apns.teamId, keyPem: readFileSync(config.apns.keyPath, 'utf8') }, now),
      issuedAt: now,
    };
  }
  return jwtCache.token;
}

let session = null;
function getSession() {
  if (session && !session.closed && !session.destroyed) return session;
  const host = config.apns.production ? 'https://api.push.apple.com' : 'https://api.sandbox.push.apple.com';
  session = http2.connect(host);
  session.on('error', () => (session = null));
  session.on('goaway', () => (session = null));
  return session;
}

/** Sends one alert. Resolves { ok, status, reason }. 410 = token no longer valid (caller removes it). */
export function sendAlert({ token, title, body, threadId, fixtureId, collapseId }) {
  if (!apnsConfigured()) return Promise.resolve({ ok: false, status: 0, reason: 'APNs not configured' });
  const payload = JSON.stringify({
    aps: { alert: { title, body }, sound: 'default', 'thread-id': threadId, 'interruption-level': 'time-sensitive' },
    fixtureId,
  });
  return new Promise((resolve) => {
    const req = getSession().request({
      ':method': 'POST',
      ':path': `/3/device/${token}`,
      authorization: `bearer ${bearer()}`,
      'apns-topic': config.apns.bundleId,
      'apns-push-type': 'alert',
      'apns-priority': '10',
      ...(collapseId ? { 'apns-collapse-id': collapseId.slice(0, 64) } : {}),
    });
    let status = 0, data = '';
    req.on('response', (h) => (status = h[':status']));
    req.on('data', (c) => (data += c));
    req.on('end', () => resolve({ ok: status === 200, status, reason: data ? JSON.parse(data).reason : null }));
    req.on('error', (e) => resolve({ ok: false, status: 0, reason: e.message }));
    req.end(payload);
  });
}
