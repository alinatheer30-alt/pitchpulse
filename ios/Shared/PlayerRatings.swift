import Foundation

/// PitchPulse's own player ratings. ESPN's free feed has no passes, tackles or duels per player, so this
/// scores what it does have: goals, assists, shots, fouls, cards, saves and goals conceded.
/// Shown as "PitchPulse rating", never as an official one.
enum PlayerRatings {
    static func rate(_ p: MatchPlayer, conceded: Int, scored: Int, finished: Bool) -> Double? {
        guard p.appeared == true else { return nil }
        let pos = (p.position ?? "").uppercased()
        let line = ESPN.linePosition(pos).line
        let keeper = pos == "G" || pos == "GK", starter = p.substitute != true
        let defender = !keeper && pos != "SUB" && (line == 1 || ["LWB", "RWB", "WB"].contains(pos))
        var r = 6.4
        r += Double(p.goals ?? 0) * (keeper || defender ? 1.3 : 1.1)
        r += Double(p.assists ?? 0) * 0.7
        r += min(Double(max((p.shots?.on ?? 0) - (p.goals ?? 0), 0)) * 0.15, 0.45)
        r += min(Double(p.fouls?.drawn ?? 0) * 0.06, 0.3)
        r -= min(Double(p.fouls?.committed ?? 0) * 0.07, 0.35)
        r -= Double(min(p.cards?.yellow ?? 0, 1)) * 0.3
        r -= (p.cards?.red ?? 0) > 0 ? 1.5 : 0
        r -= Double(p.ownGoals ?? 0) * 1.0
        if keeper { r += min(Double(p.saves ?? 0) * 0.25, 1.5) }
        if starter, keeper || defender {
            r -= min(Double(conceded) * 0.3, 1.5)
            if finished, conceded == 0 { r += 0.6 }
        }
        if finished { r += scored > conceded ? 0.2 : scored < conceded ? -0.2 : 0 }
        return (min(max(r, 3), 10) * 10).rounded() / 10
    }

    /// Fills ratings into the player list and line-ups once the match has started.
    static func apply(to mc: MatchCentre) -> MatchCentre {
        let f = mc.fixture
        guard f.status.isLive || f.status.isFinished, mc.players.contains(where: { $0.appeared == true }) else { return mc }
        let hg = f.goals.home ?? 0, ag = f.goals.away ?? 0
        var byID: [Int: Double] = [:]
        let players = mc.players.map { p -> MatchPlayer in
            var q = p
            let home = p.teamId == f.home.id
            q.rating = rate(p, conceded: home ? ag : hg, scored: home ? hg : ag, finished: f.status.isFinished)
            byID[p.id] = q.rating
            return q
        }
        func fill(_ l: [LineupPlayer]) -> [LineupPlayer] { l.map { var q = $0; q.rating = byID[$0.id]; return q } }
        let lineups = mc.lineups.map { Lineup(kind: $0.kind, team: $0.team, formation: $0.formation, coach: $0.coach, startXI: fill($0.startXI), rows: $0.rows, substitutes: fill($0.substitutes)) }
        return MatchCentre(stale: mc.stale, fixture: f, events: mc.events, lineups: lineups, statistics: mc.statistics, players: players)
    }

    static func best(_ mc: MatchCentre) -> MatchPlayer? {
        mc.players.filter { $0.rating != nil }.max { ($0.rating ?? 0, $0.goals ?? 0) < ($1.rating ?? 0, $1.goals ?? 0) }
    }
}
