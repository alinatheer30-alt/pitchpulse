#if DEBUG
import SwiftUI

/// Lets the automated build open a given screen for screenshots. Not in release builds,
/// and does nothing unless PP_SHOT is set by the test machine.
@MainActor
enum DebugLaunch {
    private static var env: [String: String] { ProcessInfo.processInfo.environment }
    static var matchTab: MatchTab? {
        switch env["PP_MATCHTAB"] {
        case "analysis": return .analysis
        case "stats": return .stats
        case "lineups": return .lineups
        case "tv": return .tv
        default: return nil
        }
    }
    static func apply() {
        guard env["PP_SHOT"] != nil else { return }
        let m = AppModel.shared
        let club = TeamRef(id: 359, name: "Arsenal", logo: ESPN.teamLogo(359))
        TeamDirectory.shared.record(359, slug: "eng.1", national: false)
        var p = m.prefs
        p.onboarded = true; p.myClub = club; p.timeZoneID = "Asia/Bahrain"
        p.teams = [FollowedTeam(team: club, national: false, alerts: TeamAlert.defaults)]
        p.leagues = ["eng.1", "esp.1", "ksa.1"].map { ESPN.league(slug: $0, name: nil, logo: nil) }
        m.prefs = p
        switch env["PP_TAB"] { case "matches": m.tab = .matches; case "me": m.tab = .me; default: m.tab = .home }
        if let r = env["PP_ROUTE"], let u = URL(string: "pitchpulse://\(r)") { m.handle(url: u) }
    }
}
#endif
