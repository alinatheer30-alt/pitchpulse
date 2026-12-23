// Central configuration. Every secret comes from the environment; nothing is hard-coded.
const env = process.env;

export const config = {
  port: Number(env.PORT ?? 8080),
  // Shared secret the iOS app sends as `x-pitchpulse-key` so the gateway is not an open proxy.
  appKey: env.PITCHPULSE_APP_KEY ?? '',

  apiFootball: {
    key: env.API_FOOTBALL_KEY ?? '',
    baseURL: env.API_FOOTBALL_BASE ?? 'https://v3.football.api-sports.io',
  },
  // Optional: confirmed per-fixture TV stations + text commentary.
  sportmonks: {
    token: env.SPORTMONKS_TOKEN ?? '',
    baseURL: 'https://api.sportmonks.com/v3/football',
  },
  // Optional: The Guardian Open Platform (free developer key) for news search.
  guardianKey: env.GUARDIAN_API_KEY ?? '',

  apns: {
    keyId: env.APNS_KEY_ID ?? '',
    teamId: env.APNS_TEAM_ID ?? '',
    keyPath: env.APNS_KEY_PATH ?? '',
    bundleId: env.APNS_BUNDLE_ID ?? 'com.pitchpulse.app',
    production: env.APNS_PRODUCTION === 'true',
  },

  dataDir: env.DATA_DIR ?? new URL('../data/', import.meta.url).pathname,

  // Cache lifetimes (seconds). Live data is short, reference data is long.
  ttl: {
    live: 15,
    fixturesToday: 60,
    fixturesOtherDay: 600,
    fixtureDetail: 20,
    fixtureDetailFinished: 3600,
    lineups: 60,
    standings: 900,
    players: 21600,
    teams: 86400,
    leagues: 86400,
    odds: 300,
    liveOdds: 20,
    news: 900,
    weather: 1800,
    search: 3600,
  },

  // Notification engine polling interval while any followed match is live.
  pollSeconds: Number(env.POLL_SECONDS ?? 20),
  // Minimum rating movement that triggers a "rating changed" push (avoids spam).
  ratingDelta: Number(env.RATING_DELTA ?? 0.3),
};

export function currentSeasonFor(date = new Date()) {
  // European seasons start mid-year; API-Football labels a season by its starting year.
  return date.getUTCMonth() >= 6 ? date.getUTCFullYear() : date.getUTCFullYear() - 1;
}
