import Foundation

enum AppGroup {
    /// Read from Info.plist (set by Config/Secrets.xcconfig) so the bundle prefix can change without code edits.
    static let id: String = (Bundle.main.infoDictionary?["PPAppGroup"] as? String) ?? "group.com.alsammak.pitchpulse"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

enum TeamAlert: String, Codable, CaseIterable, Identifiable, Sendable {
    case kickoff, lineups, goals, assists, redCards, yellowCards, penalties, `var`, substitutions, halfTime, fullTime
    var id: String { rawValue }
    var title: String {
        switch self {
        case .kickoff: return "Match starting"
        case .lineups: return "Line-ups released"
        case .goals: return "Goals"
        case .assists: return "Assists"
        case .redCards: return "Red cards"
        case .yellowCards: return "Yellow cards"
        case .penalties: return "Penalties"
        case .`var`: return "VAR decisions"
        case .substitutions: return "Substitutions"
        case .halfTime: return "Half-time"
        case .fullTime: return "Full-time result"
        }
    }
    static let defaults: Set<TeamAlert> = [.kickoff, .lineups, .goals, .redCards, .penalties, .`var`, .halfTime, .fullTime]
}

enum PlayerAlert: String, Codable, CaseIterable, Identifiable, Sendable {
    case startingXI, goals, assists, substitutions, redCards, ratingChanges, finalRating
    var id: String { rawValue }
    var title: String {
        switch self {
        case .startingXI: return "In the starting XI"
        case .goals: return "Goals"
        case .assists: return "Assists"
        case .substitutions: return "Subbed on / off"
        case .redCards: return "Red cards"
        case .ratingChanges: return "Live rating changes"
        case .finalRating: return "Final match rating"
        }
    }
    static let defaults: Set<PlayerAlert> = Set(PlayerAlert.allCases)
}

struct FollowedTeam: Codable, Hashable, Identifiable, Sendable {
    let team: TeamRef
    var national: Bool
    var alerts: Set<TeamAlert>
    var id: Int { team.id }
}

struct FollowedPlayer: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    var photo: URL?
    var teamId: Int?
    var alerts: Set<PlayerAlert>
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case dark, system
    var id: String { rawValue }
    var title: String { self == .dark ? "Always dark" : "Match system" }
}

/// Everything the user chooses. Stored as JSON in the App Group so widgets read the same values.
struct Preferences: Codable, Equatable, Sendable {
    var onboarded = false
    var myClub: TeamRef?
    var teams: [FollowedTeam] = []
    var leagues: [LeagueRef] = []
    var players: [FollowedPlayer] = []
    var broadcastCountry = "BH"
    /// Countries listed under "Where to watch". Optional so settings saved by older versions still load.
    var tvCountries: [String]?
    static let defaultTVCountries = ["BH", "US", "IL", "GB", "ES", "PL"]
    /// The main country first, then the others in the chosen order.
    var watchCountries: [String] { [broadcastCountry] + (tvCountries ?? Self.defaultTVCountries).filter { $0 != broadcastCountry } }
    var timeZoneID: String? // nil = device time zone
    var appearance: AppearanceMode = .dark
    var hapticsEnabled = true

    var timeZone: TimeZone { timeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current }
    var followedTeamIDs: Set<Int> { Set(teams.map(\.id)).union(myClub.map { [$0.id] } ?? []) }
    var clubs: [FollowedTeam] { teams.filter { !$0.national } }
    var nationalTeams: [FollowedTeam] { teams.filter(\.national) }

    private static let key = "pp.preferences.v1"

    static func load() -> Preferences {
        guard let data = AppGroup.defaults.data(forKey: key),
              let p = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return p
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: Self.key) }
    }
}

/// Payload the backend stores for push notifications.
struct DeviceRegistration: Encodable {
    let token: String
    let myClubId: Int?
    let country: String
    let teams: [String: [String: Bool]]
    let players: [String: [String: AnyEncodable]]

    init(token: String, prefs: Preferences) {
        self.token = token
        myClubId = prefs.myClub?.id
        country = prefs.broadcastCountry
        var t: [String: [String: Bool]] = [:]
        for team in prefs.teams { t[String(team.id)] = Dictionary(uniqueKeysWithValues: team.alerts.map { ($0.rawValue, true) }) }
        teams = t
        var p: [String: [String: AnyEncodable]] = [:]
        for pl in prefs.players {
            var d = Dictionary(uniqueKeysWithValues: pl.alerts.map { ($0.rawValue, AnyEncodable(true)) })
            if let tid = pl.teamId { d["teamId"] = AnyEncodable(tid) }
            p[String(pl.id)] = d
        }
        players = p
    }
}

struct AnyEncodable: Encodable {
    private let encodeFn: (Encoder) throws -> Void
    init<T: Encodable>(_ value: T) { encodeFn = value.encode }
    func encode(to encoder: Encoder) throws { try encodeFn(encoder) }
}
