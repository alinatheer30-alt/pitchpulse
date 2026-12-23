import Foundation

// Free data layer: ESPN's public JSON feeds (no key, no account, no server).
// Field names below were checked against live responses (Dec 2026). Parsing is defensive:
// any missing field becomes nil/empty instead of crashing or inventing data.

typealias JDict = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func d(_ k: String) -> JDict? { self[k] as? JDict }
    func a(_ k: String) -> [JDict] { self[k] as? [JDict] ?? [] }
    func s(_ k: String) -> String? {
        if let v = self[k] as? String { return v }
        if let n = self[k] as? NSNumber { return n.stringValue }
        return nil
    }
    func i(_ k: String) -> Int? {
        if let n = self[k] as? NSNumber { return n.intValue }
        if let s = self[k] as? String { return Int(s) ?? Double(s).map { Int($0) } }
        if let o = self[k] as? JDict { return o.i("value") ?? o.i("displayValue") }
        return nil
    }
    func dbl(_ k: String) -> Double? {
        if let n = self[k] as? NSNumber { return n.doubleValue }
        if let s = self[k] as? String { return Double(s) }
        return nil
    }
    func b(_ k: String) -> Bool? { self[k] as? Bool }
}

enum ESPN {
    static let site = "https://site.api.espn.com/apis/site/v2/sports/soccer"
    static let core = "https://site.api.espn.com/apis/v2/sports/soccer"
    static let web = "https://site.web.api.espn.com/apis"

    static func teamLogo(_ id: Int) -> URL? { URL(string: "https://a.espncdn.com/i/teamlogos/soccer/500/\(id).png") }
    /// Headshots are addressed by athlete ID. Players without one return 404 → initials avatar.
    static func headshot(_ id: Int) -> URL? { URL(string: "https://a.espncdn.com/i/headshots/soccer/players/full/\(id).png") }

    /// Leagues are identified everywhere by ESPN slug; this gives a stable Int for routing.
    static func leagueID(_ slug: String) -> Int {
        var h: UInt32 = 2166136261
        for b in slug.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return Int(h & 0x7FFF_FFFF)
    }

    // MARK: Dates

    private static let isoFrac: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    private static let iso: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
    private static let isoNoSeconds: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mmX"; return f
    }()
    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        return iso.date(from: s) ?? isoFrac.date(from: s) ?? isoNoSeconds.date(from: s)
    }
    static func ymd(_ d: Date, tz: TimeZone = TimeZone(identifier: "UTC")!) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = tz; f.dateFormat = "yyyyMMdd"; return f.string(from: d)
    }

    // MARK: Status — taken from the provider (`type.state` pre/in/post + `type.name`), never the clock

    static func status(_ s: JDict?) -> MatchStatus {
        let t = s?.d("type") ?? [:]
        let name = t.s("name") ?? "STATUS_UNKNOWN"
        let state = t.s("state") ?? "pre"
        let display = s?.s("displayClock")
        var phase = "unknown", label = t.s("shortDetail") ?? t.s("description") ?? "—"
        switch name {
        case "STATUS_SCHEDULED", "STATUS_TBD": phase = "scheduled"; label = "Upcoming"
        case "STATUS_FIRST_HALF": phase = "firstHalf"; label = "1st Half"
        case "STATUS_HALFTIME": phase = "halfTime"; label = "Half-time"
        case "STATUS_SECOND_HALF": phase = "secondHalf"; label = "2nd Half"
        case "STATUS_END_OF_REGULATION", "STATUS_END_OF_EXTRATIME", "STATUS_HALFTIME_ET": phase = "extraTimeBreak"; label = "Break"
        case "STATUS_OVERTIME", "STATUS_FIRST_HALF_EXTRA_TIME", "STATUS_SECOND_HALF_EXTRA_TIME", "STATUS_EXTRA_TIME": phase = "extraTime"; label = "Extra time"
        case "STATUS_SHOOTOUT": phase = "penalties"; label = "Penalties"
        case "STATUS_FULL_TIME", "STATUS_FINAL": phase = "fullTime"; label = "Full-time"
        case "STATUS_FINAL_AET": phase = "afterExtraTime"; label = "After extra time"
        case "STATUS_FINAL_PEN": phase = "afterPenalties"; label = "After penalties"
        case "STATUS_POSTPONED": phase = "postponed"; label = "Postponed"
        case "STATUS_CANCELED", "STATUS_CANCELLED": phase = "cancelled"; label = "Cancelled"
        case "STATUS_ABANDONED", "STATUS_FORFEIT": phase = "abandoned"; label = "Abandoned"
        case "STATUS_SUSPENDED", "STATUS_DELAYED", "STATUS_RAIN_DELAY": phase = state == "in" ? "suspended" : "scheduled"; label = state == "in" ? "Suspended" : "Delayed"
        default:
            phase = state == "in" ? "live" : state == "post" ? "fullTime" : "scheduled"
        }
        let disrupted = ["postponed", "cancelled", "abandoned"].contains(phase)
        let isLive = state == "in" && !disrupted
        let isFinished = state == "post" && !disrupted
        let (minute, extra) = parseClock(display ?? "")
        let showClock = isLive && !["halfTime", "extraTimeBreak", "penalties", "suspended"].contains(phase)
        return MatchStatus(code: name, phase: phase, label: label, isLive: isLive, isFinished: isFinished,
                           elapsed: minute, extra: extra, clock: showClock ? (display?.isEmpty == false ? display : minute.map { "\($0)'" }) : nil)
    }

    /// "45'+2'" → (45, 2); "67'" → (67, nil)
    static func parseClock(_ s: String) -> (Int?, Int?) {
        let digits = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        return (digits.first, digits.count > 1 ? digits[1] : nil)
    }

    // MARK: Teams / fixtures

    static func team(_ t: JDict?, winner: Bool? = nil) -> TeamRef? {
        guard let t, let id = t.i("id") else { return nil }
        TeamColors.shared.record(id, t.s("color"), t.s("alternateColor"))
        let logo = t.s("logo").flatMap(URL.init(string:)) ?? t.a("logos").first?.s("href").flatMap(URL.init(string:)) ?? teamLogo(id)
        return TeamRef(id: id, name: t.s("displayName") ?? t.s("name") ?? "Team \(id)", logo: logo, winner: winner)
    }

    static func league(slug: String, name: String?, logo: URL?, season: Int? = nil) -> LeagueRef {
        let entry = LeagueCatalog.entry(slug)
        return LeagueRef(id: leagueID(slug), name: entry?.name ?? name ?? slug, country: entry?.country,
                         logo: logo ?? LeagueCatalog.logo(slug), flag: nil, season: season, round: nil, slug: slug)
    }

    /// Parses a scoreboard / schedule / summary-header event into a Fixture.
    static func fixture(_ e: JDict, league: LeagueRef) -> Fixture? {
        guard let comp = e.a("competitions").first ?? (e["competitors"] != nil ? e : nil) else { return nil }
        guard let id = e.i("id") ?? comp.i("id"), let date = date(comp.s("date") ?? e.s("date")) else { return nil }
        let cs = comp.a("competitors")
        guard let h = cs.first(where: { $0.s("homeAway") == "home" }) ?? cs.first,
              let a = cs.first(where: { $0.s("homeAway") == "away" }) ?? cs.dropFirst().first,
              let home = team(h.d("team"), winner: h.b("winner")),
              let away = team(a.d("team"), winner: a.b("winner")) else { return nil }
        let st = status(comp.d("status") ?? e.d("status"))
        let showScore = !st.isScheduled
        let venue = comp.d("venue")
        var score = ScoreBreakdown()
        if let hp = h.i("shootoutScore"), let ap = a.i("shootoutScore") { score.penalty = ScorePair(home: hp, away: ap) }
        let lg = league
        TeamDirectory.shared.record(home.id, slug: league.slug)
        TeamDirectory.shared.record(away.id, slug: league.slug)
        return Fixture(id: id, kickoff: date, timestamp: Int(date.timeIntervalSince1970), status: st,
                       referee: nil, venue: venue.map { Venue(id: $0.i("id"), name: $0.s("fullName"), city: $0.d("address")?.s("city")) },
                       league: lg, home: home, away: away,
                       goals: ScorePair(home: showScore ? h.i("score") : nil, away: showScore ? a.i("score") : nil),
                       score: score, attendance: comp.i("attendance"))
    }

    static func scoreboard(_ j: JDict, slug: String) -> [Fixture] {
        let lj = j.a("leagues").first
        let lg = league(slug: slug, name: lj?.s("name"), logo: lj?.a("logos").first?.s("href").flatMap(URL.init(string:)), season: lj?.d("season")?.i("year"))
        if let logo = lg.logo { LeagueCatalog.rememberLogo(slug, logo) }
        return j.a("events").compactMap { fixture($0, league: lg) }
    }

    /// The all-competitions day feed: each event names its league by number inside `uid` ("s:600~l:700~e:…").
    static func dayBoard(_ j: JDict) -> [Fixture] {
        j.a("events").compactMap { e in
            let feedID = e.s("uid")?.split(separator: "~").first { $0.hasPrefix("l:") }.flatMap { Int($0.dropFirst(2)) }
            if let slug = feedID.flatMap(LeagueCatalog.slug(feedID:)) { return fixture(e, league: league(slug: slug, name: nil, logo: nil)) }
            // A competition outside the catalogue: still shown, under the name the feed gives it.
            let name = e.a("competitions").first?.s("altGameNote").flatMap { $0.isEmpty ? nil : $0 } ?? "Other matches"
            return fixture(e, league: LeagueRef(id: leagueID("feed.\(feedID ?? 0)"), name: name))
        }
    }

    static func schedule(_ j: JDict, slug: String) -> [Fixture] {
        j.a("events").compactMap { e in
            let lj = e.d("league")
            let lg = league(slug: slug, name: lj?.s("name"), logo: nil)
            return fixture(e, league: lg)
        }
    }

    // MARK: Match summary

    static func matchCentre(_ j: JDict, fallbackSlug: String) -> MatchCentre? {
        guard let header = j.d("header"), let comp = header.a("competitions").first else { return nil }
        let hl = header.d("league")
        let slug = hl?.s("slug") ?? fallbackSlug
        let lg = league(slug: slug, name: hl?.s("name"), logo: hl?.a("logos").first?.s("href").flatMap(URL.init(string:)))
        let eventID: Any = header["id"] ?? comp["id"] ?? 0
        guard var fx = fixture(["id": eventID, "competitions": [comp]], league: lg) else { return nil }
        let info = j.d("gameInfo")
        if let v = info?.d("venue") { fx.venue = Venue(id: v.i("id"), name: v.s("fullName"), city: v.d("address")?.s("city")) }
        fx.attendance = info?.i("attendance") ?? fx.attendance
        fx.referee = info?.a("officials").sorted { ($0.i("order") ?? 9) < ($1.i("order") ?? 9) }.first?.s("displayName")

        let rosters = j.a("rosters")
        var subbedIn = Set<Int>()
        for r in rosters { for p in r.a("roster") where p.b("subbedIn") == true { if let id = p.d("athlete")?.i("id") { subbedIn.insert(id) } } }

        return PlayerRatings.apply(to: MatchCentre(stale: false, fixture: fx,
                           events: events(j.a("keyEvents"), subbedIn: subbedIn),
                           lineups: rosters.compactMap(lineup),
                           statistics: teamStats(j.d("boxscore"), homeID: fx.home.id),
                           players: matchPlayers(rosters)))
    }

    static func events(_ raw: [JDict], subbedIn: Set<Int>) -> [MatchEvent] {
        var out: [MatchEvent] = []
        for e in raw {
            let type = (e.d("type")?.s("type") ?? "").lowercased()
            let text = (e.d("type")?.s("text") ?? "").lowercased()
            let clockText = e.d("clock")?.s("displayValue") ?? ""
            guard !clockText.isEmpty else { continue } // kickoff / period markers
            let (minute, extra) = parseClock(clockText)
            let people = e.a("participants").compactMap { p -> PersonRef? in
                guard let a = p.d("athlete"), let id = a.i("id") else { return nil }
                return PersonRef(id: id, name: a.s("displayName") ?? "")
            }
            let teamID = e.d("team")?.i("id")
            var kind: String?
            if text.contains("own goal") || type.contains("own-goal") { kind = "ownGoal" }
            else if (text.contains("penalty") && (text.contains("miss") || text.contains("saved"))) { kind = "missedPenalty" }
            else if e.b("scoringPlay") == true { kind = text.contains("penalty") ? "penaltyGoal" : "goal" }
            else if text.contains("red card") || type.contains("red-card") || text.contains("yellow-red") { kind = text.contains("yellow") ? "secondYellow" : "redCard" }
            else if text.contains("yellow card") || type.contains("yellow-card") { kind = "yellowCard" }
            else if text.contains("substitution") { kind = "substitution" }
            else if text.contains("var") || type.contains("var") { kind = "var" }
            guard let kind else { continue }
            var ev = MatchEvent(id: e.s("id") ?? UUID().uuidString, kind: kind, minute: minute ?? 0, extra: extra,
                                clock: extra.map { "\(minute ?? 0)+\($0)'" } ?? "\(minute ?? 0)'", teamId: teamID)
            switch kind {
            case "substitution":
                // Direction comes from the line-up flags (who was subbed IN), not participant order.
                if people.count >= 2 {
                    let inFirst = subbedIn.contains(people[0].id), inSecond = subbedIn.contains(people[1].id)
                    if inFirst != inSecond {
                        ev.playerIn = inFirst ? people[0] : people[1]; ev.playerOut = inFirst ? people[1] : people[0]; ev.directionCertain = true
                    } else { ev.playerIn = people[0]; ev.playerOut = people[1]; ev.directionCertain = false }
                } else { ev.playerIn = people.first; ev.directionCertain = false }
            case "var":
                ev.decision = e.s("text") ?? e.s("shortText"); ev.player = people.first
            default:
                ev.player = people.first
                if kind == "goal", people.count > 1 { ev.assist = people[1] }
            }
            out.append(ev)
        }
        return out.sorted { ($0.minute, $0.extra ?? 0) < ($1.minute, $1.extra ?? 0) }
    }

    // MARK: Line-ups

    /// Line (0 GK … 4 attack) and lateral position (-1 left … 1 right) from ESPN position codes
    /// such as G, LB, CD-L, CD-R, RB, DM, CM-L, AM, LM, LW, F, CF-L.
    static func linePosition(_ abbr: String) -> (line: Int, lateral: Double) {
        let a = abbr.uppercased()
        let core = a.replacingOccurrences(of: "-L", with: "").replacingOccurrences(of: "-R", with: "")
        // Wide roles (LB, RW…) sit outside inside-left/right roles (CD-L, CM-R…).
        let wideLeft: Set<String> = ["LB", "LWB", "LM", "LW", "LAM", "LF"], wideRight: Set<String> = ["RB", "RWB", "RM", "RW", "RAM", "RF"]
        let lateral: Double = wideLeft.contains(core) ? -2 : wideRight.contains(core) ? 2 : a.hasSuffix("-L") ? -1 : a.hasSuffix("-R") ? 1 : 0
        switch core {
        case "G", "GK": return (0, 0)
        case "SW", "CD", "CB", "LB", "RB", "D", "LCB", "RCB": return (1, lateral)
        case "LWB", "RWB", "WB": return (2, lateral)
        case "DM", "CDM": return (2, lateral)
        case "CM", "M", "LM", "RM": return (3, lateral)
        case "AM", "CAM", "LAM", "RAM": return (4, lateral)
        case "LW", "RW", "W": return (5, lateral)
        default: return (6, lateral) // F, CF, ST, SS
        }
    }

    /// Splits starters into pitch rows using the provider's formation string (e.g. "4-2-3-1").
    static func rows(_ starters: [(id: Int, abbr: String, place: Int)], formation: String?) -> [[Int]]? {
        guard starters.count == 11 else { return nil }
        let sorted = starters.sorted {
            let a = linePosition($0.abbr), b = linePosition($1.abbr)
            return a.line != b.line ? a.line < b.line : $0.place < $1.place
        }
        guard let gk = sorted.first, linePosition(gk.abbr).line == 0 else { return nil }
        let counts = (formation ?? "").split(separator: "-").compactMap { Int($0) }
        guard counts.reduce(0, +) == 10 else { return nil }
        var rows: [[Int]] = [[gk.id]]
        var rest = Array(sorted.dropFirst())
        for c in counts {
            let chunk = Array(rest.prefix(c)); rest.removeFirst(min(c, rest.count))
            rows.append(chunk.sorted { linePosition($0.abbr).lateral < linePosition($1.abbr).lateral }.map { $0.id })
        }
        return rows
    }

    static func lineup(_ r: JDict) -> Lineup? {
        guard let team = team(r.d("team")) else { return nil }
        let roster = r.a("roster")
        guard !roster.isEmpty else { return nil }
        func player(_ p: JDict) -> LineupPlayer? {
            guard let a = p.d("athlete"), let id = a.i("id") else { return nil }
            let photo = a.d("headshot")?.s("href").flatMap(URL.init(string:)) ?? headshot(id)
            return LineupPlayer(id: id, name: a.s("displayName") ?? "", number: p.i("jersey"),
                                position: p.d("position")?.s("abbreviation"), grid: nil, photo: photo,
                                rating: nil, minutes: nil, captain: nil)
        }
        let startersRaw = roster.filter { $0.b("starter") == true }
        let starters = startersRaw.compactMap(player)
        let subs = roster.filter { $0.b("starter") != true }.compactMap(player)
        let formation = r.s("formation")
        let rowInput = startersRaw.compactMap { p -> (id: Int, abbr: String, place: Int)? in
            guard let id = p.d("athlete")?.i("id") else { return nil }
            return (id, p.d("position")?.s("abbreviation") ?? "F", p.i("formationPlace") ?? 99)
        }
        return Lineup(kind: "confirmed", team: team, formation: formation, coach: nil,
                      startXI: starters, rows: rows(rowInput, formation: formation), substitutes: subs)
    }

    static func matchPlayers(_ rosters: [JDict]) -> [MatchPlayer] {
        rosters.flatMap { r -> [MatchPlayer] in
            let teamID = r.d("team")?.i("id") ?? 0
            return r.a("roster").compactMap { p in
                guard let a = p.d("athlete"), let id = a.i("id") else { return nil }
                var st: [String: Int] = [:]
                for s in p.a("stats") { if let n = s.s("name") { st[n] = s.i("value") ?? s.i("displayValue") } }
                return MatchPlayer(id: id, name: a.s("displayName") ?? "", teamId: teamID, photo: headshot(id), rating: nil, minutes: nil,
                                   position: p.d("position")?.s("abbreviation"), substitute: p.b("starter") == false,
                                   goals: st["totalGoals"], assists: st["goalAssists"], saves: st["saves"],
                                   shots: ShotStats(total: st["totalShots"], on: st["shotsOnTarget"]),
                                   passes: nil, tackles: nil, duels: nil, dribbles: nil,
                                   fouls: FoulStats(drawn: st["foulsSuffered"], committed: st["foulsCommitted"]),
                                   cards: CardStats(yellow: st["yellowCards"], red: st["redCards"]), offsides: st["offsides"],
                                   ownGoals: st["ownGoals"],
                                   appeared: p.b("starter") == true || p.b("subbedIn") == true || (st["subIns"] ?? 0) > 0)
            }
        }
    }

    static func teamStats(_ box: JDict?, homeID: Int) -> [TeamStat] {
        let teams = box?.a("teams") ?? []
        guard teams.count == 2 else { return [] }
        let home = teams.first { $0.d("team")?.i("id") == homeID } ?? teams[0]
        let away = teams.first { $0.d("team")?.i("id") != homeID } ?? teams[1]
        let awayByName = Dictionary(away.a("statistics").compactMap { s in s.s("name").map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
        let homeByName = Dictionary(home.a("statistics").compactMap { s in s.s("name").map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
        func num(_ d: [String: JDict], _ k: String) -> Double? { d[k]?.s("displayValue").flatMap { Double($0.replacingOccurrences(of: "%", with: "")) } }
        func value(_ d: [String: JDict], _ k: String) -> StatValue { num(d, k).map { .number($0) } ?? .none }
        // The feed rounds percentages to one decimal (0.9), so accuracy is worked out from the counts.
        func pct(_ d: [String: JDict], _ ok: String, _ all: String) -> StatValue {
            guard let a = num(d, ok), let b = num(d, all), b > 0 else { return .none }
            return .text("\(Int((a / b * 100).rounded()))%")
        }
        let plain: [(String, String)] = [
            ("possessionPct", "Ball Possession"), ("totalShots", "Shots"), ("shotsOnTarget", "Shots on target"), ("blockedShots", "Blocked shots"),
            ("wonCorners", "Corners"), ("saves", "Saves"), ("offsides", "Offsides"), ("totalPasses", "Passes"), ("accuratePasses", "Accurate passes"),
            ("totalCrosses", "Crosses"), ("accurateCrosses", "Accurate crosses"), ("accurateLongBalls", "Accurate long balls"),
            ("effectiveTackles", "Tackles won"), ("interceptions", "Interceptions"), ("totalClearance", "Clearances"),
            ("foulsCommitted", "Fouls"), ("yellowCards", "Yellow cards"), ("redCards", "Red cards")]
        var out: [TeamStat] = []
        for (k, label) in plain where homeByName[k] != nil || awayByName[k] != nil {
            out.append(TeamStat(type: label, home: value(homeByName, k), away: value(awayByName, k), key: k))
            if k == "accuratePasses", homeByName["totalPasses"] != nil {
                out.append(TeamStat(type: "Pass accuracy", home: pct(homeByName, k, "totalPasses"), away: pct(awayByName, k, "totalPasses"), key: "passAccuracy"))
            }
        }
        return out
    }

    // MARK: Extras from the same summary payload

    static func extras(_ j: JDict, fixture f: Fixture, country: String) -> MatchExtras {
        // Head-to-head
        let h2hEvents = (j.a("headToHeadGames").first?.a("events") ?? []) + j.a("seasonseries").flatMap { $0.a("events") }
        var seen = Set<Int>()
        let h2h: [Fixture] = h2hEvents.compactMap { e in
            guard let id = e.i("id"), id != f.id, seen.insert(id).inserted, let d = date(e.s("date") ?? e.s("gameDate")) else { return nil }
            let cs = e.a("competitors")
            guard let h = cs.first(where: { $0.s("homeAway") == "home" }), let a = cs.first(where: { $0.s("homeAway") == "away" }),
                  let ht = team(h.d("team"), winner: h.b("winner")), let at = team(a.d("team"), winner: a.b("winner")) else { return nil }
            let lg = LeagueRef(id: f.league.id, name: e.s("competitionName") ?? f.league.name, slug: f.league.slug)
            return Fixture(id: id, kickoff: d, timestamp: Int(d.timeIntervalSince1970),
                           status: MatchStatus(code: "STATUS_FULL_TIME", phase: "fullTime", label: "Full-time", isLive: false, isFinished: true),
                           league: lg, home: ht, away: at, goals: ScorePair(home: h.i("score"), away: a.i("score")))
        }

        // Recent form
        func form(_ teamID: Int) -> [FormItem] {
            let block = j.a("lastFiveGames").first { $0.d("team")?.i("id") == teamID }
            return (block?.a("events") ?? []).compactMap { e in
                guard let id = e.i("id"), let r = e.s("gameResult"), let opp = team(e.d("opponent")), let d = date(e.s("gameDate")) else { return nil }
                return FormItem(fixtureId: id, result: r, score: e.s("score") ?? "", opponent: opp, kickoff: d)
            }
        }

        // Odds (US moneyline → decimal)
        var board: OddsBoard?
        let odds = j.a("odds").isEmpty ? j.a("pickcenter") : j.a("odds")
        let books: [Bookmaker] = odds.enumerated().compactMap { idx, o in
            func dec(_ x: JDict?) -> Double? {
                guard let ml = x?.dbl("moneyLine") ?? x?.d("current")?.d("moneyLine")?.dbl("american") else { return nil }
                return ml > 0 ? 1 + ml / 100 : 1 + 100 / abs(ml)
            }
            var markets: [OddsMarket] = []
            if let h = dec(o.d("homeTeamOdds")), let a = dec(o.d("awayTeamOdds")) {
                var outs = [OddsOutcome(label: "Home", price: h)]
                if let d = dec(o.d("drawOdds")) { outs.append(OddsOutcome(label: "Draw", price: d)) }
                outs.append(OddsOutcome(label: "Away", price: a))
                markets.append(OddsMarket(key: "1X2", name: "Match Winner", outcomes: outs))
            }
            if let ou = o.dbl("overUnder") {
                markets.append(OddsMarket(key: "Total goals line", name: "Over/Under", outcomes: [OddsOutcome(label: "Line", price: ou)]))
            }
            guard !markets.isEmpty else { return nil }
            return Bookmaker(id: idx, name: o.d("provider")?.s("name") ?? "Bookmaker", markets: markets)
        }
        if !books.isEmpty { board = OddsBoard(live: false, updatedAt: nil, bookmakers: books) }

        // Commentary (newest first)
        let commentary: [CommentaryItem] = j.a("commentary").compactMap { c in
            guard let text = c.s("text"), !text.isEmpty else { return nil }
            let (m, x) = parseClock(c.d("time")?.s("displayValue") ?? "")
            let ptype = (c.d("play")?.d("type")?.s("text") ?? "").lowercased()
            return CommentaryItem(minute: m ?? 0, extra: x, text: text, important: !ptype.isEmpty, goal: ptype.contains("goal"))
        }.reversed()

        // Table rows from the embedded standings (if present)
        let table = standings(j.d("standings") ?? [:])

        return MatchExtras(headToHead: h2h, injuries: [], odds: OddsBundle(preMatch: board, live: nil),
                           table: table, tableRows: table.flatMap { $0 }.filter { [f.home.id, f.away.id].contains($0.team.id) },
                           form: FormPair(home: form(f.home.id), away: form(f.away.id)),
                           weather: nil, broadcast: Broadcasts.info(for: f, country: country, espnBroadcasts: j.a("broadcasts")),
                           commentary: commentary.isEmpty ? nil : Array(commentary),
                           capabilities: Capabilities(commentary: !commentary.isEmpty, heatmaps: false, predictedLineups: false))
    }

    // MARK: Standings

    static func standings(_ j: JDict) -> [[StandingRow]] {
        var groups: [JDict] = j.a("children")
        if groups.isEmpty { groups = j.a("groups") }
        if groups.isEmpty, j["standings"] != nil || j["entries"] != nil { groups = [j] }
        return groups.compactMap { g in
            let entries = g.d("standings")?.a("entries") ?? g.a("entries")
            let rows: [StandingRow] = entries.compactMap { e in
                guard let t = team(e.d("team")) else { return nil }
                var st: [String: Int] = [:]
                for s in e.a("stats") { if let n = s.s("name") { st[n] = s.i("value") } }
                return StandingRow(rank: st["rank"] ?? 0, team: t, points: st["points"] ?? 0, goalsDiff: st["pointDifferential"] ?? 0,
                                   group: g.s("name"), form: nil, description: e.d("note")?.s("description"),
                                   played: st["gamesPlayed"] ?? 0, win: st["wins"] ?? 0, draw: st["ties"] ?? 0, lose: st["losses"] ?? 0,
                                   goalsFor: st["pointsFor"], goalsAgainst: st["pointsAgainst"])
            }.sorted { $0.rank < $1.rank }
            return rows.isEmpty ? nil : rows
        }
    }

    // MARK: Players

    static func player(_ j: JDict) -> PlayerDetail? {
        guard let a = j.d("athlete"), let id = a.i("id") else { return nil }
        let teamRef = team(a.d("team"))
        let summary = a.d("statsSummary")
        var st: [String: (Int?, String?)] = [:]
        for s in summary?.a("statistics") ?? [] { if let n = s.s("name") { st[n] = (s.i("value"), s.s("displayValue")) } }
        var seasons: [PlayerSeason] = []
        if let summary, !st.isEmpty {
            // "29 (2)" = 29 starts, 2 sub appearances
            let startsSubs = st["starts-subIns"]?.1 ?? ""
            let nums = startsSubs.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            let starts = nums.first, subs = nums.count > 1 ? nums[1] : 0
            let lg = LeagueRef(id: 0, name: summary.s("displayName") ?? "Season", slug: nil)
            seasons.append(PlayerSeason(team: teamRef, league: lg, position: a.d("position")?.s("displayName"), number: a.i("jersey"),
                                        appearances: starts.map { $0 + subs }, starts: starts, minutes: nil, rating: nil,
                                        goals: st["totalGoals"]?.0, assists: st["goalAssists"]?.0, conceded: st["goalsConceded"]?.0,
                                        saves: st["saves"]?.0, yellow: st["yellowCards"]?.0, red: st["redCards"]?.0,
                                        shots: ShotStats(total: st["totalShots"]?.0, on: st["shotsOnTarget"]?.0)))
        }
        if let t = teamRef, let slug = a.d("team")?.s("slug") { TeamDirectory.shared.record(t.id, slug: slug) }
        let profile = PlayerProfile(id: id, name: a.s("displayName") ?? "", firstName: a.s("firstName"), lastName: a.s("lastName"),
                                    birthDate: a.s("displayDOB"), birthPlace: a.s("displayBirthPlace"), age: a.i("age"),
                                    nationality: a.s("citizenship"), height: a.s("displayHeight"), weight: a.s("displayWeight"),
                                    injured: (a.a("injuries").isEmpty ? nil : true), photo: a.d("headshot")?.s("href").flatMap(URL.init(string:)) ?? headshot(id),
                                    position: a.d("position")?.s("displayName"), number: a.i("jersey"), seasons: seasons)
        return PlayerDetail(player: profile, availableSeasons: [], career: teamRef.map { [CareerEntry(team: $0, seasons: [])] } ?? [], transfers: [])
    }

    // MARK: Search

    static func search(_ j: JDict) -> SearchResults {
        var items: [JDict] = []
        for r in j.a("results") {
            let contents = r.a("contents")
            if contents.isEmpty { items.append(r) } else { items += contents.map { var c = $0; c["type"] = c["type"] ?? r["type"]; return c } }
        }
        items = items.filter { ($0.s("sport") ?? "soccer") == "soccer" }
        func uidPart(_ uid: String?, _ key: String) -> Int? {
            uid?.split(separator: "~").first { $0.hasPrefix("\(key):") }.flatMap { Int($0.dropFirst(key.count + 1)) }
        }
        func img(_ x: JDict) -> URL? { (x.d("image")?.s("default") ?? x.s("image")).flatMap(URL.init(string:)) }
        var players: [SearchPlayer] = [], teams: [SearchTeam] = [], leagues: [SearchLeague] = []
        for x in items {
            let type = x.s("type") ?? ""
            let name = x.s("displayName") ?? ""
            if type == "player", let id = uidPart(x.s("uid"), "a") {
                players.append(SearchPlayer(id: id, name: name, nationality: x.s("subtitle"), position: x.s("description"), photo: headshot(id)))
            } else if type == "team", let id = uidPart(x.s("uid"), "t") {
                let slug = x.s("defaultLeagueSlug")
                let national = slug.map { LeagueCatalog.isInternational($0) } ?? false
                if let slug { TeamDirectory.shared.record(id, slug: slug, national: national) }
                teams.append(SearchTeam(id: id, name: name, country: x.s("subtitle"), national: national, logo: img(x) ?? teamLogo(id)))
            } else if type == "league", let slug = x.s("defaultLeagueSlug") ?? x.s("slug") {
                leagues.append(SearchLeague(id: leagueID(slug), name: name, type: nil, logo: img(x), country: x.s("subtitle")))
                LeagueCatalog.rememberSearch(slug: slug, name: name)
            }
        }
        // Competitions from the local catalogue too (ESPN search rarely returns leagues).
        let q = (j["_query"] as? String ?? "").lowercased()
        if !q.isEmpty {
            for e in LeagueCatalog.all where e.name.lowercased().contains(q) || e.country.lowercased().contains(q) {
                if !leagues.contains(where: { $0.id == leagueID(e.slug) }) {
                    leagues.append(SearchLeague(id: leagueID(e.slug), name: e.name, type: e.isCup ? "Cup" : "League", logo: LeagueCatalog.logo(e.slug), country: e.country))
                }
            }
        }
        return SearchResults(teams: teams, leagues: leagues, players: players)
    }

    // MARK: Teams

    static func leagueTeams(_ j: JDict, slug: String) -> [SearchTeam] {
        let teams = j.a("sports").first?.a("leagues").first?.a("teams") ?? []
        let national = LeagueCatalog.isInternational(slug)
        return teams.compactMap { w in
            guard let t = team(w.d("team")) else { return nil }
            TeamDirectory.shared.record(t.id, slug: slug, national: national)
            return SearchTeam(id: t.id, name: t.name, country: w.d("team")?.s("location"), national: national, logo: t.logo)
        }.sorted { $0.name < $1.name }
    }

    static func squad(_ j: JDict) -> [SquadPlayer] {
        var athletes = j.a("athletes")
        if let first = athletes.first, first["items"] != nil { athletes = athletes.flatMap { $0.a("items") } }
        return athletes.compactMap { a in
            guard let id = a.i("id") else { return nil }
            let pos = a.d("position")?.s("displayName") ?? a.d("position")?.s("name")
            let normalized: String? = {
                switch pos?.lowercased() {
                case .some(let p) where p.contains("goal"): return "Goalkeeper"
                case .some(let p) where p.contains("def"): return "Defender"
                case .some(let p) where p.contains("mid"): return "Midfielder"
                case .some: return "Attacker"
                case .none: return nil
                }
            }()
            return SquadPlayer(id: id, name: a.s("displayName") ?? "", age: a.i("age"), number: a.i("jersey"), position: normalized,
                               photo: a.d("headshot")?.s("href").flatMap(URL.init(string:)) ?? headshot(id))
        }
    }

    // MARK: News

    static func news(_ j: JDict) -> [NewsArticle] {
        j.a("articles").compactMap { a in
            guard let headline = a.s("headline"), let link = a.d("links")?.d("web")?.s("href").flatMap(URL.init(string:)) else { return nil }
            let summary = a.s("description") ?? ""
            return NewsArticle(id: link.absoluteString, headline: headline, summary: summary,
                               image: a.a("images").first?.s("url").flatMap(URL.init(string:)), url: link,
                               publisher: a.s("byline").map { "ESPN · \($0)" } ?? "ESPN", publishedAt: date(a.s("published")),
                               kind: NewsClassifier.classify(headline, summary))
        }
    }
}

// MARK: - Team → league directory (persisted, shared with widgets)

final class TeamDirectory: @unchecked Sendable {
    static let shared = TeamDirectory()
    private let lock = NSLock()
    private var map: [String: String]
    private var nationals: Set<String>
    private var dirty = false
    private let key = "pp.teamdir.v1", natKey = "pp.teamdir.nat.v1"

    private init() {
        map = AppGroup.defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        nationals = Set(AppGroup.defaults.stringArray(forKey: natKey) ?? [])
    }

    /// Prefers domestic league slugs (e.g. esp.1) over cups/continental ones for a club.
    func record(_ teamID: Int, slug: String?, national: Bool? = nil) {
        guard let slug, slug != "all", !slug.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        let k = String(teamID)
        let isLeague = LeagueCatalog.entry(slug).map { !$0.isCup } ?? false
        if map[k] == nil || (isLeague && !(LeagueCatalog.entry(map[k]!).map { !$0.isCup } ?? false)) {
            if map[k] != slug { map[k] = slug; dirty = true }
        }
        if national == true || LeagueCatalog.isInternational(slug) && national != false { if nationals.insert(k).inserted { dirty = true } }
    }

    func slug(for teamID: Int) -> String? { lock.lock(); defer { lock.unlock() }; return map[String(teamID)] }
    func isNational(_ teamID: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return nationals.contains(String(teamID)) }

    func persist() {
        lock.lock(); defer { lock.unlock() }
        guard dirty else { return }
        AppGroup.defaults.set(map, forKey: key)
        AppGroup.defaults.set(Array(nationals), forKey: natKey)
        dirty = false
    }
}

enum NewsClassifier {
    static let speculation = try! NSRegularExpression(pattern: "\\b(rumou?rs?|gossip|linked|target(s|ing)?|eye(s|ing)?|consider(s|ing)?|could|set to|in talks|talks|interest(ed)? in|monitor(s|ing)?|keen on|bid for|weigh(s|ing)? up|reportedly)\\b", options: .caseInsensitive)
    static let confirmed = try! NSRegularExpression(pattern: "\\b(confirm(s|ed)?|sign(s|ed)|announce(s|d)?|completes?|official(ly)?|appoint(s|ed))\\b", options: .caseInsensitive)
    static func classify(_ headline: String, _ summary: String = "") -> String {
        let h = NSRange(headline.startIndex..., in: headline)
        if confirmed.firstMatch(in: headline, range: h) != nil && !headline.contains("?") { return "report" }
        let text = headline + " " + summary
        return speculation.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil ? "speculation" : "report"
    }
}
