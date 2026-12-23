// Broadcasting has two clearly separated layers:
//  1. Competition rights  — who holds the rights to a competition in a country (curated, sourced).
//  2. Confirmed broadcast — a specific channel confirmed for a specific match (per-fixture feed).
// The app never presents layer 1 as if it were layer 2.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { config } from './config.js';
import { confirmedStations, sportmonksEnabled } from './providers/sportmonks.js';

// Sportmonks reports countries by its own numeric ID; this maps the ones we care about to ISO codes.
// Extend as needed (GET /v3/core/countries returns the full list with iso2 codes).
export const SPORTMONKS_COUNTRY_ISO = new Map();

export function loadRights(path = join(config.dataDir, 'broadcast-rights.json')) {
  const json = JSON.parse(readFileSync(path, 'utf8'));
  const valid = [];
  for (const r of json.rights ?? []) {
    if (!r.source || !/^https?:\/\//.test(r.source)) {
      console.warn(`[broadcast] rejected unsourced rights entry for ${r.competition}`);
      continue;
    }
    valid.push(r);
  }
  return { lastReviewed: json.lastReviewed, rights: valid };
}

let RIGHTS = null;
const rights = () => (RIGHTS ??= loadRights());

export function rightsFor(leagueId, country, date = new Date(), table = rights().rights) {
  const day = date.toISOString().slice(0, 10);
  return table
    .filter((r) => r.leagueId === leagueId && r.countries.includes(country))
    .filter((r) => r.validFrom <= day && day <= r.validUntil)
    .map(({ broadcaster, streaming, exclusive, languages, validUntil, notes, source, competition }) => ({
      competition, broadcaster, streaming, exclusive, languages, validUntil, notes, source,
    }));
}

/** Combines both layers for one match + viewing country. */
export async function broadcastForFixture(fixture, country, { stationsLoader = confirmedStations } = {}) {
  const competitionRights = rightsFor(fixture.league.id, country, new Date(fixture.kickoff));

  let confirmed = { source: null, checked: false, stations: [] };
  if (sportmonksEnabled() || stationsLoader !== confirmedStations) {
    try {
      const res = await stationsLoader(fixture);
      const forCountry = res.stations.filter((s) => {
        const iso = s.countryId != null ? SPORTMONKS_COUNTRY_ISO.get(s.countryId) : null;
        return iso === country || (s.country && countryNameMatches(s.country, country));
      });
      confirmed = { source: 'sportmonks', checked: res.matched, stations: forCountry };
    } catch (e) {
      confirmed = { source: 'sportmonks', checked: false, error: 'unavailable', stations: [] };
    }
  }

  let summary;
  if (confirmed.stations.length) summary = 'confirmed';
  else if (competitionRights.length) summary = 'rightsOnly';
  else summary = 'unknown';

  return {
    country,
    summary, // 'confirmed' | 'rightsOnly' | 'unknown'
    confirmed,
    competitionRights,
    disclaimer:
      summary === 'rightsOnly'
        ? 'Competition rights holder shown. This specific match has not been confirmed on a channel.'
        : summary === 'unknown'
          ? 'No verified broadcast information for this match in your country.'
          : null,
  };
}

const COUNTRY_NAMES = {
  BH: ['bahrain'], SA: ['saudi arabia'], AE: ['united arab emirates', 'uae'], QA: ['qatar'],
  KW: ['kuwait'], OM: ['oman'], GB: ['united kingdom', 'england', 'uk'], US: ['united states', 'usa'],
  ES: ['spain'], DE: ['germany'], FR: ['france'], IT: ['italy'], PT: ['portugal'],
};
function countryNameMatches(name, iso) {
  return (COUNTRY_NAMES[iso] ?? []).includes(name.toLowerCase());
}
