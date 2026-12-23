// Writes JSON produced by the real normalisers into the iOS test bundle, so the Swift decoders
// are tested against exactly what the gateway emits (contract test between backend and app).
import { writeFileSync, mkdirSync } from 'node:fs';
import { normalizeFixture, normalizeEvents, normalizeLineups, normalizeTeamStats, normalizeMatchPlayers, normalizeOdds, normalizeStandings, normalizePlayer } from '../src/normalize.js';
import { rawFixture, rawLineups } from '../test/fixtures/samples.js';

const out = new URL('../../ios/PitchPulseTests/Contract/', import.meta.url).pathname;
mkdirSync(out, { recursive: true });
const write = (name, obj) => writeFileSync(out + name, JSON.stringify(obj, null, 2));

const live = rawFixture({ id: 1001, short: '2H', elapsed: 67, gh: 2, ga: 1, timestamp: 1765000000 });
const rawEvents = [
  { time: { elapsed: 12, extra: null }, team: { id: 27 }, type: 'Goal', detail: 'Normal Goal', player: { id: 10, name: 'Cristiano Ronaldo' }, assist: { id: 8, name: 'Bruno Fernandes' } },
  { time: { elapsed: 45, extra: 2 }, team: { id: 1090 }, type: 'Card', detail: 'Yellow Card', player: { id: 50, name: 'Away Player' }, assist: { id: null, name: null } },
  { time: { elapsed: 60, extra: null }, team: { id: 27 }, type: 'subst', detail: 'Substitution 1', player: { id: 10, name: 'Cristiano Ronaldo' }, assist: { id: 12, name: 'Gonçalo Ramos' } },
  { time: { elapsed: 63, extra: null }, team: { id: 27 }, type: 'Var', detail: 'Goal cancelled', player: { id: 12, name: 'Gonçalo Ramos' }, assist: { id: null, name: null } },
];
const rawPlayers = [{ team: { id: 27 }, players: [{ player: { id: 10, name: 'Cristiano Ronaldo' }, statistics: [{ games: { minutes: 60, position: 'F', rating: '7.6', captain: true, substitute: false }, goals: { total: 1, assists: 0, saves: null }, shots: { total: 3, on: 2 }, passes: { total: 21, key: 1, accuracy: '17' }, tackles: { total: null, blocks: null, interceptions: null }, duels: { total: 6, won: 3 }, dribbles: { attempts: 1, success: 1, past: null }, fouls: { drawn: 2, committed: 0 }, cards: { yellow: 0, red: 0 }, offsides: null }] }] }];
const rawStats = [
  { team: { id: 27 }, statistics: [{ type: 'Ball Possession', value: '58%' }, { type: 'Total Shots', value: 14 }, { type: 'expected_goals', value: '1.84' }, { type: 'Red Cards', value: null }] },
  { team: { id: 1090 }, statistics: [{ type: 'Ball Possession', value: '42%' }, { type: 'Total Shots', value: 6 }, { type: 'expected_goals', value: '0.41' }, { type: 'Red Cards', value: null }] },
];

write('match-centre.json', {
  stale: false,
  fixture: normalizeFixture(live),
  events: normalizeEvents(rawEvents, rawLineups),
  lineups: normalizeLineups(rawLineups, rawPlayers),
  statistics: normalizeTeamStats(rawStats),
  players: normalizeMatchPlayers(rawPlayers),
});

write('fixtures.json', { date: '2026-12-05', timezone: 'Asia/Bahrain', stale: false, fixtures: [normalizeFixture(live), normalizeFixture(rawFixture({ id: 1002, short: 'NS', timestamp: 1765100000 })), normalizeFixture(rawFixture({ id: 1003, short: 'PST' }))] });

write('extras.json', {
  headToHead: [normalizeFixture(rawFixture({ id: 900, short: 'FT', gh: 1, ga: 1 }))],
  injuries: [{ player: { id: 77, name: 'Injured Guy', photo: 'https://media.api-sports.io/football/players/77.png' }, teamId: 27, type: 'Missing Fixture', reason: 'Knee Injury' }],
  odds: { preMatch: normalizeOdds([{ update: '2026-12-05T10:00:00+00:00', bookmakers: [{ id: 8, name: 'Bet365', bets: [{ name: 'Match Winner', values: [{ value: 'Home', odd: '1.80' }, { value: 'Draw', odd: '3.60' }, { value: 'Away', odd: '4.50' }] }] }] }]), live: null },
  table: normalizeStandings([{ league: { standings: [[{ rank: 1, team: { id: 27, name: 'Portugal', logo: null }, points: 13, goalsDiff: 9, group: 'Group F', form: 'WWDWW', description: 'Promotion - World Cup', all: { played: 5, win: 4, draw: 1, lose: 0, goals: { for: 12, against: 3 } } }]] } }]),
  tableRows: [],
  form: { home: [{ fixtureId: 1, result: 'W', score: '2-0', opponent: { id: 3, name: 'X', logo: null, winner: null }, kickoff: '2026-11-20T19:45:00.000Z' }], away: [] },
  weather: { source: 'Open-Meteo forecast', place: 'Lisbon, Portugal', temperatureC: 16.2, condition: 'Partly cloudy', code: 2, precipitationChance: 10, windKph: 12.4 },
  broadcast: { country: 'BH', summary: 'rightsOnly', confirmed: { source: null, checked: false, stations: [] }, competitionRights: [{ competition: 'Premier League', broadcaster: 'beIN SPORTS', streaming: ['TOD'], exclusive: true, languages: ['ar', 'en'], validUntil: '2028-06-30', notes: null, source: 'https://www.beinsports.com/' }], disclaimer: 'x' },
  commentary: null,
  capabilities: { commentary: false, heatmaps: false, predictedLineups: false },
});

write('player.json', {
  player: { ...normalizePlayer({ player: { id: 874, name: 'Cristiano Ronaldo', firstname: 'Cristiano Ronaldo', lastname: 'dos Santos Aveiro', age: 41, birth: { date: '1985-02-05', place: 'Funchal', country: 'Portugal' }, nationality: 'Portugal', height: '187 cm', weight: '83 kg', injured: false }, statistics: [{ team: { id: 2939, name: 'Al-Nassr', logo: null }, league: { id: 307, name: 'Pro League', country: 'Saudi-Arabia', logo: null, season: 2026 }, games: { appearences: 12, lineups: 12, minutes: 1050, number: 7, position: 'Attacker', rating: '7.45' }, goals: { total: 11, assists: 2, conceded: null, saves: null }, cards: { yellow: 1, red: 0 }, shots: { total: 40, on: 22 }, passes: { total: 300, key: 15, accuracy: 78 } }] }), position: 'Attacker', number: 7 },
  availableSeasons: [2026, 2025],
  career: [{ team: { id: 2939, name: 'Al-Nassr', logo: null, winner: null }, seasons: [2023, 2024, 2025, 2026] }],
  transfers: [{ date: '2023-01-01', type: 'Free', from: { id: 33, name: 'Manchester United', logo: null, winner: null }, to: { id: 2939, name: 'Al-Nassr', logo: null, winner: null } }],
  capabilities: { heatmap: false, xg: true },
});
console.log('contract JSON written to', out);
