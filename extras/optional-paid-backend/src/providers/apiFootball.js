import { config } from '../config.js';
import { cache } from '../cache.js';

export class ProviderError extends Error {
  constructor(message, { status = 502, provider = 'api-football' } = {}) {
    super(message);
    this.status = status;
    this.provider = provider;
  }
}

export const quota = { remainingToday: null, limitToday: null, checkedAt: null };

/**
 * GET an API-Football endpoint through the shared cache. Responses are de-duplicated and cached
 * per (path, params). If the provider fails and we hold a stale copy, the stale copy is returned
 * flagged `stale: true` so the app can label it instead of pretending it is fresh.
 */
export async function af(path, params = {}, ttl = 60, { fetchImpl = fetch } = {}) {
  if (!config.apiFootball.key) throw new ProviderError('API_FOOTBALL_KEY is not configured', { status: 503 });
  const qs = new URLSearchParams(Object.entries(params).filter(([, v]) => v !== undefined && v !== null && v !== ''));
  const key = `af:${path}?${qs}`;
  try {
    return await cache.wrap(key, ttl, async () => {
      const res = await fetchImpl(`${config.apiFootball.baseURL}${path}?${qs}`, {
        headers: { 'x-apisports-key': config.apiFootball.key },
        signal: AbortSignal.timeout(10_000),
      });
      quota.remainingToday = Number(res.headers.get('x-ratelimit-requests-remaining')) || quota.remainingToday;
      quota.limitToday = Number(res.headers.get('x-ratelimit-requests-limit')) || quota.limitToday;
      quota.checkedAt = new Date().toISOString();
      if (!res.ok) throw new ProviderError(`API-Football HTTP ${res.status}`, { status: res.status === 429 ? 429 : 502 });
      const body = await res.json();
      const errors = body.errors && (Array.isArray(body.errors) ? body.errors : Object.values(body.errors));
      if (errors && errors.length) throw new ProviderError(`API-Football: ${errors.join('; ')}`);
      return { response: body.response ?? [], paging: body.paging ?? null, fetchedAt: new Date().toISOString() };
    });
  } catch (err) {
    const stale = cache.getStale(key);
    if (stale) return { ...stale, stale: true };
    throw err;
  }
}

/** Fetches every page of a paginated endpoint (players search, squads), capped for safety. */
export async function afAllPages(path, params, ttl, maxPages = 5) {
  const first = await af(path, { ...params, page: 1 }, ttl);
  const total = Math.min(first.paging?.total ?? 1, maxPages);
  const rest = await Promise.all(
    Array.from({ length: total - 1 }, (_, i) => af(path, { ...params, page: i + 2 }, ttl)),
  );
  return [first, ...rest].flatMap((p) => p.response);
}
