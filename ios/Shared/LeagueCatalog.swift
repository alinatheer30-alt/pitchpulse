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
        .init(slug: "ksa.kings.cup", name: "King's Cup", country: "Saudi Arabia", isCup: true),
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

    /// ESPN's numeric league ID (used by the all-competitions feed) and logo for each slug.
    static let feed: [String: (id: Int, logo: String)] = [
        "$s": (%s, "%s' % (l['id'], (d or g or [dict(href='')])[0]['href']))"; done[0m"),
        "eng.1": (700, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/23.png"),
        "eng.2": (3914, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/24.png"),
        "eng.fa": (3918, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/40.png"),
        "eng.league_cup": (3920, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/41.png"),
        "esp.1": (740, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/15.png"),
        "esp.2": (3921, "http://a.espncdn.com/i/leaguelogos/soccer/500/107.png"),
        "esp.copa_del_rey": (3951, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/80.png"),
        "ger.1": (720, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/10.png"),
        "ger.2": (3927, "https://a.espncdn.com/i/leaguelogos/soccer/500/97.png"),
        "ger.dfb_pokal": (3954, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2061.png"),
        "ita.1": (730, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/12.png"),
        "ita.2": (3931, "http://a.espncdn.com/i/leaguelogos/soccer/500/99.png"),
        "ita.coppa_italia": (3956, "https://a.espncdn.com/i/leaguelogos/soccer/500/2192.png"),
        "fra.1": (710, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/9.png"),
        "fra.2": (3926, "http://a.espncdn.com/i/leaguelogos/soccer/500-dark/96.png"),
        "fra.coupe_de_france": (3952, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/182.png"),
        "por.1": (715, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/14.png"),
        "ned.1": (725, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/11.png"),
        "sco.1": (735, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/45.png"),
        "tur.1": (3946, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/18.png"),
        "bel.1": (3901, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/6.png"),
        "ksa.1": (21231, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2488.png"),
        "ksa.kings.cup": (22057, ""),
        "afc.champions": (3902, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2200.png"),
        "jpn.1": (750, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2199.png"),
        "aus.1": (3906, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/1308.png"),
        "usa.1": (770, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/19.png"),
        "mex.1": (760, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/22.png"),
        "bra.1": (630, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/85.png"),
        "arg.1": (745, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/1.png"),
        "conmebol.libertadores": (783, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/58.png"),
        "concacaf.champions": (5699, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2298.png"),
        "caf.champions": (2391, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2391.png"),
        "uefa.champions": (775, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2.png"),
        "uefa.europa": (776, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2310.png"),
        "uefa.europa.conf": (20296, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/20296.png"),
        "fifa.cwc": (5501, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/1932.png"),
        "fifa.world": (606, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/4.png"),
        "fifa.worldq.uefa": (786, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/67.png"),
        "fifa.worldq.afc": (789, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/62.png"),
        "fifa.worldq.caf": (790, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/63.png"),
        "fifa.worldq.conmebol": (787, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/65.png"),
        "fifa.worldq.concacaf": (788, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/64.png"),
        "uefa.euro": (781, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/74.png"),
        "uefa.euroq": (3947, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/56.png"),
        "uefa.nations": (2395, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2395.png"),
        "afc.asian.cup": (20219, "https://a.espncdn.com/combiner/i?img=/i/leaguelogos/soccer/500-dark/2243.png"),
        "caf.nations": (3908, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/76.png"),
        "conmebol.america": (780, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/83.png"),
        "concacaf.gold": (4004, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/59.png"),
        "concacaf.nations.league": (19267, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2406.png"),
        "fifa.friendly": (3922, "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/53.png"),
    ]
    private static let slugByFeedID: [Int: String] = Dictionary(feed.map { ($0.value.id, $0.key) }, uniquingKeysWith: { a, _ in a })
    static func slug(feedID: Int) -> String? { slugByFeedID[feedID] }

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

    static func logo(_ slug: String) -> URL? { lock.lock(); defer { lock.unlock() }; return logos[slug] ?? feed[slug].flatMap { URL(string: $0.logo) } }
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
