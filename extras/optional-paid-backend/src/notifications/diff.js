// Pure notification logic: compares two snapshots of a match and decides who gets told what.
// Kept free of I/O so it can be tested exhaustively.

export const TEAM_ALERTS = ['kickoff', 'lineups', 'goals', 'assists', 'redCards', 'yellowCards', 'penalties', 'var', 'substitutions', 'halfTime', 'fullTime'];
export const PLAYER_ALERTS = ['startingXI', 'goals', 'assists', 'substitutions', 'redCards', 'ratingChanges', 'finalRating'];

/** Stable key for a provider event (API-Football events carry no IDs). */
export function eventKey(fixtureId, e) {
  return [fixtureId, e.kind, e.minute, e.extra ?? 0, e.player?.id ?? e.playerIn?.id ?? 'x', e.teamId].join(':');
}

/**
 * snapshot = { fixture, events, lineups (normalised or null), players (match players or null) }
 * device   = { token, myClubId, teams: { [id]: {alert:bool} }, players: { [id]: {alert:bool} } }
 * Returns [{ dedupeKey, token, title, body, threadId, fixtureId }]
 */
export function diffSnapshots(prev, curr, devices, { ratingDelta = 0.3 } = {}) {
  const out = [];
  const f = curr.fixture;
  const title = `${f.home.name} ${f.goals.home ?? 0}–${f.goals.away ?? 0} ${f.away.name}`;
  const thread = `fixture-${f.id}`;
  const push = (device, key, heading, body) =>
    out.push({ dedupeKey: `${key}:${device.token}`, token: device.token, title: heading, body, threadId: thread, fixtureId: f.id });

  const teamPrefs = (d, teamId) => d.teams?.[teamId];
  const sides = [f.home.id, f.away.id];
  const teamName = (id) => (id === f.home.id ? f.home.name : f.away.name);

  for (const d of devices) {
    const followsTeam = (id, alert) => !!teamPrefs(d, id)?.[alert];
    const anyTeam = (alert) => sides.some((id) => followsTeam(id, alert));
    const followsPlayer = (pid, alert) => !!d.players?.[pid]?.[alert];

    // ----- status transitions -----
    const was = prev?.fixture.status.phase ?? 'scheduled';
    const now = f.status.phase;
    if (was !== now) {
      if (was === 'scheduled' && f.status.isLive && anyTeam('kickoff')) push(d, `${f.id}:kickoff`, 'Kick-off', `${f.home.name} v ${f.away.name} is under way`);
      if (now === 'halfTime' && anyTeam('halfTime')) push(d, `${f.id}:ht`, 'Half-time', title);
      if (f.status.isFinished && anyTeam('fullTime')) push(d, `${f.id}:ft`, 'Full-time', title);
    }

    // ----- lineups -----
    if (!prev?.lineups && curr.lineups?.length) {
      for (const l of curr.lineups) {
        if (followsTeam(l.team.id, 'lineups')) push(d, `${f.id}:lineup:${l.team.id}`, `${l.team.name} line-up`, `${l.formation ?? ''} · ${l.startXI.map((p) => p.name.split(' ').pop()).slice(0, 6).join(', ')}…`.trim());
        for (const p of l.startXI) if (followsPlayer(p.id, 'startingXI')) push(d, `${f.id}:xi:${p.id}`, `${p.name} starts`, `${l.team.name} v ${l.team.id === f.home.id ? f.away.name : f.home.name}`);
      }
    }

    // ----- events -----
    const seen = new Set((prev?.events ?? []).map((e) => eventKey(f.id, e)));
    for (const e of curr.events ?? []) {
      const key = eventKey(f.id, e);
      if (seen.has(key)) continue;
      const team = teamName(e.teamId);
      switch (e.kind) {
        case 'goal':
        case 'penaltyGoal':
        case 'ownGoal': {
          const label = e.kind === 'ownGoal' ? 'Own goal' : e.kind === 'penaltyGoal' ? 'Penalty goal' : 'GOAL';
          const body = `${e.clock} ${e.player?.name ?? ''}${e.assist ? ` (assist ${e.assist.name})` : ''} · ${title}`;
          if (anyTeam('goals') || (e.kind === 'penaltyGoal' && anyTeam('penalties'))) push(d, key, `${label} — ${team}`, body);
          else if (e.player && followsPlayer(e.player.id, 'goals')) push(d, key, `${e.player.name} scores`, body);
          if (e.assist && (followsPlayer(e.assist.id, 'assists') || anyTeam('assists')) && !anyTeam('goals'))
            push(d, `${key}:a`, `Assist — ${e.assist.name}`, body);
          break;
        }
        case 'missedPenalty':
          if (anyTeam('penalties')) push(d, key, `Penalty missed — ${team}`, `${e.clock} ${e.player?.name ?? ''} · ${title}`);
          break;
        case 'redCard':
        case 'secondYellow':
          if (anyTeam('redCards') || (e.player && followsPlayer(e.player.id, 'redCards'))) push(d, key, `Red card — ${team}`, `${e.clock} ${e.player?.name ?? ''}`);
          break;
        case 'yellowCard':
          if (anyTeam('yellowCards')) push(d, key, `Yellow card — ${team}`, `${e.clock} ${e.player?.name ?? ''}`);
          break;
        case 'var':
          if (anyTeam('var')) push(d, key, `VAR — ${team}`, `${e.clock} ${e.decision ?? 'Decision'}${e.player ? ` · ${e.player.name}` : ''}`);
          break;
        case 'substitution': {
          const text = e.directionCertain ? `${e.clock} ↑ ${e.playerIn?.name ?? '?'}  ↓ ${e.playerOut?.name ?? '?'}` : `${e.clock} ${e.playerIn?.name ?? '?'} ↔ ${e.playerOut?.name ?? '?'}`;
          if (anyTeam('substitutions')) push(d, key, `Substitution — ${team}`, text);
          else if ([e.playerIn?.id, e.playerOut?.id].some((id) => id && followsPlayer(id, 'substitutions'))) push(d, key, `Substitution — ${team}`, text);
          break;
        }
      }
    }

    // ----- player ratings -----
    if (curr.players) {
      const prevRatings = new Map((prev?.players ?? []).map((p) => [p.id, p.rating]));
      for (const p of curr.players) {
        if (p.rating == null) continue;
        if (f.status.isFinished && followsPlayer(p.id, 'finalRating') && !prev?.fixture.status.isFinished)
          push(d, `${f.id}:final:${p.id}`, `${p.name}: ${p.rating.toFixed(1)}`, `Final rating · ${title}`);
        else if (f.status.isLive && followsPlayer(p.id, 'ratingChanges')) {
          const before = prevRatings.get(p.id);
          if (before != null && Math.abs(p.rating - before) >= ratingDelta) {
            const arrow = p.rating > before ? '▲' : '▼';
            push(d, `${f.id}:rating:${p.id}:${p.rating}`, `${p.name} ${arrow} ${p.rating.toFixed(1)}`, `Was ${before.toFixed(1)} · ${f.status.clock ?? ''} ${title}`.trim());
          }
        }
      }
    }
  }

  // Final de-duplication within this batch (e.g. a goal that is also an assist for the same device).
  const unique = new Map();
  for (const n of out) if (!unique.has(n.dedupeKey)) unique.set(n.dedupeKey, n);
  return [...unique.values()];
}
