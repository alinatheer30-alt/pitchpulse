import Foundation

/// Two separate layers, never mixed:
/// 1. Competition rights — curated, each with a public source.
/// 2. Confirmed for this match — only from the per-match feed (ESPN lists US channels).
enum Broadcasts {
    struct Right {
        let slugs: [String]
        let competition: String
        let countries: Set<String>
        let broadcaster: String
        let watch: [WatchLink]
        let validFrom: String
        let validUntil: String
        let notes: String?
        let source: String
    }

    static let gcc: Set<String> = ["BH", "SA", "AE", "QA", "KW", "OM"]

    // Official services only.
    private static func link(_ name: String, _ url: String, free: Bool = false) -> WatchLink { WatchLink(name: name, url: URL(string: url)!, free: free) }
    static let tod = link("TOD", "https://www.tod.tv")
    static let shahid = link("Shahid", "https://shahid.mbc.net")
    static let starz = link("STARZPLAY", "https://starzplay.com")
    static let thmanyah = link("Thmanyah", "https://thmanyah.com", free: true)

    private static let beinSeason = "https://www.qatar-tribune.com/article/248406/sports/european-football-returns-to-bein-sports-for-2026-27-season"
    private static let beinUEFA = "https://www.beinsports.com/en-mena/football/articles-video/bein-media-group-extends-rights-deal-in-mena-and-asia-to-broadcast-uefa-club-competitions-until-2027-2025-04-28"
    private static let beinAFC = "https://www.zawya.com/en/press-release/companies-news/bein-confirms-mena-wide-broadcast-plans-for-asian-football-ms1dv3h6"
    private static let todListings = "https://www.livesoccertv.com/channels/tod-arabia/"

    /// Checked December 2026. An entry stops showing by itself once its end date passes.
    static let rights: [Right] = [
        Right(slugs: ["eng.1"], competition: "Premier League", countries: gcc.union(["EG", "JO", "LB", "IQ", "MA", "DZ", "TN", "LY", "PS"]),
              broadcaster: "beIN SPORTS", watch: [tod], validFrom: "2025-07-01", validUntil: "2028-06-30", notes: "All 380 matches per season.",
              source: "https://www.beinsports.com/en-mena/football/premier-league/articles-video/bein-media-group-extends-exclusive-broadcast-rights-of-the-premier-league-across-mena-until-2028-2025-06-17"),
        Right(slugs: ["eng.2", "eng.league_cup"], competition: "EFL and Carabao Cup", countries: gcc, broadcaster: "beIN SPORTS", watch: [tod],
              validFrom: "2024-07-01", validUntil: "2028-06-30", notes: nil, source: todListings),
        Right(slugs: ["esp.1"], competition: "LaLiga", countries: gcc, broadcaster: "beIN SPORTS", watch: [tod], validFrom: "2025-07-01", validUntil: "2028-06-30",
              notes: nil, source: "https://www.laliga.com/en-GB/news/bein-extends-exclusive-laliga-broadcast-rights-across-34-markets-in-mena-and-apac"),
        Right(slugs: ["fra.1"], competition: "Ligue 1", countries: gcc, broadcaster: "beIN SPORTS", watch: [tod], validFrom: "2024-07-01", validUntil: "2029-06-30", notes: nil, source: todListings),
        Right(slugs: ["tur.1"], competition: "Süper Lig", countries: gcc, broadcaster: "beIN SPORTS", watch: [tod], validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: beinSeason),
        Right(slugs: ["uefa.champions", "uefa.europa", "uefa.europa.conf"], competition: "UEFA club competitions", countries: gcc, broadcaster: "beIN SPORTS", watch: [tod],
              validFrom: "2024-07-01", validUntil: "2027-06-30", notes: nil, source: beinUEFA),
        Right(slugs: ["afc.champions", "fifa.worldq.afc", "afc.asian.cup"], competition: "AFC competitions", countries: gcc, broadcaster: "beIN SPORTS", watch: [tod],
              validFrom: "2025-07-01", validUntil: "2028-02-28", notes: nil, source: beinAFC),
        Right(slugs: ["ger.1"], competition: "Bundesliga", countries: gcc, broadcaster: "MBC", watch: [shahid], validFrom: "2025-08-01", validUntil: "2028-06-30",
              notes: "Every match on Shahid. Three a week are free to air on MBC Action.",
              source: "https://www.broadbandtvnews.com/2025/08/21/mbc-to-show-bundesliga-matches-free-to-air-across-mena/"),
        Right(slugs: ["ita.1"], competition: "Serie A", countries: gcc, broadcaster: "STARZPLAY", watch: [starz], validFrom: "2025-08-01", validUntil: "2027-06-30",
              notes: nil, source: "https://sport360.com/article/football/serie_a/350471/serie-a-kicks-off-live-and-exclusively-on-starzplay-on-22-august"),
        Right(slugs: ["ksa.1", "ksa.kings.cup"], competition: "Saudi Pro League and King's Cup", countries: gcc, broadcaster: "Thmanyah", watch: [thmanyah], validFrom: "2025-08-01", validUntil: "2031-06-30",
              notes: "Free with ads in the Thmanyah app.",
              source: "https://enterpriseam.com/ksa/2026/03/01/srmgs-thmanyah-set-to-stream-saudi-football-across-mena-for-sar-2-3-bn/"),
    ]

    static func rightsFor(slug: String?, country: String, on date: Date) -> [RightsEntry] {
        guard let slug else { return [] }
        let day = ESPN.ymd(date)
        let dayISO = "\(day.prefix(4))-\(day.dropFirst(4).prefix(2))-\(day.suffix(2))"
        return rights.filter { $0.slugs.contains(slug) && $0.countries.contains(country) && $0.validFrom <= dayISO && dayISO <= $0.validUntil }
            .compactMap { r in
                guard let src = URL(string: r.source) else { return nil }
                return RightsEntry(competition: r.competition, broadcaster: r.broadcaster, streaming: r.watch.map(\.name), exclusive: true,
                                   languages: ["ar", "en"], validUntil: r.validUntil, notes: r.notes, source: src, watch: r.watch)
            }
    }

    static func info(for f: Fixture, country: String, espnBroadcasts: [JDict]) -> BroadcastInfo {
        let rights = rightsFor(slug: f.league.slug, country: country, on: f.kickoff)
        // ESPN's per-match listings are US channels; only use them for a US viewer.
        var stations: [TVStation] = []
        if country == "US" {
            stations = espnBroadcasts.compactMap { b in
                let name = b.d("media")?.s("shortName") ?? (b["names"] as? [String])?.first
                return name.map { TVStation(name: $0, url: nil, logo: nil, type: b.d("type")?.s("shortName"), country: "United States") }
            }
        }
        let summary = !stations.isEmpty ? "confirmed" : !rights.isEmpty ? "rightsOnly" : "unknown"
        return BroadcastInfo(country: country, summary: summary,
                             confirmed: ConfirmedBroadcast(source: country == "US" ? "espn" : nil, checked: country == "US", stations: stations),
                             competitionRights: rights,
                             disclaimer: summary == "rightsOnly" ? "Competition rights holder shown. This specific match has not been confirmed on a channel." : nil)
    }
}
