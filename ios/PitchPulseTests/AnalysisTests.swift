import XCTest
@testable import PitchPulse

final class AnalysisTests: XCTestCase {
    private let home = TeamRef(id: 1, name: "Reds"), away = TeamRef(id: 2, name: "Blues")

    private func match(_ h: Int, _ a: Int, events: [MatchEvent] = [], stats: [TeamStat] = [], finished: Bool = true) -> MatchCentre {
        let st = MatchStatus(code: "x", phase: finished ? "fullTime" : "secondHalf", label: "", isLive: !finished, isFinished: finished)
        let f = Fixture(id: 9, kickoff: .now, timestamp: 0, status: st, league: LeagueRef(id: 1, name: "L", slug: "eng.1"), home: home, away: away, goals: ScorePair(home: h, away: a))
        return MatchCentre(stale: false, fixture: f, events: events, lineups: [], statistics: stats, players: [])
    }
    private func goal(_ team: Int, _ min: Int, kind: String = "goal") -> MatchEvent {
        MatchEvent(id: "\(team)-\(min)", kind: kind, minute: min, clock: "\(min)'", teamId: team, player: PersonRef(id: min, name: "Player \(min)"))
    }
    private func stat(_ k: String, _ h: Double, _ a: Double) -> TeamStat { TeamStat(type: k, home: .number(h), away: .number(a), key: k) }

    func testComebackHeadline() throws {
        let r = try XCTUnwrap(MatchAnalysis.report(match(2, 1, events: [goal(2, 10), goal(1, 50), goal(1, 80)])))
        XCTAssertEqual(r.headline, "Reds come from behind to beat Blues")
    }
    func testOwnGoalFiledUnderEitherSideStillAddsUp() throws {
        for team in [1, 2] {
            let t = try XCTUnwrap(MatchAnalysis.goalTimeline(match(1, 0, events: [goal(team, 30, kind: "ownGoal")])))
            XCTAssertTrue(t[0].forHome)
        }
    }
    func testNoTimelineClaimsWhenEventsDisagreeWithScore() {
        XCTAssertNil(MatchAnalysis.goalTimeline(match(3, 0, events: [goal(1, 10)])))
    }
    func testStrengthsAndWeaknessesComeFromStats() throws {
        let r = try XCTUnwrap(MatchAnalysis.report(match(0, 2, stats: [stat("totalShots", 18, 6), stat("shotsOnTarget", 3, 4), stat("possessionPct", 66, 34)])))
        XCTAssertTrue(r.home.weaknesses.contains { $0.title == "Wasteful in front of goal" })
        XCTAssertTrue(r.home.weaknesses.contains { $0.title == "Possession without threat" })
        XCTAssertTrue(r.away.strengths.contains { $0.title == "Clinical finishing" })
    }
    func testNoStatsMeansNoInventedStats() throws {
        let r = try XCTUnwrap(MatchAnalysis.report(match(1, 1)))
        XCTAssertFalse(r.hasStats)
        XCTAssertTrue(r.summary.isEmpty)
    }
    func testPredictionAddsUpAndFavoursStrongerSide() throws {
        let f = match(0, 0).fixture
        let strong = Array(repeating: Predictor.Result(scored: 3, conceded: 0), count: 6), weak = Array(repeating: Predictor.Result(scored: 0, conceded: 2), count: 6)
        let p = try XCTUnwrap(Predictor.predict(f, homeRecent: strong, awayRecent: weak))
        XCTAssertEqual(p.home + p.draw + p.away, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(p.home, 0.7)
        XCTAssertGreaterThan(p.likelyScore.home!, p.likelyScore.away!)
        XCTAssertTrue(p.lowConfidence)
        XCTAssertNil(Predictor.predict(f, homeRecent: [], awayRecent: []), "no data → no prediction")
    }
    func testRatings() throws {
        func p(_ pos: String, goals: Int = 0, red: Int = 0, appeared: Bool = true) -> MatchPlayer {
            MatchPlayer(id: 1, name: "", teamId: 1, position: pos, substitute: false, goals: goals, cards: CardStats(yellow: 0, red: red), appeared: appeared)
        }
        let two = try XCTUnwrap(PlayerRatings.rate(p("F", goals: 2), conceded: 0, scored: 2, finished: true))
        let red = try XCTUnwrap(PlayerRatings.rate(p("CM", red: 1), conceded: 2, scored: 0, finished: true))
        XCTAssertGreaterThan(two, 8); XCTAssertLessThan(red, 5.5)
        XCTAssertNil(PlayerRatings.rate(p("F", appeared: false), conceded: 0, scored: 0, finished: true))
    }
    /// The big six competitions in every default country, plus gaps we deliberately leave unclaimed.
    func testWhereToWatchInEachCountry() {
        let d = ESPN.date("2026-12-26T15:00Z")!
        func names(_ slug: String, _ c: String) -> [String] { Broadcasts.rightsFor(slug: slug, country: c, on: d).flatMap(\.watch).map(\.name) }
        for c in Preferences.defaultTVCountries {
            for slug in ["eng.1", "esp.1", "ita.1", "ger.1", "uefa.champions"] { XCTAssertEqual(Broadcasts.rightsFor(slug: slug, country: c, on: d).count, 1, "\(slug) \(c)") }
        }
        XCTAssertEqual(names("eng.1", "US"), ["Peacock"]); XCTAssertEqual(names("eng.1", "IL"), ["Sport 1"])
        XCTAssertEqual(names("esp.1", "GB"), ["Premier Sports", "Disney+"]); XCTAssertEqual(names("esp.1", "IL"), ["ONE"])
        XCTAssertEqual(names("eng.1", "ES"), ["DAZN"]); XCTAssertEqual(names("eng.1", "PL"), ["CANAL+"])
        XCTAssertTrue(names("fra.1", "IL").isEmpty); XCTAssertTrue(names("ksa.1", "GB").isEmpty)
        var p = Preferences(); p.broadcastCountry = "ES"
        XCTAssertEqual(p.watchCountries, ["ES", "BH", "US", "IL", "GB", "PL"])
    }
    func testBahrainRights() {
        let d = ESPN.date("2026-12-26T15:00Z")!
        XCTAssertEqual(Broadcasts.rightsFor(slug: "eng.1", country: "BH", on: d).first?.watch.first?.name, "TOD")
        XCTAssertEqual(Broadcasts.rightsFor(slug: "ksa.1", country: "BH", on: d).first?.watch.first?.free, true)
        XCTAssertTrue(Broadcasts.rightsFor(slug: "eng.fa", country: "BH", on: d).isEmpty, "unverified → not claimed")
        XCTAssertTrue(Broadcasts.rightsFor(slug: "ita.1", country: "BH", on: ESPN.date("2029-01-01T00:00Z")!).isEmpty, "expired")
    }
}

extension LiveDataTests {
    /// Everton 2–0 Southampton: 13 shots to 6, checked against ESPN.
    func testAnalysisOnRealMatch() async throws {
        let mc = try await APIClient.shared.matchCentre(704645)
        let r = try XCTUnwrap(MatchAnalysis.report(mc))
        XCTAssertTrue(r.hasStats)
        XCTAssertTrue(r.summary.joined().contains("13 to 6"), r.summary.joined(separator: " "))
        XCTAssertTrue(r.home.strengths.contains { $0.title == "Clean sheet" } || r.home.strengths.count == 3)
        XCTAssertTrue(mc.lineups.flatMap(\.startXI).allSatisfy { $0.rating != nil })
        print("ANALYSIS|", r.headline, "|", r.summary, "|", r.home.strengths.map(\.title), r.home.weaknesses.map(\.title), "|", r.away.strengths.map(\.title), r.away.weaknesses.map(\.title))
    }
    func testRealNextFixturePrediction() async throws {
        let next = try await APIClient.shared.leagueUpcoming(ESPN.leagueID("eng.1"), count: 8).first { $0.status.isScheduled }
        guard let next else { throw XCTSkip("no scheduled league fixture") }
        let result = await APIClient.shared.prediction(for: next)
        let p = try XCTUnwrap(result)
        XCTAssertEqual(p.home + p.draw + p.away, 1, accuracy: 0.0001)
        print("PREDICTION|", next.home.name, p.home, p.draw, p.away, next.away.name, p.likelyScore, p.basis)
    }

    /// Boxing Day 2026 as seen from Bahrain: every match in one go, filed under the right competition.
    func testDayFeedCoversAllCompetitions() async throws {
        let bh = TimeZone(identifier: "Asia/Bahrain")!
        let day = ESPN.date("2026-12-26T12:00Z")!
        let list = try await APIClient.shared.fixtures(on: day, timeZone: bh)
        XCTAssertGreaterThan(list.count, 40)
        XCTAssertEqual(list.filter { $0.league.slug == "eng.1" }.count, 7)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = bh
        XCTAssertTrue(list.allSatisfy { cal.isDate($0.kickoff, inSameDayAs: day) })
        print("PREDICTION| day", list.count, Set(list.map(\.league.name)).sorted())
    }
    func testTablesTeamsAndNews() async throws {
        let t = try await APIClient.shared.standings(slug: "eng.1")
        XCTAssertEqual(t.groups.first?.count, 20)
        XCTAssertGreaterThan(t.groups.first?.first?.goalsFor ?? 0, 0)
        let a = try await APIClient.shared.team(359)
        XCTAssertEqual(a.team.name, "Arsenal")
        XCTAssertFalse(a.squad.isEmpty); XCTAssertFalse(a.recent.isEmpty); XCTAssertFalse(a.upcoming.isEmpty)
        XCTAssertNotNil(a.recent.first?.goals.home)
        let sa = try await APIClient.shared.leagueUpcoming(ESPN.leagueID("ksa.1"), count: 3)
        XCTAssertFalse(sa.isEmpty)
        let news = try await APIClient.shared.news(myClub: a.team.ref, teams: [], players: [], leagues: [])
        XCTAssertGreaterThan(news.count, 5)
        print("PREDICTION| squad", a.squad.count, "news", Set(news.map { String($0.publisher.prefix(12)) }), "KSA", sa.map { "\($0.home.name) v \($0.away.name)" })
    }

    /// Every match in the channel file must be a real ESPN fixture, or its channel would never show.
    func testChannelFileMatchesRealFixtures() async throws {
        let raw = await APIClient.shared.channelGuide()
        let guide = try XCTUnwrap(raw)
        XCTAssertFalse(guide.matches.isEmpty)
        var byDay: [String: [Fixture]] = [:]
        for m in guide.matches {
            if byDay[m.date] == nil { byDay[m.date] = try await APIClient.shared.fixtures(on: ESPN.date(m.date + "T12:00Z")!, timeZone: TimeZone(identifier: "UTC")!) }
            let hit = byDay[m.date]?.first { ChannelGuide.key($0.home.name) == ChannelGuide.key(m.home) && ChannelGuide.key($0.away.name) == ChannelGuide.key(m.away) }
            let f = try XCTUnwrap(hit, "\(m.home) v \(m.away)")
            XCTAssertEqual(guide.channels(for: f), m.channels)
            // Spurs v Bournemouth and the other Saturday 3pm games: blacked out. The televised ones: not.
            XCTAssertEqual(Broadcasts.ukBlackout(f), m.channels["GB"] == nil, "\(m.home) v \(m.away)")
        }
    }
}
