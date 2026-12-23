import Foundation

enum WidgetSchedule {
    /// Live + future fixtures by kick-off. "Upcoming" uses the provider status, and a fixture is
    /// dropped only once its kick-off is well in the past AND the provider no longer says it's live.
    static func selectUpcoming(_ fixtures: [Fixture], now: Date = .now, count: Int) -> [Fixture] {
        var seen = Set<Int>()
        return fixtures
            .filter { $0.status.isLive || ($0.status.isScheduled && $0.kickoff > now.addingTimeInterval(-2 * 3600)) }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.kickoff < $1.kickoff }
            .prefix(count).map { $0 }
    }

    /// Refresh cadence that stays within WidgetKit's daily budget while catching kick-offs:
    /// live → 5 min; kick-off within 3h → at kick-off (or 30 min, whichever first); otherwise 2h.
    static func nextRefresh(for fixtures: [Fixture], now: Date = .now) -> Date {
        if fixtures.contains(where: { $0.status.isLive }) { return now.addingTimeInterval(300) }
        if let next = fixtures.first(where: { $0.kickoff > now }) {
            let until = next.kickoff.timeIntervalSince(now)
            if until < 3 * 3600 { return min(next.kickoff.addingTimeInterval(60), now.addingTimeInterval(1800)) }
        }
        return now.addingTimeInterval(2 * 3600)
    }

    /// Fallback when offline: last saved list, minus anything that has already started per the clock.
    /// (Old fixtures are dropped, but nothing is ever *promoted* to live without the provider saying so.)
    static func pruneForOffline(_ list: [Fixture], now: Date = .now) -> [Fixture] {
        list.filter { $0.status.isLive || $0.kickoff > now.addingTimeInterval(-2 * 3600) }
    }

}
