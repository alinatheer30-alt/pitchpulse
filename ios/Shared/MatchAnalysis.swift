import Foundation

// Written match analysis, computed on the phone from the match's own events and stats.
// Every sentence is backed by a number in the feed. When the feed has no stats we say so.

struct Insight: Hashable, Sendable, Identifiable {
    var id: String { title }
    let title: String
    let detail: String
    let weight: Double
}

struct TeamReport: Hashable, Sendable, Identifiable {
    var id: Int { team.id }
    let team: TeamRef
    let strengths: [Insight]
    let weaknesses: [Insight]
}

struct MatchReport: Hashable, Sendable {
    let headline: String
    let summary: [String]
    let home: TeamReport
    let away: TeamReport
    let hasStats: Bool
}

enum MatchAnalysis {
    /// One side's numbers. nil means "the feed didn't supply it", never zero.
    struct Side {
        var goals = 0
        var possession, shots, onTarget, corners, saves, fouls, yellows, reds, offsides: Double?
        var passes, passesOK, crosses, crossesOK, tacklesWon, interceptions: Double?
        var passPct: Double? { ratio(passesOK, passes) }
        var crossPct: Double? { ratio(crossesOK, crosses) }
        private func ratio(_ a: Double?, _ b: Double?) -> Double? {
            guard let a, let b, b > 0 else { return nil }
            return a / b * 100
        }
    }

    static func sides(_ mc: MatchCentre) -> (home: Side, away: Side) {
        var h = Side(), a = Side()
        h.goals = mc.fixture.goals.home ?? 0
        a.goals = mc.fixture.goals.away ?? 0
        func pair(_ key: String) -> (Double?, Double?) {
            guard let s = mc.statistics.first(where: { $0.key == key }) else { return (nil, nil) }
            func n(_ v: StatValue) -> Double? { if case .none = v { return nil }; return v.numeric }
            return (n(s.home), n(s.away))
        }
        (h.possession, a.possession) = pair("possessionPct")
        (h.shots, a.shots) = pair("totalShots")
        (h.onTarget, a.onTarget) = pair("shotsOnTarget")
        (h.corners, a.corners) = pair("wonCorners")
        (h.saves, a.saves) = pair("saves")
        (h.fouls, a.fouls) = pair("foulsCommitted")
        (h.yellows, a.yellows) = pair("yellowCards")
        (h.reds, a.reds) = pair("redCards")
        (h.offsides, a.offsides) = pair("offsides")
        (h.passes, a.passes) = pair("totalPasses")
        (h.passesOK, a.passesOK) = pair("accuratePasses")
        (h.crosses, a.crosses) = pair("totalCrosses")
        (h.crossesOK, a.crossesOK) = pair("accurateCrosses")
        (h.tacklesWon, a.tacklesWon) = pair("effectiveTackles")
        (h.interceptions, a.interceptions) = pair("interceptions")
        return (h, a)
    }

    // MARK: Goal timeline

    struct GoalMoment { let event: MatchEvent; let forHome: Bool; let home: Int; let away: Int }

    /// Running score. Feeds differ on which side an own goal is filed under, so both readings are
    /// tried and one is used only if it adds up to the real score. Otherwise no timeline claims are made.
    static func goalTimeline(_ mc: MatchCentre) -> [GoalMoment]? {
        let goals = mc.events.filter(\.isGoal)
        guard goals.allSatisfy({ $0.teamId != nil }) else { return nil }
        for flipOwnGoals in [false, true] {
            var h = 0, a = 0
            var out: [GoalMoment] = []
            for g in goals {
                var forHome = g.teamId == mc.fixture.home.id
                if flipOwnGoals && g.kind == "ownGoal" { forHome.toggle() }
                if forHome { h += 1 } else { a += 1 }
                out.append(GoalMoment(event: g, forHome: forHome, home: h, away: a))
            }
            if h == mc.fixture.goals.home ?? 0, a == mc.fixture.goals.away ?? 0 { return out }
        }
        return nil
    }

    // MARK: Report

    static func report(_ mc: MatchCentre) -> MatchReport? {
        let f = mc.fixture
        guard f.status.isLive || f.status.isFinished else { return nil }
        let (h, a) = sides(mc)
        let timeline = goalTimeline(mc)
        let hasStats = h.shots != nil && a.shots != nil
        return MatchReport(headline: headline(f, h, a, timeline), summary: summary(mc, h, a, timeline),
                           home: team(f.home, me: h, opp: a, isHome: true, mc: mc, timeline: timeline),
                           away: team(f.away, me: a, opp: h, isHome: false, mc: mc, timeline: timeline),
                           hasStats: hasStats)
    }

    private static func wasBehind(_ t: [GoalMoment], home: Bool) -> Bool {
        t.contains { home ? $0.home < $0.away : $0.away < $0.home }
    }

    static func headline(_ f: Fixture, _ h: Side, _ a: Side, _ t: [GoalMoment]?) -> String {
        let live = f.status.isLive
        if let p = f.score?.penalty, let ph = p.home, let pa = p.away, ph != pa, f.status.isFinished {
            return "\(ph > pa ? f.home.name : f.away.name) win it on penalties"
        }
        if h.goals == a.goals {
            if live { return h.goals == 0 ? "Still goalless" : "All square at \(h.goals)–\(a.goals)" }
            return h.goals == 0 ? "Stalemate: neither side finds a goal" : h.goals >= 2 ? "Honours even in a \(h.goals)–\(a.goals) draw" : "Points shared"
        }
        let homeWon = h.goals > a.goals
        let w = homeWon ? f.home.name : f.away.name, l = homeWon ? f.away.name : f.home.name
        let margin = abs(h.goals - a.goals)
        if live { return margin >= 3 ? "\(w) well in control" : "\(w) lead \(l)" }
        if let t, wasBehind(t, home: homeWon) { return "\(w) come from behind to beat \(l)" }
        if margin >= 3 { return "\(w) sweep \(l) aside" }
        if margin == 1, let last = t?.last, last.forHome == homeWon, last.event.minute >= 85 { return "Late winner sends \(w) past \(l)" }
        return margin == 1 ? "\(w) edge past \(l)" : "\(w) see off \(l)"
    }

    static func summary(_ mc: MatchCentre, _ h: Side, _ a: Side, _ t: [GoalMoment]?) -> [String] {
        let f = mc.fixture
        var out: [String] = []
        if let t, let first = t.first {
            let scorer = first.event.player.map { Fmt.shortName($0.name) }
            let side = first.forHome ? f.home.name : f.away.name
            var s: String
            if first.event.kind == "ownGoal" { s = "\(side) went ahead through an own goal on \(first.event.clock)." }
            else if let scorer { s = "\(scorer) opened the scoring for \(side) on \(first.event.clock)." }
            else { s = "\(side) scored first on \(first.event.clock)." }
            if t.count > 1, let last = t.last {
                let level = last.home == last.away
                let who = last.forHome ? f.home.name : f.away.name
                s += level ? " \(who) had the last word with the equaliser on \(last.event.clock)." : " The last goal came on \(last.event.clock), making it \(last.home)–\(last.away)."
            }
            out.append(s)
        }
        if let hs = h.shots, let as_ = a.shots {
            let homeMore = hs >= as_
            let top = homeMore ? f.home.name : f.away.name
            let hi = Int(max(hs, as_)), lo = Int(min(hs, as_))
            var s = hi == lo ? "Both sides had \(hi) shots" : "\(top) had more of the shooting, \(hi) to \(lo)"
            if let ho = h.onTarget, let ao = a.onTarget { s += homeMore ? " (\(Int(ho)) v \(Int(ao)) on target)" : " (\(Int(ao)) v \(Int(ho)) on target)" }
            if let hp = h.possession, let ap = a.possession {
                if abs(hp - ap) < 6 { s += ", with the ball shared almost evenly" }
                else { s += hp > ap ? ", while \(f.home.name) had \(Int(hp.rounded()))% of the ball" : ", while \(f.away.name) had \(Int(ap.rounded()))% of the ball" }
            }
            out.append(s + ".")
        }
        if let red = mc.events.first(where: { ["redCard", "secondYellow"].contains($0.kind) }), let tid = red.teamId {
            let side = tid == f.home.id ? f.home.name : f.away.name
            out.append("\(side) were down to ten from \(red.clock)\(red.player.map { " after \(Fmt.shortName($0.name)) was sent off" } ?? "").")
        }
        return out
    }

    private static func n(_ v: Double) -> String { String(Int(v.rounded())) }
    private static func goalsText(_ n: Int) -> String { n == 1 ? "1 goal" : "\(n) goals" }

    static func team(_ team: TeamRef, me: Side, opp: Side, isHome: Bool, mc: MatchCentre, timeline: [GoalMoment]?) -> TeamReport {
        var good: [Insight] = [], bad: [Insight] = []
        func plus(_ t: String, _ d: String, _ w: Double) { good.append(Insight(title: t, detail: d, weight: w)) }
        func minus(_ t: String, _ d: String, _ w: Double) { bad.append(Insight(title: t, detail: d, weight: w)) }
        let finished = mc.fixture.status.isFinished

        // Attack
        if let shots = me.shots, shots > 0 {
            let conv = Double(me.goals) / shots
            if me.goals >= 2, conv >= 0.2 { plus("Clinical finishing", "\(goalsText(me.goals)) from \(n(shots)) shots", 9) }
            if shots >= 12, me.goals <= 1 { minus("Wasteful in front of goal", "\(n(shots)) shots brought \(me.goals == 0 ? "no goals" : "1 goal")", 8 + shots / 20) }
            if let oShots = opp.shots {
                if shots - oShots >= 5 { plus("Created more", "\(n(shots)) shots to \(n(oShots))", 6 + (shots - oShots) / 5) }
                if oShots - shots >= 5 { minus("Out-shot", "\(n(shots)) shots against \(n(oShots))", 5 + (oShots - shots) / 5) }
            }
            if let on = me.onTarget, shots >= 8 {
                if on / shots >= 0.45 { plus("Accurate shooting", "\(n(on)) of \(n(shots)) shots on target", 5) }
                if on / shots <= 0.25 { minus("Poor shot accuracy", "only \(n(on)) of \(n(shots)) shots on target", 6) }
            }
        }
        // Possession and passing
        if let p = me.possession {
            if p >= 57 {
                if let on = me.onTarget, on <= 3 { minus("Possession without threat", "\(n(p))% of the ball, \(n(on)) shots on target", 7) }
                else { plus("Controlled the ball", "\(n(p))% possession", 5) }
            }
            if p <= 43, me.goals > opp.goals { plus("Dangerous without the ball", "ahead with just \(n(p))% possession", 7) }
        }
        if let pp = me.passPct, let op = opp.passPct {
            if pp >= 86, pp - op >= 4 { plus("Sharper passing", "\(n(pp))% accuracy to \(n(op))%", 4) }
            if pp < 75 { minus("Loose passing", "\(n(pp))% accuracy", 5) }
        }
        if let c = me.crosses, let cp = me.crossPct {
            if c >= 10, cp >= 33 { plus("Good delivery from wide", "\(n(cp))% of \(n(c)) crosses found a team-mate", 4) }
            if c >= 15, cp < 20 { minus("Crosses went nowhere", "\(n(cp))% of \(n(c)) crosses found a team-mate", 5) }
        }
        if let c = me.corners, let oc = opp.corners, c - oc >= 4 { plus("Set-piece pressure", "\(n(c)) corners to \(n(oc))", 3) }
        // Defence
        if let oOn = opp.onTarget {
            if let on = me.onTarget, on <= 2, me.goals == 0 { minus("Little threat", on == 0 ? "no shots on target" : "only \(n(on)) on target", 7) }
            if oOn <= 2 { plus("Kept them quiet", oOn == 0 ? "no shots on target allowed" : "only \(n(oOn)) on target allowed", 7) }
            if oOn >= 6 { minus("Gave up clear sights of goal", "\(n(oOn)) shots on target allowed", 7) }
        }
        if finished, opp.goals == 0 { plus("Clean sheet", "nothing conceded in the match", 6) }
        if opp.goals >= 3 { minus("Leaky defence", "conceded \(opp.goals)", 9) }
        if let s = me.saves, s >= 5 { plus("Goalkeeper stood tall", "\(n(s)) saves", 6) }
        if let t = me.tacklesWon, let i = me.interceptions, let ot = opp.tacklesWon, let oi = opp.interceptions, (t + i) - (ot + oi) >= 8 {
            plus("Won the ball back more", "\(n(t + i)) tackles won and interceptions to \(n(ot + oi))", 5)
        }
        // Discipline
        if let r = me.reds, r > 0 { minus("Discipline", r == 1 ? "a red card left them a player short" : "\(n(r)) red cards", 10) }
        else if let y = me.yellows, y >= 4 { minus("Discipline", "\(n(y)) yellow cards", 4) }
        else if let fo = me.fouls, fo >= 16 { minus("Too many fouls", "\(n(fo)) given away", 3) }
        if let o = me.offsides, o >= 4 { minus("Caught offside", "\(n(o)) times", 3) }
        // Game moments
        if let timeline {
            let mine = timeline.filter { $0.forHome == isHome }, theirs = timeline.filter { $0.forHome != isHome }
            let lateFor = mine.filter { $0.event.minute >= 76 }.count, lateAgainst = theirs.filter { $0.event.minute >= 76 }.count
            if lateFor > 0 { plus("Strong finish", "\(goalsText(lateFor)) after the 75th minute", 5) }
            if lateAgainst > 0 { minus("Faded late", "conceded \(goalsText(lateAgainst)) after the 75th minute", 6) }
            let subs = Set(mc.events.filter { $0.kind == "substitution" && $0.directionCertain != false }.compactMap { $0.playerIn?.id })
            let subGoals = mine.filter { $0.event.kind != "ownGoal" && $0.event.player.map { subs.contains($0.id) } == true }.count
            if subGoals > 0 { plus("Impact from the bench", "\(goalsText(subGoals)) by substitutes", 6) }
        }
        // Thin on standout numbers? Add clear relative edges (at least 25% and 2 better than the opponent).
        func edges(_ a: Side, _ b: Side) -> [(String, String, Double)] {
            let items: [(String, Double?, Double?)] = [("accurate crosses", a.crossesOK, b.crossesOK), ("tackles won", a.tacklesWon, b.tacklesWon),
                                                      ("interceptions", a.interceptions, b.interceptions), ("corners", a.corners, b.corners)]
            return items.compactMap { name, x, y in
                guard let x, let y, x - y >= 2, x >= y * 1.25 else { return nil }
                return (name, "\(n(x)) to \(n(y))", (x - y) / max(x, 1))
            }
        }
        if good.count < 2 { for e in edges(me, opp) { plus("More \(e.0)", e.1, e.2) } }
        if bad.count < 2 { for e in edges(opp, me) where !(e.0 == "interceptions" || e.0 == "tackles won") || bad.isEmpty {
            let mine = e.1.components(separatedBy: " to "); minus("Fewer \(e.0)", "\(mine[1]) to \(mine[0])", e.2) } }
        func top(_ x: [Insight]) -> [Insight] { Array(x.sorted { $0.weight != $1.weight ? $0.weight > $1.weight : $0.title < $1.title }.prefix(3)) }
        return TeamReport(team: team, strengths: top(good), weaknesses: top(bad))
    }
}

// MARK: - Prediction

struct MatchPrediction: Hashable, Sendable, Identifiable {
    var id: Int { fixture.id }
    let fixture: Fixture
    let home: Double, draw: Double, away: Double   // add up to 1
    let expectedHome: Double, expectedAway: Double
    let likelyScore: ScorePair
    let basis: String
    let lowConfidence: Bool
}

/// Goals model: each side's scoring and conceding rate (season table as the starting point, recent
/// results weighted towards the latest), turned into score probabilities with a Poisson grid.
/// If bookmaker prices are in the feed they are blended in, because they carry team news we can't see.
enum Predictor {
    struct Result: Hashable, Sendable { let scored: Int; let conceded: Int }
    struct SeasonRate: Hashable, Sendable { let scored: Double; let conceded: Double; let played: Int }

    static let typicalGoals = 1.35

    static func results(for teamID: Int, from fixtures: [Fixture]) -> [Result] {
        fixtures.filter { $0.status.isFinished }.sorted { $0.kickoff > $1.kickoff }.prefix(10).compactMap { f in
            guard let h = f.goals.home, let a = f.goals.away else { return nil }
            return f.home.id == teamID ? Result(scored: h, conceded: a) : f.away.id == teamID ? Result(scored: a, conceded: h) : nil
        }
    }

    /// Weighted (scored, conceded) per game; pulled towards the prior when there's little data.
    static func rates(_ recent: [Result], season: SeasonRate?, leagueAverage: Double) -> (att: Double, def: Double) {
        let k = 5.0
        var s = (season?.scored ?? leagueAverage) * k, c = (season?.conceded ?? leagueAverage) * k, w = k
        for (i, r) in recent.enumerated() {
            let wt = pow(0.9, Double(i))
            s += Double(min(r.scored, 5)) * wt; c += Double(min(r.conceded, 5)) * wt; w += wt
        }
        return (s / w / leagueAverage, c / w / leagueAverage)
    }

    static func poisson(_ k: Int, _ l: Double) -> Double {
        var p = exp(-l)
        if k > 0 { for i in 1...k { p *= l / Double(i) } }
        return p
    }

    static func predict(_ f: Fixture, homeRecent: [Result], awayRecent: [Result], homeSeason: SeasonRate? = nil, awaySeason: SeasonRate? = nil,
                        leagueAverage: Double? = nil, neutral: Bool = false, market: (Double, Double, Double)? = nil) -> MatchPrediction? {
        let sameTable = homeSeason != nil && awaySeason != nil
        guard sameTable || (homeRecent.count >= 3 && awayRecent.count >= 3) else { return nil }
        let avg = max(leagueAverage ?? typicalGoals, 0.6)
        let h = rates(homeRecent, season: sameTable ? homeSeason : nil, leagueAverage: avg)
        let a = rates(awayRecent, season: sameTable ? awaySeason : nil, leagueAverage: avg)
        let edge = neutral ? 1.0 : 1.12
        let lh = min(max(avg * h.att * a.def * edge, 0.2), 4.5), la = min(max(avg * a.att * h.def / edge, 0.2), 4.5)

        var ph = 0.0, pd = 0.0, pa = 0.0
        var best: [Int: (Double, ScorePair)] = [:]
        for i in 0...10 { for j in 0...10 {
            let p = poisson(i, lh) * poisson(j, la)
            let side = (i - j).signum()
            if side > 0 { ph += p } else if side == 0 { pd += p } else { pa += p }
            if p > best[side]?.0 ?? 0 { best[side] = (p, ScorePair(home: i, away: j)) }
        } }
        let total = ph + pd + pa
        (ph, pd, pa) = (ph / total, pd / total, pa / total)
        if let m = market { (ph, pd, pa) = (0.4 * ph + 0.6 * m.0, 0.4 * pd + 0.6 * m.1, 0.4 * pa + 0.6 * m.2) }

        // The likeliest score is taken within the likeliest outcome so the two never contradict.
        let outcome = ph >= pd && ph >= pa ? 1 : pa >= pd ? -1 : 0
        let recentText = "last \(homeRecent.count) and \(awayRecent.count) results"
        let basis = [recentText, sameTable ? "the league table" : nil, market != nil ? "bookmaker prices" : nil].compactMap { $0 }
        return MatchPrediction(fixture: f, home: ph, draw: pd, away: pa, expectedHome: lh, expectedAway: la,
                               likelyScore: best[outcome]?.1 ?? ScorePair(home: 1, away: 1),
                               basis: ListFormatter.localizedString(byJoining: basis),
                               lowConfidence: !sameTable && market == nil)
    }

    /// Decimal 1X2 prices → probabilities with the bookmaker's margin removed.
    static func market(_ odds: OddsBundle) -> (Double, Double, Double)? {
        guard let m = odds.preMatch?.bookmakers.lazy.compactMap({ b in b.markets.first { $0.key == "1X2" } }).first,
              let h = m.outcomes.first(where: { $0.label == "Home" })?.price, let d = m.outcomes.first(where: { $0.label == "Draw" })?.price,
              let a = m.outcomes.first(where: { $0.label == "Away" })?.price, h > 1, d > 1, a > 1 else { return nil }
        let s = 1 / h + 1 / d + 1 / a
        return (1 / h / s, 1 / d / s, 1 / a / s)
    }

    static let neutralSlugs: Set<String> = ["fifa.world", "uefa.euro", "afc.asian.cup", "caf.nations", "conmebol.america", "concacaf.gold", "fifa.cwc"]
}

extension APIClient {
    /// Prediction for one not-yet-started fixture.
    func prediction(for f: Fixture) async -> MatchPrediction? {
        guard f.status.isScheduled else { return nil }
        async let hd = try? team(f.home.id)
        async let ad = try? team(f.away.id)
        async let extras = try? matchExtras(f.id, country: "BH")
        let (h, a, ex) = await (hd, ad, extras)
        let groups: [[StandingRow]]
        if let t = ex?.table, !t.isEmpty { groups = t }
        else if let slug = f.league.slug, slug != "all" { groups = (try? await standings(slug: slug))?.groups ?? [] }
        else { groups = [] }
        // Only compare season rates when both sides are in the same table.
        let group = groups.first { g in g.contains { $0.team.id == f.home.id } && g.contains { $0.team.id == f.away.id } } ?? []
        func rate(_ id: Int) -> Predictor.SeasonRate? {
            guard let r = group.first(where: { $0.team.id == id }), r.played >= 3, let gf = r.goalsFor, let ga = r.goalsAgainst else { return nil }
            return .init(scored: Double(gf) / Double(r.played), conceded: Double(ga) / Double(r.played), played: r.played)
        }
        let played = group.reduce(0) { $0 + $1.played }, scored = group.reduce(0) { $0 + ($1.goalsFor ?? 0) }
        return Predictor.predict(f, homeRecent: Predictor.results(for: f.home.id, from: h?.recent ?? []),
                                 awayRecent: Predictor.results(for: f.away.id, from: a?.recent ?? []),
                                 homeSeason: rate(f.home.id), awaySeason: rate(f.away.id),
                                 leagueAverage: played > 20 && scored > 0 ? Double(scored) / Double(played) : nil,
                                 neutral: f.league.slug.map { Predictor.neutralSlugs.contains($0) } ?? false,
                                 market: ex.flatMap { Predictor.market($0.odds) })
    }

    /// The team's next fixture after the given match, with a prediction when there is enough data.
    func nextMatch(team id: Int, after current: Fixture) async -> (fixture: Fixture, prediction: MatchPrediction?)? {
        let list = (try? await teamUpcoming(id, count: 4)) ?? []
        guard let next = list.first(where: { $0.id != current.id && $0.status.isScheduled && $0.kickoff > current.kickoff }) else { return nil }
        return (next, await prediction(for: next))
    }
}
