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

    // United States, Israel, United Kingdom, Spain, Poland
    static let peacock = link("Peacock", "https://www.peacocktv.com"), paramount = link("Paramount+", "https://www.paramountplus.com")
    static let espnUS = link("ESPN", "https://www.espn.com/watch/"), fandango = link("Fandango", "https://www.fandango.com", free: true)
    static let beinUS = link("beIN SPORTS", "https://www.beinsports.com/en-us"), foxOne = link("FOX One", "https://www.foxone.com")
    static let sport1 = link("Sport 1", "https://sport1.maariv.co.il"), sport5 = link("Sport 5", "https://www.sport5.co.il"), one = link("ONE", "https://www.one.co.il")
    static let sky = link("Sky Sports", "https://www.skysports.com/watch"), now = link("NOW", "https://www.nowtv.com"), hbo = link("HBO Max", "https://www.hbomax.com")
    static let prime = link("Prime Video", "https://www.primevideo.com"), premierSports = link("Premier Sports", "https://www.premiersports.com"), disney = link("Disney+", "https://www.disneyplus.com")
    static let ligue1Plus = link("Ligue 1+", "https://ligue1.com"), dazn = link("DAZN", "https://www.dazn.com"), iplayer = link("BBC iPlayer", "https://www.bbc.co.uk/iplayer", free: true)
    static let movistar = link("Movistar Plus+", "https://www.movistarplus.es"), canalPL = link("CANAL+", "https://www.canalplus.com/pl/"), polsat = link("Polsat Box Go", "https://polsatboxgo.pl")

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
        Right(slugs: ["eng.1"], competition: "Premier League", countries: ["US"], broadcaster: "NBC, USA Network, Peacock", watch: [peacock],
              validFrom: "2026-07-01", validUntil: "2028-06-30", notes: nil, source: "https://groundhopperguides.com/how-to-watch-english-and-european-soccer-in-america/"),
        Right(slugs: ["uefa.champions", "uefa.europa", "uefa.europa.conf"], competition: "UEFA club competitions", countries: ["US"], broadcaster: "Paramount+, CBS", watch: [paramount],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://groundhopperguides.com/how-to-watch-english-and-european-soccer-in-america/"),
        Right(slugs: ["esp.1"], competition: "LaLiga", countries: ["US"], broadcaster: "ESPN", watch: [espnUS],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.fubo.tv/news/soccer/how-to-watch-soccer-in-usa/"),
        Right(slugs: ["ita.1"], competition: "Serie A", countries: ["US"], broadcaster: "Paramount+, CBS", watch: [paramount],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.fubo.tv/news/soccer/how-to-watch-soccer-in-usa/"),
        Right(slugs: ["ger.1"], competition: "Bundesliga", countries: ["US"], broadcaster: "Fandango, USA Network", watch: [fandango, peacock],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "Most matches are free on Fandango. At least 30 are on USA Network. Peacock has Spanish commentary.", source: "https://soccerplayzone.com/how-to-watch/"),
        Right(slugs: ["fra.1", "tur.1", "por.1"], competition: "Ligue 1, Süper Lig and Primeira Liga", countries: ["US"], broadcaster: "beIN SPORTS", watch: [beinUS],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.fubo.tv/news/soccer/how-to-watch-soccer-in-usa/"),
        Right(slugs: ["ksa.1"], competition: "Saudi Pro League", countries: ["US"], broadcaster: "FOX Sports", watch: [foxOne],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "Selected matches.", source: "https://www.livesoccertv.com/competitions/saudi-arabia/pro-league/watch/usa/"),
        Right(slugs: ["eng.1"], competition: "Premier League", countries: ["IL"], broadcaster: "Charlton (Sport 1)", watch: [sport1],
              validFrom: "2026-07-01", validUntil: "2028-06-30", notes: nil, source: "https://ask-diego.com/en/where-to-watch/premier-league/israel/"),
        Right(slugs: ["uefa.champions"], competition: "Champions League", countries: ["IL"], broadcaster: "Sport 5", watch: [sport5],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.poenta.co.il/article/watch-champions-league-2026-2027/"),
        Right(slugs: ["esp.1"], competition: "LaLiga", countries: ["IL"], broadcaster: "ONE", watch: [one],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://tavla.live/la-liga/tavla"),
        Right(slugs: ["ita.1"], competition: "Serie A", countries: ["IL"], broadcaster: "ONE 2", watch: [one],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://shidur.app/"),
        Right(slugs: ["ger.1"], competition: "Bundesliga", countries: ["IL"], broadcaster: "Charlton (Sport 1 and Sport 2)", watch: [sport1],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://shidur.app/"),
        Right(slugs: ["eng.1"], competition: "Premier League", countries: ["GB"], broadcaster: "Sky Sports, TNT Sports", watch: [sky, now, hbo],
              validFrom: "2026-07-01", validUntil: "2029-06-30", notes: "Not every match is shown live in the UK. Most Saturday 3pm games aren't.", source: "https://livefooty.tv/football-tv-rights-uk"),
        Right(slugs: ["eng.2", "eng.league_cup"], competition: "EFL and Carabao Cup", countries: ["GB"], broadcaster: "Sky Sports", watch: [sky, now],
              validFrom: "2026-07-01", validUntil: "2029-06-30", notes: nil, source: "https://livefooty.tv/football-tv-rights-uk"),
        Right(slugs: ["eng.fa"], competition: "FA Cup", countries: ["GB"], broadcaster: "BBC, TNT Sports", watch: [iplayer, hbo],
              validFrom: "2026-07-01", validUntil: "2029-06-30", notes: nil, source: "https://livefooty.tv/football-tv-rights-uk"),
        Right(slugs: ["sco.1"], competition: "Scottish Premiership", countries: ["GB"], broadcaster: "Sky Sports, Premier Sports", watch: [sky, premierSports],
              validFrom: "2026-07-01", validUntil: "2029-06-30", notes: "Selected matches.", source: "https://livefooty.tv/football-tv-rights-uk"),
        Right(slugs: ["uefa.champions"], competition: "Champions League", countries: ["GB"], broadcaster: "TNT Sports, Prime Video", watch: [hbo, prime],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "Prime Video has one top-pick match on Tuesdays. The rest are on TNT Sports.", source: "https://www.livesoccertv.com/competitions/international/uefa-champions-league/watch/great-britain/"),
        Right(slugs: ["uefa.europa", "uefa.europa.conf"], competition: "Europa League and Conference League", countries: ["GB"], broadcaster: "TNT Sports", watch: [hbo],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://livefooty.tv/football-tv-rights-uk"),
        Right(slugs: ["esp.1"], competition: "LaLiga", countries: ["GB"], broadcaster: "Premier Sports, Disney+", watch: [premierSports, disney],
              validFrom: "2026-07-01", validUntil: "2028-06-30", notes: "Disney+ has the late Saturday match. The rest are on Premier Sports.", source: "https://ask-diego.com/en/where-to-watch/laliga/united-kingdom/"),
        Right(slugs: ["ita.1"], competition: "Serie A", countries: ["GB"], broadcaster: "DAZN, TNT Sports", watch: [dazn, hbo],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://ask-diego.com/en/where-to-watch/serie-a/united-kingdom/"),
        Right(slugs: ["ger.1"], competition: "Bundesliga", countries: ["GB"], broadcaster: "Sky Sports, BBC", watch: [sky, now],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "The BBC also shows Friday night matches.", source: "https://ask-diego.com/en/where-to-watch/bundesliga/united-kingdom/"),
        Right(slugs: ["fra.1"], competition: "Ligue 1", countries: ["GB"], broadcaster: "Ligue 1+", watch: [ligue1Plus],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "Eight of nine matches per round are live.", source: "https://matchcalendar.football/where-to-watch/ligue-1/united-kingdom/"),
        Right(slugs: ["esp.1"], competition: "LaLiga", countries: ["ES"], broadcaster: "Movistar Plus+, DAZN", watch: [movistar, dazn],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "DAZN has five matches per round. One a round is free on Teledeporte.", source: "https://www.apuestasycasino.es/ver-futbol-tele-gratis-pagando/"),
        Right(slugs: ["esp.copa_del_rey"], competition: "Copa del Rey", countries: ["ES"], broadcaster: "Movistar Plus+", watch: [movistar],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "RTVE also shows matches free.", source: "https://tvfutbol.es/articulos/donde-ver-el-futbol"),
        Right(slugs: ["uefa.champions", "uefa.europa", "uefa.europa.conf"], competition: "UEFA club competitions", countries: ["ES"], broadcaster: "Movistar Plus+", watch: [movistar],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.apuestasycasino.es/ver-futbol-tele-gratis-pagando/"),
        Right(slugs: ["eng.1", "ita.1", "ger.1", "fra.1"], competition: "European leagues", countries: ["ES"], broadcaster: "DAZN", watch: [dazn],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.apuestasycasino.es/ver-futbol-tele-gratis-pagando/"),
        Right(slugs: ["esp.2"], competition: "LaLiga Hypermotion", countries: ["ES"], broadcaster: "DAZN, Movistar Plus+", watch: [dazn, movistar],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://futbolporlatele.com/paquetes-futbol-tv-espana-2026-2027/"),
        Right(slugs: ["ksa.1"], competition: "Saudi Pro League", countries: ["ES"], broadcaster: "Movistar Plus+", watch: [movistar],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.footaz.net/competition/saudi-pro-league/"),
        Right(slugs: ["eng.1", "esp.1"], competition: "Premier League and LaLiga", countries: ["PL"], broadcaster: "CANAL+", watch: [canalPL],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://igol.pl/prawa-telewizyjne-tv/"),
        Right(slugs: ["uefa.champions"], competition: "Champions League", countries: ["PL"], broadcaster: "CANAL+, TVP", watch: [canalPL],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: "TVP shows selected matches free.", source: "https://igol.pl/prawa-telewizyjne-tv/"),
        Right(slugs: ["uefa.europa", "uefa.europa.conf"], competition: "Europa League and Conference League", countries: ["PL"], broadcaster: "Polsat Sport", watch: [polsat],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://igol.pl/prawa-telewizyjne-tv/"),
        Right(slugs: ["ger.1", "ita.1", "fra.1"], competition: "Bundesliga, Serie A and Ligue 1", countries: ["PL"], broadcaster: "Eleven Sports", watch: [polsat, canalPL],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://igol.pl/prawa-telewizyjne-tv/"),
        Right(slugs: ["ksa.1"], competition: "Saudi Pro League", countries: ["PL"], broadcaster: "Polsat Sport", watch: [polsat],
              validFrom: "2026-07-01", validUntil: "2027-06-30", notes: nil, source: "https://www.footaz.net/competition/saudi-pro-league/"),
    ]

    /// Premier League matches kicking off between 2:45pm and 5:15pm on a Saturday can't be shown live in the UK.
    static func ukBlackout(_ f: Fixture) -> Bool {
        guard f.league.slug == "eng.1" else { return false }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/London")!
        let c = cal.dateComponents([.weekday, .hour, .minute], from: f.kickoff)
        let minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return c.weekday == 7 && minute >= 14 * 60 + 45 && minute <= 17 * 60 + 15
    }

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
        // Kept for every viewer so the "all countries" list can show the US channels for this match.
        let us = espnBroadcasts.compactMap { $0.d("media")?.s("shortName") ?? ($0["names"] as? [String])?.first }
        let summary = !stations.isEmpty ? "confirmed" : !rights.isEmpty ? "rightsOnly" : "unknown"
        return BroadcastInfo(country: country, summary: summary,
                             confirmed: ConfirmedBroadcast(source: country == "US" ? "espn" : nil, checked: country == "US", stations: stations),
                             competitionRights: rights,
                             disclaimer: summary == "rightsOnly" ? "Competition rights holder shown. This specific match has not been confirmed on a channel." : nil,
                             usListings: us.reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
    }
}
