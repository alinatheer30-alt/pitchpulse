// Hand-built payloads in API-Football v3 response shape (NOT live data).
export const rawFixture = (over = {}) => ({
  fixture: {
    id: over.id ?? 1001,
    referee: 'A. Taylor',
    timestamp: over.timestamp ?? 1765000000,
    venue: { id: 556, name: 'Estádio José Alvalade', city: 'Lisboa' },
    status: { long: 'x', short: over.short ?? 'NS', elapsed: over.elapsed ?? null, extra: over.extra ?? null },
  },
  league: { id: over.leagueId ?? 32, name: 'World Cup - Qualification Europe', country: 'World', logo: null, flag: null, season: 2026, round: 'Group F - 5' },
  teams: {
    home: { id: over.homeId ?? 27, name: over.homeName ?? 'Portugal', logo: null, winner: null },
    away: { id: over.awayId ?? 1090, name: over.awayName ?? 'Ireland', logo: null, winner: null },
  },
  goals: { home: over.gh ?? null, away: over.ga ?? null },
  score: { halftime: { home: null, away: null }, fulltime: { home: null, away: null }, extratime: { home: null, away: null }, penalty: { home: null, away: null } },
});

export const rawLineups = [
  {
    team: { id: 27, name: 'Portugal', logo: null, colors: null },
    coach: { id: 1, name: 'R. Martínez', photo: null },
    formation: '4-3-3',
    startXI: [
      { player: { id: 1, name: 'Diogo Costa', number: 1, pos: 'G', grid: '1:1' } },
      { player: { id: 2, name: 'Dalot', number: 2, pos: 'D', grid: '2:4' } },
      { player: { id: 3, name: 'Rúben Dias', number: 4, pos: 'D', grid: '2:3' } },
      { player: { id: 4, name: 'Inácio', number: 14, pos: 'D', grid: '2:2' } },
      { player: { id: 5, name: 'Nuno Mendes', number: 19, pos: 'D', grid: '2:1' } },
      { player: { id: 6, name: 'Vitinha', number: 23, pos: 'M', grid: '3:3' } },
      { player: { id: 7, name: 'João Neves', number: 15, pos: 'M', grid: '3:2' } },
      { player: { id: 8, name: 'Bruno Fernandes', number: 8, pos: 'M', grid: '3:1' } },
      { player: { id: 9, name: 'Bernardo Silva', number: 10, pos: 'F', grid: '4:3' } },
      { player: { id: 10, name: 'Cristiano Ronaldo', number: 7, pos: 'F', grid: '4:2' } },
      { player: { id: 11, name: 'Pedro Neto', number: 18, pos: 'F', grid: '4:1' } },
    ],
    substitutes: [{ player: { id: 12, name: 'Gonçalo Ramos', number: 9, pos: 'F', grid: null } }],
  },
];
