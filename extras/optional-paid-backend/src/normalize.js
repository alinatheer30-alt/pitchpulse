// Converts raw provider payloads into PitchPulse's unified model.
// Canonical IDs are API-Football IDs (prefix-free integers). Other providers are mapped onto them.

// ---------- Match status ----------
// Status comes ONLY from the provider's status code. We never infer "live" from the device clock.
// (The old app showed a live Portugal match as "upcoming" because it compared kickoff time to now.)
const STATUS = {
  TBD: { phase: 'scheduled', label: 'Time TBC', live: false, finished: false },
  NS: { phase: 'scheduled', label: 'Upcoming', live: false, finished: false },
  '1H': { phase: 'firstHalf', label: '1st Half', live: true, finished: false },
  HT: { phase: 'halfTime', label: 'Half-time', live: true, finished: false },
  '2H': { phase: 'secondHalf', label: '2nd Half', live: true, finished: false },
  ET: { phase: 'extraTime', label: 'Extra time', live: true, finished: false },
  BT: { phase: 'extraTimeBreak', label: 'ET break', live: true, finished: false },
  P: { phase: 'penalties', label: 'Penalties', live: true, finished: false },
  SUSP: { phase: 'suspended', label: 'Suspended', live: true, finished: false },
  INT: { phase: 'interrupted', label: 'Interrupted', live: true, finished: false },
  LIVE: { phase: 'live', label: 'Live', live: true, finished: false },
  FT: { phase: 'fullTime', label: 'Full-time', live: false, finished: true },
  AET: { phase: 'afterExtraTime', label: 'After extra time', live: false, finished: true },
  PEN: { phase: 'afterPenalties', label: 'After penalties', live: false, finished: true },
  PST: { phase: 'postponed', label: 'Postponed', live: false, finished: false },
  CANC: { phase: 'cancelled', label: 'Cancelled', live: false, finished: false },
  ABD: { phase: 'abandoned', label: 'Abandoned', live: false, finished: false },
  AWD: { phase: 'awarded', label: 'Awarded', live: false, finished: true },
  WO: { phase: 'walkover', label: 'Walkover', live: false, finished: true },
};

export function mapStatus(short, elapsed = null, extra = null) {
  const s = STATUS[short] ?? { phase: 'unknown', label: short ?? 'Unknown', live: false, finished: false };
  let clock = null;
  if (s.live && elapsed != null && !['HT', 'BT', 'P', 'SUSP', 'INT'].includes(short)) {
    clock = extra ? `${elapsed}+${extra}'` : `${elapsed}'`;
  }
  return {
    code: short ?? 'UNK',
    phase: s.phase,
    label: s.label,
    isLive: s.live,
    isFinished: s.finished,
    elapsed: elapsed ?? null,
    extra: extra ?? null,
    clock,
  };
}

// ---------- Images ----------
// Images are addressed by provider ID, never by name, so a portrait can't belong to the wrong player.
export const media = {
  player: (id) => (id ? `https://media.api-sports.io/football/players/${id}.png` : null),
  team: (id) => (id ? `https://media.api-sports.io/football/teams/${id}.png` : null),
  league: (id) => (id ? `https://media.api-sports.io/football/leagues/${id}.png` : null),
  coach: (id) => (id ? `https://media.api-sports.io/football/coachs/${id}.png` : null),
  venue: (id) => (id ? `https://media.api-sports.io/football/venues/${id}.png` : null),
};

// API-Football serves a generic silhouette for players with no photo. It is a known
// placeholder, so the app shows initials instead (decided client-side by image hash/size).

// ---------- Fixtures ----------
export function normalizeTeamRef(t, winner) {
  if (!t) return null;
  return { id: t.id, name: t.name, logo: t.logo ?? media.team(t.id), winner: winner ?? t.winner ?? null };
}

export function normalizeFixture(raw) {
  const f = raw.fixture;
  return {
    id: f.id,
    kickoff: new Date(f.timestamp * 1000).toISOString(),
    timestamp: f.timestamp,
    status: mapStatus(f.status?.short, f.status?.elapsed, f.status?.extra),
    referee: f.referee ?? null,
    venue: f.venue ? { id: f.venue.id ?? null, name: f.venue.name ?? null, city: f.venue.city ?? null } : null,
    league: {
      id: raw.league.id,
      name: raw.league.name,
      country: raw.league.country,
      logo: raw.league.logo ?? media.league(raw.league.id),
      flag: raw.league.flag ?? null,
      season: raw.league.season,
      round: raw.league.round ?? null,
    },
    home: normalizeTeamRef(raw.teams.home),
    away: normalizeTeamRef(raw.teams.away),
    goals: { home: raw.goals?.home ?? null, away: raw.goals?.away ?? null },
    score: {
      halftime: raw.score?.halftime ?? null,
      fulltime: raw.score?.fulltime ?? null,
      extratime: raw.score?.extratime ?? null,
      penalty: raw.score?.penalty ?? null,
    },
  };
}

/**
 * Overlay the live feed (short cache) on top of a day list (longer cache) so a match that has
 * kicked off is shown as live even if the day list was cached a minute ago.
 */
export function overlayLive(fixtures, liveFixtures) {
  const liveById = new Map(liveFixtures.map((f) => [f.id, f]));
  return fixtures.map((f) => liveById.get(f.id) ?? f);
}

// ---------- Lineups ----------
export function normalizeLineups(rawLineups, rawPlayerStats = []) {
  const ratingById = new Map();
  for (const team of rawPlayerStats) {
    for (const p of team.players ?? []) {
      const g = p.statistics?.[0]?.games ?? {};
      ratingById.set(p.player.id, {
        rating: g.rating ? Number(g.rating) : null,
        minutes: g.minutes ?? null,
        captain: !!g.captain,
      });
    }
  }

  return rawLineups.map((l) => {
    const mapPlayer = ({ player }) => {
      const [row, col] = (player.grid ?? '').split(':').map(Number);
      const stat = ratingById.get(player.id) ?? {};
      return {
        id: player.id,
        name: player.name,
        number: player.number ?? null,
        position: player.pos ?? null,
        grid: Number.isFinite(row) && Number.isFinite(col) ? { row, col } : null,
        photo: media.player(player.id),
        rating: stat.rating ?? null,
        minutes: stat.minutes ?? null,
        captain: stat.captain ?? false,
      };
    };
    const startXI = (l.startXI ?? []).map(mapPlayer);
    return {
      kind: 'confirmed', // API-Football only returns lineups once the club has published them.
      team: normalizeTeamRef(l.team),
      colors: l.team?.colors ?? null,
      formation: l.formation ?? null,
      coach: l.coach ? { id: l.coach.id, name: l.coach.name, photo: l.coach.photo ?? media.coach(l.coach.id) } : null,
      startXI,
      rows: buildFormationRows(startXI),
      substitutes: (l.substitutes ?? []).map(mapPlayer),
    };
  });
}

/** Groups starters into pitch rows (GK first) ordered by column, for drawing the formation. */
export function buildFormationRows(startXI) {
  const withGrid = startXI.filter((p) => p.grid);
  if (withGrid.length !== startXI.length || startXI.length === 0) return null; // can't draw reliably
  const rows = new Map();
  for (const p of withGrid) {
    if (!rows.has(p.grid.row)) rows.set(p.grid.row, []);
    rows.get(p.grid.row).push(p);
  }
  return [...rows.keys()]
    .sort((a, b) => a - b)
    .map((r) => rows.get(r).sort((a, b) => a.grid.col - b.grid.col).map((p) => p.id));
}

// ---------- Events / timeline ----------
/**
 * Substitution direction is resolved from who is actually on the pitch (lineups + earlier subs),
 * rather than trusting which field the provider put each name in.
 */
export function normalizeEvents(rawEvents, rawLineups = []) {
  const onPitch = new Map(); // teamId -> Set(playerId)
  for (const l of rawLineups) {
    onPitch.set(l.team.id, new Set((l.startXI ?? []).map((x) => x.player.id)));
  }
  const sorted = [...rawEvents].sort(
    (a, b) => a.time.elapsed - b.time.elapsed || (a.time.extra ?? 0) - (b.time.extra ?? 0),
  );

  return sorted.map((e, index) => {
    const base = {
      id: `${e.time.elapsed}-${e.time.extra ?? 0}-${e.type}-${e.player?.id ?? 'x'}-${index}`,
      minute: e.time.elapsed,
      extra: e.time.extra ?? null,
      clock: e.time.extra ? `${e.time.elapsed}+${e.time.extra}'` : `${e.time.elapsed}'`,
      teamId: e.team?.id ?? null,
      comment: e.comments ?? null,
    };
    const type = (e.type ?? '').toLowerCase();
    const detail = (e.detail ?? '').toLowerCase();
    const p = e.player?.id ? { id: e.player.id, name: e.player.name } : null;
    const a = e.assist?.id ? { id: e.assist.id, name: e.assist.name } : null;

    if (type === 'goal') {
      let kind = 'goal';
      if (detail.includes('own')) kind = 'ownGoal';
      else if (detail.includes('missed')) kind = 'missedPenalty';
      else if (detail.includes('penalty')) kind = 'penaltyGoal';
      return { ...base, kind, player: p, assist: kind === 'goal' ? a : null };
    }
    if (type === 'card') {
      let kind = 'yellowCard';
      if (detail.includes('second')) kind = 'secondYellow';
      else if (detail.includes('red')) kind = 'redCard';
      return { ...base, kind, player: p };
    }
    if (type === 'subst') {
      const set = onPitch.get(base.teamId) ?? new Set();
      let out = null, into = null, certain = true;
      if (p && a && set.has(p.id) && !set.has(a.id)) { out = p; into = a; }
      else if (p && a && set.has(a.id) && !set.has(p.id)) { out = a; into = p; }
      else { out = p; into = a; certain = false; }
      if (certain) { set.delete(out.id); set.add(into.id); }
      return { ...base, kind: 'substitution', playerIn: into, playerOut: out, directionCertain: certain };
    }
    if (type === 'var') {
      return { ...base, kind: 'var', decision: e.detail ?? null, player: p };
    }
    return { ...base, kind: 'other', detail: e.detail ?? null, player: p };
  });
}

// ---------- Statistics ----------
export function normalizeTeamStats(raw) {
  // raw: [{team, statistics:[{type, value}]}, {...}] -> [{type, home, away}]
  if (!raw || raw.length < 2) return [];
  const [h, a] = raw;
  const awayByType = new Map(a.statistics.map((s) => [s.type, s.value]));
  return h.statistics.map((s) => ({
    type: s.type,
    home: s.value,
    away: awayByType.get(s.type) ?? null,
  }));
}

// ---------- Players ----------
export function normalizePlayer(raw) {
  const p = raw.player;
  return {
    id: p.id,
    name: p.name,
    firstName: p.firstname ?? null,
    lastName: p.lastname ?? null,
    birthDate: p.birth?.date ?? null,
    birthPlace: [p.birth?.place, p.birth?.country].filter(Boolean).join(', ') || null,
    age: p.age ?? null,
    nationality: p.nationality ?? null,
    height: p.height ?? null,
    weight: p.weight ?? null,
    injured: p.injured ?? false,
    photo: media.player(p.id),
    seasons: (raw.statistics ?? []).map((s) => ({
      team: normalizeTeamRef(s.team),
      league: { id: s.league.id, name: s.league.name, logo: s.league.logo, season: s.league.season, country: s.league.country },
      position: s.games?.position ?? null,
      number: s.games?.number ?? null,
      appearances: s.games?.appearences ?? null, // sic: provider spelling
      starts: s.games?.lineups ?? null,
      minutes: s.games?.minutes ?? null,
      rating: s.games?.rating ? Number(s.games.rating) : null,
      goals: s.goals?.total ?? null,
      assists: s.goals?.assists ?? null,
      conceded: s.goals?.conceded ?? null,
      saves: s.goals?.saves ?? null,
      yellow: s.cards?.yellow ?? null,
      red: s.cards?.red ?? null,
      shots: s.shots ?? null,
      passes: s.passes ?? null,
      tackles: s.tackles ?? null,
      duels: s.duels ?? null,
      dribbles: s.dribbles ?? null,
      fouls: s.fouls ?? null,
      penalty: s.penalty ?? null,
    })),
  };
}

/** Per-match player performance from /fixtures/players. */
export function normalizeMatchPlayers(raw) {
  const out = [];
  for (const team of raw ?? []) {
    for (const p of team.players ?? []) {
      const s = p.statistics?.[0] ?? {};
      out.push({
        id: p.player.id,
        name: p.player.name,
        teamId: team.team.id,
        photo: media.player(p.player.id),
        rating: s.games?.rating ? Number(s.games.rating) : null,
        minutes: s.games?.minutes ?? null,
        position: s.games?.position ?? null,
        substitute: s.games?.substitute ?? null,
        goals: s.goals?.total ?? 0,
        assists: s.goals?.assists ?? 0,
        saves: s.goals?.saves ?? null,
        shots: s.shots ?? null,
        passes: s.passes ?? null,
        tackles: s.tackles ?? null,
        duels: s.duels ?? null,
        dribbles: s.dribbles ?? null,
        fouls: s.fouls ?? null,
        cards: s.cards ?? null,
        offsides: s.offsides ?? null,
      });
    }
  }
  return out;
}

// ---------- Odds ----------
const MARKET_ALIASES = {
  'Match Winner': '1X2',
  'Goals Over/Under': 'Over/Under',
  'Both Teams Score': 'BTTS',
  'Asian Handicap': 'Asian Handicap',
  'Double Chance': 'Double Chance',
};

export function normalizeOdds(raw, { live = false } = {}) {
  const r = raw?.[0];
  if (!r) return null;
  return {
    live,
    updatedAt: r.update ?? null,
    bookmakers: (r.bookmakers ?? []).map((b) => ({
      id: b.id,
      name: b.name,
      markets: (b.bets ?? [])
        .filter((m) => MARKET_ALIASES[m.name])
        .map((m) => ({ key: MARKET_ALIASES[m.name], name: m.name, outcomes: m.values.map((v) => ({ label: String(v.value), price: Number(v.odd) })) })),
    })).filter((b) => b.markets.length),
  };
}

// ---------- Standings ----------
export function normalizeStandings(raw) {
  const league = raw?.[0]?.league;
  if (!league) return [];
  return league.standings.map((group) =>
    group.map((row) => ({
      rank: row.rank,
      team: normalizeTeamRef(row.team),
      points: row.points,
      goalsDiff: row.goalsDiff,
      group: row.group,
      form: row.form ?? null,
      description: row.description ?? null,
      played: row.all.played,
      win: row.all.win,
      draw: row.all.draw,
      lose: row.all.lose,
      goalsFor: row.all.goals.for,
      goalsAgainst: row.all.goals.against,
    })),
  );
}
