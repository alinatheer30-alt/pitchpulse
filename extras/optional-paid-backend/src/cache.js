// In-memory TTL cache with in-flight request de-duplication.
// If 50 phones ask for the same fixture at the same moment, the provider is called once.

export class TTLCache {
  constructor({ maxEntries = 5000, now = () => Date.now() } = {}) {
    this.store = new Map();
    this.inflight = new Map();
    this.maxEntries = maxEntries;
    this.now = now;
    this.stats = { hits: 0, misses: 0, deduped: 0 };
  }

  get(key) {
    const hit = this.store.get(key);
    if (!hit) return undefined;
    if (hit.expires < this.now()) {
      this.store.delete(key);
      return undefined;
    }
    // refresh LRU position
    this.store.delete(key);
    this.store.set(key, hit);
    return hit.value;
  }

  /** Returns the stale value even if expired (used as fallback when a provider fails). */
  getStale(key) {
    return this.store.get(key)?.value;
  }

  set(key, value, ttlSeconds) {
    if (this.store.size >= this.maxEntries) {
      const oldest = this.store.keys().next().value;
      this.store.delete(oldest);
    }
    this.store.set(key, { value, expires: this.now() + ttlSeconds * 1000, storedAt: this.now() });
  }

  async wrap(key, ttlSeconds, loader) {
    const cached = this.get(key);
    if (cached !== undefined) {
      this.stats.hits++;
      return cached;
    }
    if (this.inflight.has(key)) {
      this.stats.deduped++;
      return this.inflight.get(key);
    }
    this.stats.misses++;
    const promise = (async () => {
      try {
        const value = await loader();
        this.set(key, value, ttlSeconds);
        return value;
      } finally {
        this.inflight.delete(key);
      }
    })();
    this.inflight.set(key, promise);
    return promise;
  }

  clear() {
    this.store.clear();
  }
}

export const cache = new TTLCache();
