import Foundation

/// Two separate layers, never mixed:
/// 1. Competition rights — curated, each with a public source.
/// 2. Confirmed for this match — only from the per-match feed (ESPN lists US channels).
enum Broadcasts {
    struct Right {
        let slug: String
        let competition: String
        let countries: Set<String>
        let broadcaster: String
        let streaming: [String]
        let validFrom: String
        let validUntil: String
        let notes: String?
        let source: String
    }

    static let gcc: Set<String> = ["BH", "SA", "AE", "QA", "KW", "OM"]

    static let rights: [Right] = [
        Right(slug: "eng.1", competition: "Premier League", countries: gcc.union(["EG", "JO", "LB", "IQ", "MA", "DZ", "TN", "LY", "PS"]),
              broadcaster: "beIN SPORTS", streaming: ["TOD"], validFrom: "2025-07-01", validUntil: "2028-06-30",
              notes: "All 380 matches per season, Arabic and English.",
              source: "https://www.beinsports.com/en-mena/football/premier-league/articles-video/bein-media-group-extends-exclusive-broadcast-rights-of-the-premier-league-across-mena-until-2028-2025-06-17"),
        Right(slug: "esp.1", competition: "LaLiga", countries: gcc, broadcaster: "beIN SPORTS", streaming: [], validFrom: "2025-07-01", validUntil: "2028-06-30",
              notes: "23 MENA markets until end of 2027-28.",
              source: "https://www.laliga.com/en-GB/news/bein-extends-exclusive-laliga-broadcast-rights-across-34-markets-in-mena-and-apac"),
        Right(slug: "uefa.champions", competition: "UEFA Champions League", countries: gcc, broadcaster: "beIN SPORTS", streaming: [], validFrom: "2024-07-01", validUntil: "2027-06-30",
              notes: nil, source: "https://www.beinsports.com/en-mena/football/articles-video/bein-media-group-extends-rights-deal-in-mena-and-asia-to-broadcast-uefa-club-competitions-until-2027-2025-04-28"),
        Right(slug: "uefa.europa", competition: "UEFA Europa League", countries: gcc, broadcaster: "beIN SPORTS", streaming: [], validFrom: "2024-07-01", validUntil: "2027-06-30",
              notes: nil, source: "https://www.beinsports.com/en-mena/football/articles-video/bein-media-group-extends-rights-deal-in-mena-and-asia-to-broadcast-uefa-club-competitions-until-2027-2025-04-28"),
        Right(slug: "uefa.europa.conf", competition: "UEFA Conference League", countries: gcc, broadcaster: "beIN SPORTS", streaming: [], validFrom: "2024-07-01", validUntil: "2027-06-30",
              notes: nil, source: "https://www.beinsports.com/en-mena/football/articles-video/bein-media-group-extends-rights-deal-in-mena-and-asia-to-broadcast-uefa-club-competitions-until-2027-2025-04-28"),
    ]

    static func rightsFor(slug: String?, country: String, on date: Date) -> [RightsEntry] {
        guard let slug else { return [] }
        let day = ESPN.ymd(date)
        let dayISO = "\(day.prefix(4))-\(day.dropFirst(4).prefix(2))-\(day.suffix(2))"
        return rights.filter { $0.slug == slug && $0.countries.contains(country) && $0.validFrom <= dayISO && dayISO <= $0.validUntil }
            .compactMap { r in
                guard let src = URL(string: r.source) else { return nil }
                return RightsEntry(competition: r.competition, broadcaster: r.broadcaster, streaming: r.streaming, exclusive: true,
                                   languages: ["ar", "en"], validUntil: r.validUntil, notes: r.notes, source: src)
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
