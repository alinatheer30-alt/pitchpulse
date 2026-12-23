import AppIntents
import WidgetKit

// MARK: - Entities the user can pick when editing a widget

struct TeamEntity: AppEntity {
    let id: Int
    let name: String
    let logo: URL?
    let national: Bool

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Team"
    static var defaultQuery = TeamQuery()
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: national ? "National team" : "Club")
    }
}

struct TeamQuery: EntityStringQuery {
    func entities(for identifiers: [Int]) async throws -> [TeamEntity] {
        let prefs = Preferences.load()
        let known = prefs.teams.map { TeamEntity(id: $0.id, name: $0.team.name, logo: $0.team.logo, national: $0.national) }
        return identifiers.map { id in known.first { $0.id == id } ?? TeamEntity(id: id, name: "Team \(id)", logo: nil, national: false) }
    }
    /// Followed teams first (My Club on top) so picking is one tap.
    func suggestedEntities() async throws -> [TeamEntity] {
        let prefs = Preferences.load()
        var list = prefs.teams.map { TeamEntity(id: $0.id, name: $0.team.name, logo: $0.team.logo, national: $0.national) }
        if let c = prefs.myClub, let i = list.firstIndex(where: { $0.id == c.id }) { list.insert(list.remove(at: i), at: 0) }
        return list
    }
    /// Any club or national team in the world via the gateway search.
    func entities(matching string: String) async throws -> [TeamEntity] {
        guard string.count >= 3 else { return try await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(string) } }
        let r = try await APIClient.shared.search(string)
        return r.teams.map { TeamEntity(id: $0.id, name: $0.name, logo: $0.logo, national: $0.national ?? false) }
    }
}

struct LeagueEntity: AppEntity {
    let id: Int
    let name: String
    let logo: URL?

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Competition"
    static var defaultQuery = LeagueQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct LeagueQuery: EntityStringQuery {
    func entities(for identifiers: [Int]) async throws -> [LeagueEntity] {
        let known = Preferences.load().leagues
        return identifiers.map { id in
            let l = known.first { $0.id == id }
            return LeagueEntity(id: id, name: l?.name ?? LeagueCatalog.entry(id: id)?.name ?? "Competition", logo: l?.logo ?? LeagueCatalog.slug(for: id).flatMap(LeagueCatalog.logo))
        }
    }
    func suggestedEntities() async throws -> [LeagueEntity] {
        let followed = Preferences.load().leagues.map { LeagueEntity(id: $0.id, name: $0.name, logo: $0.logo) }
        if !followed.isEmpty { return followed }
        return LeagueCatalog.all.map { LeagueEntity(id: ESPN.leagueID($0.slug), name: $0.name, logo: LeagueCatalog.logo($0.slug)) }
    }
    func entities(matching string: String) async throws -> [LeagueEntity] {
        LeagueCatalog.all.filter { $0.name.localizedCaseInsensitiveContains(string) || $0.country.localizedCaseInsensitiveContains(string) }
            .map { LeagueEntity(id: ESPN.leagueID($0.slug), name: $0.name, logo: LeagueCatalog.logo($0.slug)) }
    }
}

// MARK: - Widget configuration intents

struct ClubWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Team"
    static var description = IntentDescription("Next match for My Club, any club or any national team.")

    @Parameter(title: "Use My Club", default: true)
    var useMyClub: Bool

    @Parameter(title: "Team")
    var team: TeamEntity?

    static var parameterSummary: some ParameterSummary {
        When(\.$useMyClub, .equalTo, true) {
            Summary("Show \(\.$useMyClub)")
        } otherwise: {
            Summary("Show \(\.$useMyClub) · \(\.$team)")
        }
    }
}

struct LeagueWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Competition"
    static var description = IntentDescription("Upcoming fixtures for any league or competition.")

    @Parameter(title: "Competition")
    var league: LeagueEntity?
}
