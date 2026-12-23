import Foundation

/// Competitions PitchPulse browses by default (ESPN slugs). Any other competition reached through
/// search still works — this list only drives the scores screen, onboarding and widgets.
enum LeagueCatalog {
    struct Entry: Hashable {
        let slug: String
        let name: String
        let country: String
        let isCup: Bool
        var isInternational: Bool { LeagueCatalog.isInternational(slug) }
    }

    static let all: [Entry] = [
        // England
        .init(slug: "eng.1", name: "Premier League", country: "England", isCup: false),
        .init(slug: "eng.2", name: "Championship", country: "England", isCup: false),
        .init(slug: "eng.fa", name: "FA Cup", country: "England", isCup: true),
        .init(slug: "eng.league_cup", name: "Carabao Cup", country: "England", isCup: true),
        // Spain
        .init(slug: "esp.1", name: "LaLiga", country: "Spain", isCup: false),
        .init(slug: "esp.2", name: "LaLiga 2 (Segunda)", country: "Spain", isCup: false),
        .init(slug: "esp.copa_del_rey", name: "Copa del Rey", country: "Spain", isCup: true),
        // Germany
        .init(slug: "ger.1", name: "Bundesliga", country: "Germany", isCup: false),
        .init(slug: "ger.2", name: "2. Bundesliga", country: "Germany", isCup: false),
        .init(slug: "ger.dfb_pokal", name: "DFB-Pokal", country: "Germany", isCup: true),
        // Italy
        .init(slug: "ita.1", name: "Serie A", country: "Italy", isCup: false),
        .init(slug: "ita.2", name: "Serie B", country: "Italy", isCup: false),
        .init(slug: "ita.coppa_italia", name: "Coppa Italia", country: "Italy", isCup: true),
        // France
        .init(slug: "fra.1", name: "Ligue 1", country: "France", isCup: false),
        .init(slug: "fra.2", name: "Ligue 2", country: "France", isCup: false),
        .init(slug: "fra.coupe_de_france", name: "Coupe de France", country: "France", isCup: true),
        // Rest of Europe
        .init(slug: "por.1", name: "Primeira Liga", country: "Portugal", isCup: false),
        .init(slug: "ned.1", name: "Eredivisie", country: "Netherlands", isCup: false),
        .init(slug: "sco.1", name: "Scottish Premiership", country: "Scotland", isCup: false),
        .init(slug: "tur.1", name: "Süper Lig", country: "Türkiye", isCup: false),
        .init(slug: "bel.1", name: "Belgian Pro League", country: "Belgium", isCup: false),
        // Middle East & Asia
        .init(slug: "ksa.1", name: "Saudi Pro League", country: "Saudi Arabia", isCup: false),
        .init(slug: "afc.champions", name: "AFC Champions League Elite", country: "Asia", isCup: true),
        .init(slug: "jpn.1", name: "J1 League", country: "Japan", isCup: false),
        .init(slug: "aus.1", name: "A-League", country: "Australia", isCup: false),
        // Americas & Africa
        .init(slug: "usa.1", name: "MLS", country: "USA", isCup: false),
        .init(slug: "mex.1", name: "Liga MX", country: "Mexico", isCup: false),
        .init(slug: "bra.1", name: "Brasileirão", country: "Brazil", isCup: false),
        .init(slug: "arg.1", name: "Liga Profesional", country: "Argentina", isCup: false),
        .init(slug: "conmebol.libertadores", name: "Copa Libertadores", country: "South America", isCup: true),
        .init(slug: "concacaf.champions", name: "CONCACAF Champions Cup", country: "North America", isCup: true),
        .init(slug: "caf.champions", name: "CAF Champions League", country: "Africa", isCup: true),
        // UEFA clubs
        .init(slug: "uefa.champions", name: "Champions League", country: "Europe", isCup: true),
        .init(slug: "uefa.europa", name: "Europa League", country: "Europe", isCup: true),
        .init(slug: "uefa.europa.conf", name: "Conference League", country: "Europe", isCup: true),
        .init(slug: "fifa.cwc", name: "FIFA Club World Cup", country: "World", isCup: true),
        // International
        .init(slug: "fifa.world", name: "FIFA World Cup", country: "World", isCup: true),
        .init(slug: "fifa.worldq.uefa", name: "WC Qualifying — Europe", country: "World", isCup: true),
        .init(slug: "fifa.worldq.afc", name: "WC Qualifying — Asia", country: "World", isCup: true),
        .init(slug: "fifa.worldq.caf", name: "WC Qualifying — Africa", country: "World", isCup: true),
        .init(slug: "fifa.worldq.conmebol", name: "WC Qualifying — South America", country: "World", isCup: true),
        .init(slug: "fifa.worldq.concacaf", name: "WC Qualifying — CONCACAF", country: "World", isCup: true),
        .init(slug: "uefa.euro", name: "UEFA European Championship", country: "Europe", isCup: true),
        .init(slug: "uefa.euroq", name: "Euro Qualifying", country: "Europe", isCup: true),
        .init(slug: "uefa.nations", name: "UEFA Nations League", country: "Europe", isCup: true),
        .init(slug: "afc.asian.cup", name: "AFC Asian Cup", country: "Asia", isCup: true),
        .init(slug: "caf.nations", name: "Africa Cup of Nations", country: "Africa", isCup: true),
        .init(slug: "conmebol.america", name: "Copa América", country: "South America", isCup: true),
        .init(slug: "concacaf.gold", name: "CONCACAF Gold Cup", country: "North America", isCup: true),
        .init(slug: "concacaf.nations.league", name: "CONCACAF Nations League", country: "North America", isCup: true),
        .init(slug: "fifa.friendly", name: "International Friendlies", country: "World", isCup: true),
    ]

    static let featured = ["eng.1", "esp.1", "uefa.champions", "ita.1", "ger.1", "fra.1", "ksa.1", "uefa.europa", "uefa.europa.conf", "eng.2", "esp.2", "ger.2", "ita.2", "fra.2", "fifa.world", "uefa.nations"]
    static let international: Set<String> = ["fifa.world", "fifa.worldq.uefa", "fifa.worldq.afc", "fifa.worldq.caf", "fifa.worldq.conmebol", "fifa.worldq.concacaf", "uefa.euro", "uefa.euroq", "uefa.nations", "afc.asian.cup", "caf.nations", "conmebol.america", "concacaf.gold", "concacaf.nations.league", "fifa.friendly"]
    static let continentalClub = ["uefa.champions", "uefa.europa", "uefa.europa.conf", "afc.champions", "conmebol.libertadores", "concacaf.champions", "caf.champions", "fifa.cwc"]

    static func isInternational(_ slug: String) -> Bool { international.contains(slug) || slug.hasPrefix("fifa.worldq") }
    static func entry(_ slug: String) -> Entry? { all.first { $0.slug == slug } ?? searched[slug] }
    static func entry(id: Int) -> Entry? { all.first { ESPN.leagueID($0.slug) == id } ?? searched.values.first { ESPN.leagueID($0.slug) == id } }
    static func slug(for id: Int) -> String? { entry(id: id)?.slug }

    /// Competitions a club can play in, from its domestic slug ("esp.1" → LaLiga, cup, Europe).
    static func competitions(forClubSlug slug: String) -> [String] {
        let prefix = slug.split(separator: ".").first.map(String.init) ?? slug
        let domestic = all.filter { $0.slug.hasPrefix(prefix + ".") }.map(\.slug)
        return Array(Set([slug] + domestic + continentalClub))
    }

    // Runtime memory (logos learned from scoreboards, leagues found by search)
    nonisolated(unsafe) private static var logos: [String: URL] = loadLogos()
    nonisolated(unsafe) private static var searched: [String: Entry] = [:]
    private static let lock = NSLock()

    static func logo(_ slug: String) -> URL? { lock.lock(); defer { lock.unlock() }; return logos[slug] }
    static func rememberLogo(_ slug: String, _ url: URL) {
        lock.lock(); defer { lock.unlock() }
        guard logos[slug] != url else { return }
        logos[slug] = url
        AppGroup.defaults.set(logos.mapValues(\.absoluteString), forKey: "pp.leaguelogos.v1")
    }
    static func rememberSearch(slug: String, name: String) {
        lock.lock(); defer { lock.unlock() }
        if entry(slugUnlocked: slug) == nil { searched[slug] = Entry(slug: slug, name: name, country: "", isCup: false) }
    }
    private static func entry(slugUnlocked slug: String) -> Entry? { all.first { $0.slug == slug } ?? searched[slug] }
    private static func loadLogos() -> [String: URL] {
        (AppGroup.defaults.dictionary(forKey: "pp.leaguelogos.v1") as? [String: String] ?? [:]).compactMapValues(URL.init(string:))
    }
}
