import Foundation

// Unified models. They mirror the PitchPulse gateway JSON (see backend/src/normalize.js).
// IDs are API-Football IDs across the whole app, widgets and notifications.

struct TeamRef: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    var logo: URL?
    var winner: Bool?
}

struct LeagueRef: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    var country: String?
    var logo: URL?
    var flag: URL?
    var season: Int?
    var round: String?
    /// ESPN league slug, e.g. "eng.1" — the key used for every request about this competition.
    var slug: String?
}

struct Venue: Codable, Hashable, Sendable {
    var id: Int?
    var name: String?
    var city: String?
}

struct MatchStatus: Codable, Hashable, Sendable {
    let code: String
    let phase: String
    let label: String
    let isLive: Bool
    let isFinished: Bool
    var elapsed: Int?
    var extra: Int?
    var clock: String?

    var isScheduled: Bool { phase == "scheduled" }
    var isDisrupted: Bool { ["postponed", "cancelled", "abandoned", "suspended", "interrupted"].contains(phase) }
    /// Short text for compact cards: "67'", "HT", "FT", "PST"…
    var shortLabel: String {
        switch phase {
        case "halfTime": return "HT"
        case "extraTimeBreak": return "ET BRK"
        case "penalties": return "PENS"
        case "fullTime": return "FT"
        case "afterExtraTime": return "AET"
        case "afterPenalties": return "PEN"
        case "postponed": return "PST"
        case "cancelled": return "CANC"
        case "abandoned": return "ABD"
        case "suspended": return "SUSP"
        case "interrupted": return "INT"
        default: return clock ?? (isLive ? "LIVE" : label)
        }
    }
}

struct ScorePair: Codable, Hashable, Sendable {
    var home: Int?
    var away: Int?
}

struct ScoreBreakdown: Codable, Hashable, Sendable {
    var halftime: ScorePair?
    var fulltime: ScorePair?
    var extratime: ScorePair?
    var penalty: ScorePair?
}

struct Fixture: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let kickoff: Date
    let timestamp: Int
    let status: MatchStatus
    var referee: String?
    var venue: Venue?
    let league: LeagueRef
    let home: TeamRef
    let away: TeamRef
    let goals: ScorePair
    var score: ScoreBreakdown?
    var attendance: Int?

    func involves(_ teamIDs: Set<Int>) -> Bool { teamIDs.contains(home.id) || teamIDs.contains(away.id) }
    func opponent(of teamID: Int) -> TeamRef { home.id == teamID ? away : home }
    func isHome(_ teamID: Int) -> Bool { home.id == teamID }
}

// MARK: - Events

struct PersonRef: Codable, Hashable, Sendable {
    let id: Int
    let name: String
}

struct MatchEvent: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let kind: String // goal, penaltyGoal, ownGoal, missedPenalty, yellowCard, secondYellow, redCard, substitution, var, other
    let minute: Int
    var extra: Int?
    let clock: String
    var teamId: Int?
    var comment: String?
    var player: PersonRef?
    var assist: PersonRef?
    var playerIn: PersonRef?
    var playerOut: PersonRef?
    var directionCertain: Bool?
    var decision: String?
    var detail: String?

    var isGoal: Bool { ["goal", "penaltyGoal", "ownGoal"].contains(kind) }
}

// MARK: - Lineups

struct GridPos: Codable, Hashable, Sendable { let row: Int; let col: Int }

struct LineupPlayer: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    var number: Int?
    var position: String?
    var grid: GridPos?
    var photo: URL?
    var rating: Double?
    var minutes: Int?
    var captain: Bool?
}

struct Coach: Codable, Hashable, Sendable {
    var id: Int?
    var name: String?
    var photo: URL?
}

struct Lineup: Codable, Hashable, Sendable {
    let kind: String // "confirmed" | "predicted"
    let team: TeamRef
    var formation: String?
    var coach: Coach?
    let startXI: [LineupPlayer]
    var rows: [[Int]]?
    let substitutes: [LineupPlayer]

    var isConfirmed: Bool { kind == "confirmed" }
}

// MARK: - Statistics

/// Provider stat values may be numbers, strings like "55%", or null.
enum StatValue: Codable, Hashable, Sendable {
    case number(Double), text(String), none

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .none }
        else if let d = try? c.decode(Double.self) { self = .number(d) }
        else if let s = try? c.decode(String.self) { self = .text(s) }
        else { self = .none }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .number(let d): try c.encode(d)
        case .text(let s): try c.encode(s)
        case .none: try c.encodeNil()
        }
    }
    var numeric: Double {
        switch self {
        case .number(let d): return d
        case .text(let s): return Double(s.replacingOccurrences(of: "%", with: "")) ?? 0
        case .none: return 0
        }
    }
    var display: String {
        switch self {
        case .number(let d): return d.rounded() == d ? String(Int(d)) : String(format: "%.2f", d)
        case .text(let s): return s
        case .none: return "0"
        }
    }
}

struct TeamStat: Codable, Hashable, Identifiable, Sendable {
    var id: String { type }
    let type: String
    let home: StatValue
    let away: StatValue
    /// Feed field name, e.g. "shotsOnTarget".
    var key: String? = nil
}

/// Int that may arrive as a string.
struct FlexInt: Codable, Hashable, Sendable {
    let value: Int?
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { value = i }
        else if let s = try? c.decode(String.self) { value = Int(s) }
        else { value = nil }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
}

struct ShotStats: Codable, Hashable, Sendable { var total: Int?; var on: Int? }
struct PassStats: Codable, Hashable, Sendable { var total: Int?; var key: Int?; var accuracy: FlexInt? }
struct TackleStats: Codable, Hashable, Sendable { var total: Int?; var blocks: Int?; var interceptions: Int? }
struct DuelStats: Codable, Hashable, Sendable { var total: Int?; var won: Int? }
struct DribbleStats: Codable, Hashable, Sendable { var attempts: Int?; var success: Int?; var past: Int? }
struct FoulStats: Codable, Hashable, Sendable { var drawn: Int?; var committed: Int? }
struct CardStats: Codable, Hashable, Sendable { var yellow: Int?; var red: Int? }

struct MatchPlayer: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let teamId: Int
    var photo: URL?
    var rating: Double?
    var minutes: Int?
    var position: String?
    var substitute: Bool?
    var goals: Int?
    var assists: Int?
    var saves: Int?
    var shots: ShotStats?
    var passes: PassStats?
    var tackles: TackleStats?
    var duels: DuelStats?
    var dribbles: DribbleStats?
    var fouls: FoulStats?
    var cards: CardStats?
    var offsides: Int?
    var ownGoals: Int?
    var appeared: Bool?
}

struct MatchCentre: Codable, Sendable {
    var stale: Bool?
    let fixture: Fixture
    let events: [MatchEvent]
    let lineups: [Lineup]
    let statistics: [TeamStat]
    let players: [MatchPlayer]
}

// MARK: - Extras

struct InjuryItem: Codable, Hashable, Sendable {
    let player: PlayerRefPhoto
    let teamId: Int
    var type: String?
    var reason: String?
}
struct PlayerRefPhoto: Codable, Hashable, Sendable { let id: Int; let name: String; var photo: URL? }

struct OddsOutcome: Codable, Hashable, Sendable { let label: String; let price: Double }
struct OddsMarket: Codable, Hashable, Sendable, Identifiable { var id: String { key }; let key: String; let name: String; let outcomes: [OddsOutcome] }
struct Bookmaker: Codable, Hashable, Sendable, Identifiable { let id: Int; let name: String; let markets: [OddsMarket] }
struct OddsBoard: Codable, Hashable, Sendable { let live: Bool; var updatedAt: String?; let bookmakers: [Bookmaker] }
struct OddsBundle: Codable, Hashable, Sendable { var preMatch: OddsBoard?; var live: OddsBoard? }

struct StandingRow: Codable, Hashable, Identifiable, Sendable {
    var id: Int { team.id }
    let rank: Int
    let team: TeamRef
    let points: Int
    let goalsDiff: Int
    var group: String?
    var form: String?
    var description: String?
    let played: Int
    let win: Int
    let draw: Int
    let lose: Int
    var goalsFor: Int?
    var goalsAgainst: Int?
}

struct FormItem: Codable, Hashable, Sendable, Identifiable {
    var id: Int { fixtureId }
    let fixtureId: Int
    let result: String
    let score: String
    let opponent: TeamRef
    let kickoff: Date
}
struct FormPair: Codable, Hashable, Sendable { let home: [FormItem]; let away: [FormItem] }

struct WeatherInfo: Codable, Hashable, Sendable {
    let source: String
    let place: String
    let temperatureC: Double
    let condition: String
    let code: Int
    var precipitationChance: Int?
    var windKph: Double?
}

struct TVStation: Codable, Hashable, Sendable, Identifiable {
    var id: String { (name ?? "") + (country ?? "") }
    var name: String?
    var url: URL?
    var logo: URL?
    var type: String?
    var country: String?
}
/// Official service that streams a competition. Opens its app if installed, otherwise its site.
struct WatchLink: Codable, Hashable, Sendable, Identifiable {
    var id: String { name }
    let name: String
    let url: URL
    var free: Bool
}
struct RightsEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String { broadcaster + competition }
    let competition: String
    let broadcaster: String
    let streaming: [String]
    let exclusive: Bool
    var languages: [String]?
    let validUntil: String
    var notes: String?
    let source: URL
    var watch: [WatchLink] = []
}
struct ConfirmedBroadcast: Codable, Hashable, Sendable { var source: String?; let checked: Bool; let stations: [TVStation] }
struct BroadcastInfo: Codable, Hashable, Sendable {
    let country: String
    let summary: String // confirmed | rightsOnly | unknown
    let confirmed: ConfirmedBroadcast
    let competitionRights: [RightsEntry]
    var disclaimer: String?
    var usListings: [String] = []
}

struct CommentaryItem: Codable, Hashable, Sendable, Identifiable {
    var id: String { "\(minute)-\(extra ?? 0)-\(text.prefix(24))" }
    let minute: Int
    var extra: Int?
    let text: String
    let important: Bool
    let goal: Bool
}

struct Capabilities: Codable, Hashable, Sendable { var commentary: Bool?; var heatmaps: Bool?; var predictedLineups: Bool? }

struct MatchExtras: Codable, Sendable {
    let headToHead: [Fixture]
    let injuries: [InjuryItem]
    let odds: OddsBundle
    let table: [[StandingRow]]
    let tableRows: [StandingRow]
    let form: FormPair
    var weather: WeatherInfo?
    var broadcast: BroadcastInfo?
    var commentary: [CommentaryItem]?
    let capabilities: Capabilities
}

// MARK: - Teams / leagues / players

struct TeamInfo: Codable, Hashable, Sendable {
    let id: Int
    let name: String
    var code: String?
    var country: String?
    var founded: Int?
    var national: Bool?
    var logo: URL?
    var ref: TeamRef { TeamRef(id: id, name: name, logo: logo) }
}
struct VenueInfo: Codable, Hashable, Sendable { var id: Int?; var name: String?; var city: String?; var capacity: Int?; var image: URL? }
struct SquadPlayer: Codable, Hashable, Sendable, Identifiable { let id: Int; let name: String; var age: Int?; var number: Int?; var position: String?; var photo: URL? }
struct TeamDetail: Codable, Sendable {
    let team: TeamInfo
    var venue: VenueInfo?
    let upcoming: [Fixture]
    let recent: [Fixture]
    let squad: [SquadPlayer]
}

struct LeagueSummary: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let type: String?
    var logo: URL?
    var country: String?
    var countryCode: String?
    var flag: URL?
    var season: Int?
    var slug: String?
    var ref: LeagueRef { LeagueRef(id: id, name: name, country: country, logo: logo, flag: flag, season: season, slug: slug) }
}

struct PlayerSeason: Codable, Hashable, Sendable, Identifiable {
    var id: String { "\(league.id)-\(league.season ?? 0)-\(team?.id ?? 0)" }
    var team: TeamRef?
    let league: LeagueRef
    var position: String?
    var number: Int?
    var appearances: Int?
    var starts: Int?
    var minutes: Int?
    var rating: Double?
    var goals: Int?
    var assists: Int?
    var conceded: Int?
    var saves: Int?
    var yellow: Int?
    var red: Int?
    var shots: ShotStats?
    var passes: PassStats?
    var tackles: TackleStats?
    var duels: DuelStats?
    var dribbles: DribbleStats?
    var fouls: FoulStats?
}

struct PlayerProfile: Codable, Hashable, Sendable, Identifiable {
    let id: Int
    let name: String
    var firstName: String?
    var lastName: String?
    var birthDate: String?
    var birthPlace: String?
    var age: Int?
    var nationality: String?
    var height: String?
    var weight: String?
    var injured: Bool?
    var photo: URL?
    var position: String?
    var number: Int?
    let seasons: [PlayerSeason]
}
struct CareerEntry: Codable, Hashable, Sendable, Identifiable { var id: Int { team.id }; let team: TeamRef; let seasons: [Int] }
struct TransferEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String { (date ?? "") + "\(to?.id ?? 0)" }
    var date: String?
    var type: String?
    var from: TeamRef?
    var to: TeamRef?
}
struct PlayerDetail: Codable, Sendable {
    let player: PlayerProfile
    let availableSeasons: [Int]
    let career: [CareerEntry]
    let transfers: [TransferEntry]
}

struct SearchTeam: Codable, Hashable, Identifiable, Sendable { let id: Int; let name: String; var country: String?; var national: Bool?; var logo: URL? }
struct SearchLeague: Codable, Hashable, Identifiable, Sendable { let id: Int; let name: String; var type: String?; var logo: URL?; var country: String? }
struct SearchPlayer: Codable, Hashable, Identifiable, Sendable { let id: Int; let name: String; var age: Int?; var nationality: String?; var position: String?; var photo: URL? }
struct SearchResults: Codable, Sendable { let teams: [SearchTeam]; let leagues: [SearchLeague]; let players: [SearchPlayer] }

struct NewsArticle: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let headline: String
    let summary: String
    var image: URL?
    let url: URL
    let publisher: String
    var publishedAt: Date?
    let kind: String // report | speculation
    var matchedTopics: [String]?
}

// MARK: - Envelopes
struct FixturesEnvelope: Codable, Sendable { let fixtures: [Fixture]; var stale: Bool? }
struct LeaguesEnvelope: Codable, Sendable { let leagues: [LeagueSummary] }
struct LeagueTeamsEnvelope: Codable, Sendable { let teams: [SearchTeam] }
struct StandingsEnvelope: Codable, Sendable { let season: Int; let groups: [[StandingRow]] }
struct NewsEnvelope: Codable, Sendable { let articles: [NewsArticle] }
struct PerformanceEnvelope: Codable, Sendable { let performance: MatchPlayer }
