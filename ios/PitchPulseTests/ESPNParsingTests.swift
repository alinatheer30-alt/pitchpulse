import XCTest
@testable import PitchPulse

/// Offline tests: parsing rules on small payloads shaped like ESPN's responses.
final class ESPNParsingTests: XCTestCase {
    private func obj(_ s: String) -> JDict { try! JSONSerialization.jsonObject(with: Data(s.utf8)) as! JDict }

    func testLiveStatusComesFromProviderStateNotClock() {
        // Kick-off "in the future" by the clock, but the provider says the match is in progress.
        let future = ISO8601DateFormatter().string(from: Date().addingTimeInterval(3600))
        let e = obj("""
        {"id":"1","date":"\(future)","competitions":[{"date":"\(future)","status":{"displayClock":"23'","type":{"name":"STATUS_FIRST_HALF","state":"in","shortDetail":"23'"}},
         "competitors":[{"homeAway":"home","score":"1","team":{"id":"482","displayName":"Portugal"}},{"homeAway":"away","score":"0","team":{"id":"475","displayName":"Ireland"}}]}]}
        """)
        let f = ESPN.fixture(e, league: ESPN.league(slug: "fifa.worldq.uefa", name: nil, logo: nil))!
        XCTAssertTrue(f.status.isLive)
        XCTAssertEqual(f.status.shortLabel, "23'")
        XCTAssertEqual(f.goals.home, 1)
    }

    func testStatusMapping() {
        func st(_ name: String, _ state: String) -> MatchStatus { ESPN.status(["type": ["name": name, "state": state]]) }
        XCTAssertEqual(st("STATUS_HALFTIME", "in").shortLabel, "HT")
        XCTAssertTrue(st("STATUS_HALFTIME", "in").isLive)
        XCTAssertEqual(st("STATUS_FULL_TIME", "post").shortLabel, "FT")
        XCTAssertTrue(st("STATUS_FINAL_PEN", "post").isFinished)
        XCTAssertFalse(st("STATUS_POSTPONED", "post").isFinished)
        XCTAssertEqual(st("STATUS_POSTPONED", "post").shortLabel, "PST")
        XCTAssertTrue(st("STATUS_SCHEDULED", "pre").isScheduled)
        XCTAssertEqual(ESPN.parseClock("45'+2'").0, 45)
        XCTAssertEqual(ESPN.parseClock("45'+2'").1, 2)
    }

    func testFormationRowsFromPositions() {
        let starters: [(id: Int, abbr: String, place: Int)] = [
            (1, "G", 1), (2, "RB", 2), (3, "CD-R", 5), (4, "CD-L", 6), (5, "LB", 3),
            (6, "DM", 4), (7, "CM-R", 8), (8, "CM-L", 7), (9, "RW", 9), (10, "F", 10), (11, "LW", 11)]
        let rows = ESPN.rows(starters, formation: "4-3-3")!
        XCTAssertEqual(rows.map(\.count), [1, 4, 3, 3])
        XCTAssertEqual(rows[1], [5, 4, 3, 2], "defenders ordered left → right")
        XCTAssertEqual(rows[3], [11, 10, 9])
        XCTAssertNil(ESPN.rows(starters, formation: nil), "no formation → list view, not a guessed pitch")
    }

    func testSubstitutionDirectionUsesLineupFlags() {
        let ke = [obj("""
        {"id":"9","type":{"type":"substitution","text":"Substitution"},"clock":{"displayValue":"60'"},"team":{"id":"1"},
         "participants":[{"athlete":{"id":"100","displayName":"Starter"}},{"athlete":{"id":"200","displayName":"Bench"}}]}
        """)]
        let e = ESPN.events(ke, subbedIn: [200])
        XCTAssertEqual(e.first?.playerIn?.name, "Bench")
        XCTAssertEqual(e.first?.playerOut?.name, "Starter")
        XCTAssertEqual(e.first?.directionCertain, true)
    }

    func testWidgetNeverShowsPastFixtureAsNext() {
        let lg = ESPN.league(slug: "esp.1", name: "LaLiga", logo: nil)
        func fx(_ id: Int, _ offset: TimeInterval, _ name: String, _ state: String) -> Fixture {
            let d = ISO8601DateFormatter().string(from: Date().addingTimeInterval(offset))
            return ESPN.fixture(obj("""
            {"id":"\(id)","date":"\(d)","competitions":[{"date":"\(d)","status":{"type":{"name":"\(name)","state":"\(state)"}},
             "competitors":[{"homeAway":"home","team":{"id":"83","displayName":"Barcelona"}},{"homeAway":"away","team":{"id":"86","displayName":"Real Madrid"}}]}]}
            """), league: lg)!
        }
        // Stale "pre" fixture from weeks ago (seen in real ESPN schedule data) must not be "next".
        let list = [fx(1, -30 * 86400, "STATUS_SCHEDULED", "pre"), fx(2, 10 * 86400, "STATUS_SCHEDULED", "pre"), fx(3, 3 * 86400, "STATUS_SCHEDULED", "pre")]
        XCTAssertEqual(WidgetSchedule.selectUpcoming(list, count: 2).map(\.id), [3, 2])
    }
}

/// Online tests against REAL ESPN data (run on your Mac or in CI with internet).
final class LiveDataTests: XCTestCase {
    /// Everton 2–0 Southampton, 18 May 2025 — values checked by hand against ESPN.
    func testRealFinishedMatchParsesCorrectly() async throws {
        let mc = try await APIClient.shared.matchCentre(704645, force: true)
        XCTAssertEqual(mc.fixture.home.name, "Everton")
        XCTAssertEqual(mc.fixture.away.name, "Southampton")
        XCTAssertEqual(mc.fixture.goals.home, 2)
        XCTAssertEqual(mc.fixture.goals.away, 0)
        XCTAssertTrue(mc.fixture.status.isFinished)
        XCTAssertEqual(mc.fixture.attendance, 39201)
        XCTAssertEqual(mc.fixture.referee, "Michael Oliver")
        let first = try XCTUnwrap(mc.events.first { $0.isGoal })
        XCTAssertEqual(first.player?.name, "Iliman Ndiaye")
        XCTAssertEqual(first.minute, 6)
        XCTAssertEqual(mc.lineups.count, 2)
        XCTAssertEqual(mc.lineups.first?.startXI.count, 11)
        let pickford = mc.lineups.flatMap(\.startXI).first { $0.name == "Jordan Pickford" }
        XCTAssertEqual(pickford?.id, 159443, "portrait ID belongs to the right player")
    }

    func testBarcelonaNextFixtureIsBarcelonas() async throws {
        let next = try await APIClient.shared.teamUpcoming(83, count: 1)
        if let f = next.first {
            XCTAssertTrue([f.home.id, f.away.id].contains(83))
            XCTAssertTrue(f.status.isScheduled || f.status.isLive)
        }
    }

    func testLeagueWidgetFeedReturnsFutureFixtures() async throws {
        let list = try await APIClient.shared.leagueUpcoming(ESPN.leagueID("eng.1"), count: 5)
        XCTAssertTrue(list.allSatisfy { $0.status.isLive || $0.kickoff > Date().addingTimeInterval(-7200) })
    }

    func testSearchFindsPlayersAndOpensCorrectProfile() async throws {
        let r = try await APIClient.shared.search("messi")
        let messi = try XCTUnwrap(r.players.first { $0.name == "Lionel Messi" })
        XCTAssertEqual(messi.id, 45843)
        let p = try await APIClient.shared.player(messi.id)
        XCTAssertEqual(p.player.id, 45843)
        XCTAssertEqual(p.player.name, "Lionel Messi")
    }
}
