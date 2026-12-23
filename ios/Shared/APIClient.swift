import Foundation

enum APIError: LocalizedError {
    case http(Int), decoding(String), offline, notFound

    var errorDescription: String? {
        switch self {
        case .http(let code): return "The data service answered \(code). Pull to retry."
        case .decoding(let what): return "Unexpected data (\(what))."
        case .offline: return "You're offline. Showing the last saved data."
        case .notFound: return "Not available from the free data source."
        }
    }
}

enum JSON {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = ESPN.date(s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Bad date \(s)"))
        }
        return d
    }()
    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
}

/// Free, serverless data client used by the app AND the widgets. Talks straight to public feeds:
/// - in-memory TTL cache, in-flight de-duplication, bounded parallelism
/// - last-good copy on disk (App Group) as an offline fallback
actor APIClient {
    static let shared = APIClient()

    private struct Entry { let data: Data; let expires: Date }
    private var memory: [String: Entry] = [:]
    private var inflight: [String: Task<Data, Error>] = [:]
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.httpMaximumConnectionsPerHost = 8
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpAdditionalHeaders = ["Accept": "application/json", "User-Agent": "PitchPulse/2.0 (iOS)"]
        session = URLSession(configuration: cfg)
    }

    // MARK: Core fetch

    func data(_ urlString: String, ttl: TimeInterval, force: Bool = false) async throws -> Data {
        guard let url = URL(string: urlString) else { throw APIError.notFound }
        let key = url.absoluteString
        if !force, let hit = memory[key], hit.expires > .now { return hit.data }
        if let running = inflight[key] { return try await running.value }
        let session = self.session
        let task = Task<Data, Error> {
            let (data, resp) = try await session.data(from: url)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw APIError.http(code) }
            return data
        }
        inflight[key] = task
        defer { inflight[key] = nil }
        do {
            let d = try await task.value
            memory[key] = Entry(data: d, expires: .now.addingTimeInterval(ttl))
            if memory.count > 400 { memory = memory.filter { $0.value.expires > .now } }
            DiskCache.write(d, for: key)
            return d
        } catch {
            if let disk = DiskCache.read(for: key) { return disk }
            if (error as? URLError)?.code == .notConnectedToInternet { throw APIError.offline }
            throw error
        }
    }

    func json(_ url: String, ttl: TimeInterval, force: Bool = false) async throws -> JDict {
        let d = try await data(url, ttl: ttl, force: force)
        guard let obj = try JSONSerialization.jsonObject(with: d) as? JDict else { throw APIError.decoding(url) }
        return obj
    }

    func clearAll() { memory.removeAll(); DiskCache.clear() }

    /// Runs `work` over `items` with at most `limit` requests in flight.
    static func parallel<T: Sendable, R: Sendable>(_ items: [T], limit: Int = 8, _ work: @escaping @Sendable (T) async -> R) async -> [R] {
        await withTaskGroup(of: (Int, R).self) { group in
            var results = [R?](repeating: nil, count: items.count)
            var next = 0
            for _ in 0..<min(limit, items.count) {
                let i = next; next += 1
                group.addTask { (i, await work(items[i])) }
            }
            while let pair = await group.next() {
                let (i, r) = pair
                results[i] = r
                if next < items.count { let j = next; next += 1; group.addTask { (j, await work(items[j])) } }
            }
            return results.compactMap { $0 }
        }
    }
}

/// Last-good responses in the App Group so the widget can fall back to them too.
enum DiskCache {
    static var dir: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let d = base.appending(path: "Library/Caches/api", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func file(for key: String) -> URL {
        var h: UInt64 = 0xcbf29ce484222325
        for b in key.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return dir.appending(path: String(h, radix: 16) + ".json")
    }
    static func write(_ data: Data, for key: String) { try? data.write(to: file(for: key), options: .atomic) }
    static func read(for key: String) -> Data? { try? Data(contentsOf: file(for: key)) }
    static func clear() { try? FileManager.default.removeItem(at: dir) }
    static func size() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}

// MARK: - Typed endpoints (same API the screens and widgets use)

extension APIClient {
    /// Every match on one local calendar day, in one or two requests. ESPN files matches by US Eastern
    /// date, so a day elsewhere touches two of its days; matches are then kept by their real kick-off.
    /// (Date *ranges* are rejected by the feed since December 2026, so none are used anywhere.)
    func fixtures(on date: Date, timeZone: TimeZone, force: Bool = false) async throws -> [Fixture] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let start = cal.startOfDay(for: date)
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        let eastern = TimeZone(identifier: "America/New_York")!
        let days = Array(Set([ESPN.ymd(start, tz: eastern), ESPN.ymd(end.addingTimeInterval(-1), tz: eastern)]))
        let ttl: TimeInterval = cal.isDateInToday(date) ? 25 : 600
        let all = await Self.parallel(days) { day -> [Fixture]? in
            guard let j = try? await APIClient.shared.json("\(ESPN.site)/all/scoreboard?dates=\(day)&limit=500", ttl: ttl, force: force) else { return nil }
            return ESPN.dayBoard(j)
        }
        TeamDirectory.shared.persist(); TeamColors.shared.persist()
        if all.contains(where: { $0 == nil }) { throw APIError.offline }
        var seen = Set<Int>()
        return all.compactMap { $0 }.flatMap { $0 }.filter { $0.kickoff >= start && $0.kickoff < end && seen.insert($0.id).inserted }
    }

    /// Live refresh of a day. Skips the request when nothing is live or about to start.
    func refreshLive(_ current: [Fixture], on date: Date, timeZone: TimeZone) async throws -> [Fixture] {
        guard current.contains(where: { $0.status.isLive || ($0.status.isScheduled && abs($0.kickoff.timeIntervalSinceNow) < 1200) }) else { return current }
        return try await fixtures(on: date, timeZone: timeZone, force: true)
    }

    /// One competition's matches for whole calendar months ("202612"), the widest span the feed accepts.
    private func monthFixtures(_ slug: String, from: Date, to: Date) async throws -> [Fixture] {
        var months: [String] = []
        var d = from
        while d <= to.addingTimeInterval(31 * 86400), months.count < 14 {
            let m = String(ESPN.ymd(d).prefix(6))
            if m > String(ESPN.ymd(to).prefix(6)) { break }
            if months.last != m { months.append(m) }
            d = d.addingTimeInterval(20 * 86400)
        }
        let lists = await Self.parallel(months, limit: 4) { m -> [Fixture]? in
            guard let j = try? await APIClient.shared.json("\(ESPN.site)/\(slug)/scoreboard?dates=\(m)&limit=300", ttl: 600) else { return nil }
            return ESPN.scoreboard(j, slug: slug)
        }
        if lists.allSatisfy({ $0 == nil }) { throw APIError.offline }
        var seen = Set<Int>()
        return lists.compactMap { $0 }.flatMap { $0 }.filter { seen.insert($0.id).inserted }.sorted { $0.kickoff < $1.kickoff }
    }

    private func summary(_ id: Int, force: Bool) async throws -> JDict {
        try await json("\(ESPN.site)/all/summary?event=\(id)", ttl: 15, force: force)
    }

    func matchCentre(_ id: Int, force: Bool = false) async throws -> MatchCentre {
        let j = try await summary(id, force: force)
        guard let mc = ESPN.matchCentre(j, fallbackSlug: "all") else { throw APIError.decoding("match") }
        return mc
    }

    func matchExtras(_ id: Int, country: String, force: Bool = false) async throws -> MatchExtras {
        let j = try await summary(id, force: false)
        guard let mc = ESPN.matchCentre(j, fallbackSlug: "all") else { throw APIError.decoding("match") }
        var ex = ESPN.extras(j, fixture: mc.fixture, country: country)
        if ex.table.isEmpty, let slug = mc.fixture.league.slug, slug != "all", let s = try? await standings(slug: slug) {
            ex = MatchExtras(headToHead: ex.headToHead, injuries: ex.injuries, odds: ex.odds, table: s.groups,
                             tableRows: s.groups.flatMap { $0 }.filter { [mc.fixture.home.id, mc.fixture.away.id].contains($0.team.id) },
                             form: ex.form, weather: ex.weather, broadcast: ex.broadcast, commentary: ex.commentary, capabilities: ex.capabilities)
        }
        ex.weather = await Weather.kickoff(city: mc.fixture.venue?.city, at: mc.fixture.kickoff)
        return ex
    }

    func playerPerformance(fixture: Int, player: Int) async throws -> MatchPlayer {
        let mc = try await matchCentre(fixture)
        guard let p = mc.players.first(where: { $0.id == player }) else { throw APIError.notFound }
        return p
    }

    // MARK: Teams

    private func clubSlug(_ id: Int) async -> String? {
        if let s = TeamDirectory.shared.slug(for: id) { return s }
        // Unknown team: probe the main leagues' team lists once (cached a day) to find it.
        for slug in LeagueCatalog.all.filter({ !$0.isCup }).map(\.slug) {
            if let t = try? await leagueTeams(slug), t.contains(where: { $0.id == id }) { return slug }
        }
        return nil
    }

    private func schedule(team id: Int, slugs: [String], upcoming: Bool) async -> [Fixture] {
        let suffix = upcoming ? "?fixture=true" : ""
        let lists = await Self.parallel(slugs, limit: 8) { slug -> [Fixture] in
            guard let j = try? await APIClient.shared.json("\(ESPN.site)/\(slug)/teams/\(id)/schedule\(suffix)", ttl: upcoming ? 300 : 900) else { return [] }
            return ESPN.schedule(j, slug: slug)
        }
        var seen = Set<Int>()
        return lists.flatMap { $0 }.filter { seen.insert($0.id).inserted }
    }

    private func competitionSlugs(team id: Int) async -> [String] {
        let isNational = TeamDirectory.shared.isNational(id)
        if isNational { return Array(LeagueCatalog.international) }
        guard let slug = await clubSlug(id) else { return LeagueCatalog.continentalClub }
        return LeagueCatalog.competitions(forClubSlug: slug)
    }

    /// Next fixtures across ALL the team's competitions (league, cups, continental, internationals).
    func teamUpcoming(_ id: Int, count: Int = 3) async throws -> [Fixture] {
        let slugs = await competitionSlugs(team: id)
        let all = await schedule(team: id, slugs: slugs, upcoming: true)
        let picked = WidgetSchedule.selectUpcoming(all, count: count)
        TeamDirectory.shared.persist(); TeamColors.shared.persist()
        return picked
    }

    func team(_ id: Int) async throws -> TeamDetail {
        let slugs = await competitionSlugs(team: id)
        let home = TeamDirectory.shared.slug(for: id) ?? slugs.first ?? "fifa.friendly"
        async let infoJ = try? json("\(ESPN.site)/\(home)/teams/\(id)", ttl: 86400)
        async let rosterJ = try? json("\(ESPN.site)/\(home)/teams/\(id)/roster", ttl: 21600)
        async let upcomingF = schedule(team: id, slugs: slugs, upcoming: true)
        async let recentF = schedule(team: id, slugs: slugs, upcoming: false)
        let (info, roster, upcoming, recent) = await (infoJ, rosterJ, upcomingF, recentF)
        let t = info?.d("team")
        guard let ref = ESPN.team(t) ?? upcoming.first.map({ $0.home.id == id ? $0.home : $0.away }) else { throw APIError.notFound }
        let venue = t?.d("franchise")?.d("venue") ?? t?.d("venue")
        return TeamDetail(
            team: TeamInfo(id: ref.id, name: ref.name, code: t?.s("abbreviation"), country: t?.s("location"), founded: nil,
                           national: TeamDirectory.shared.isNational(id), logo: ref.logo),
            venue: venue.map { VenueInfo(id: $0.i("id"), name: $0.s("fullName"), city: $0.d("address")?.s("city"), capacity: $0.i("capacity"), image: nil) },
            upcoming: WidgetSchedule.selectUpcoming(upcoming, count: 10),
            recent: recent.filter(\.status.isFinished).sorted { $0.kickoff > $1.kickoff }.prefix(10).map { $0 },
            squad: roster.map(ESPN.squad) ?? [])
    }

    // MARK: Competitions

    func leagueUpcoming(_ id: Int, count: Int = 6) async throws -> [Fixture] {
        guard let slug = LeagueCatalog.slug(for: id) else { throw APIError.notFound }
        let now = Date()
        return WidgetSchedule.selectUpcoming(try await monthFixtures(slug, from: now, to: now.addingTimeInterval(45 * 86400)), count: count)
    }

    func leagues() async throws -> [LeagueSummary] {
        LeagueCatalog.all.map {
            LeagueSummary(id: ESPN.leagueID($0.slug), name: $0.name, type: $0.isCup ? "Cup" : "League",
                          logo: LeagueCatalog.logo($0.slug), country: $0.country, countryCode: nil, flag: nil, season: nil, slug: $0.slug)
        }
    }

    func leagueTeams(_ slug: String) async throws -> [SearchTeam] {
        ESPN.leagueTeams(try await json("\(ESPN.site)/\(slug)/teams", ttl: 86400), slug: slug)
    }
    func leagueTeams(id: Int) async throws -> [SearchTeam] {
        guard let slug = LeagueCatalog.slug(for: id) else { return [] }
        let t = try await leagueTeams(slug)
        TeamDirectory.shared.persist(); TeamColors.shared.persist()
        return t
    }

    func standings(slug: String) async throws -> StandingsEnvelope {
        let j = try await json("\(ESPN.core)/\(slug)/standings", ttl: 600)
        return StandingsEnvelope(season: j.d("season")?.i("year") ?? Calendar.current.component(.year, from: .now), groups: ESPN.standings(j))
    }
    func standings(_ id: Int) async throws -> StandingsEnvelope {
        guard let slug = LeagueCatalog.slug(for: id) else { throw APIError.notFound }
        return try await standings(slug: slug)
    }

    func leagueFixtures(_ id: Int, from: Date, to: Date) async throws -> [Fixture] {
        guard let slug = LeagueCatalog.slug(for: id) else { throw APIError.notFound }
        return try await monthFixtures(slug, from: from, to: to).filter { $0.kickoff >= from && $0.kickoff <= to }
    }

    // MARK: Players / search / news

    func player(_ id: Int, season: Int? = nil) async throws -> PlayerDetail {
        let j = try await json("\(ESPN.web)/common/v3/sports/soccer/athletes/\(id)", ttl: 3600)
        guard let p = ESPN.player(j) else { throw APIError.notFound }
        TeamDirectory.shared.persist(); TeamColors.shared.persist()
        return p
    }

    func search(_ q: String) async throws -> SearchResults {
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        var j = (try? await json("\(ESPN.web)/search/v2?query=\(enc)&limit=40", ttl: 3600)) ?? [:]
        j["_query"] = q
        let r = ESPN.search(j)
        TeamDirectory.shared.persist(); TeamColors.shared.persist()
        return r
    }

    func news(myClub: TeamRef?, teams: [TeamRef], players: [String], leagues: [LeagueRef]) async throws -> [NewsArticle] {
        var urls: [String] = []
        for t in ([myClub].compactMap { $0 } + teams).prefix(4) {
            if let slug = TeamDirectory.shared.slug(for: t.id) { urls.append("\(ESPN.site)/\(slug)/news?team=\(t.id)&limit=15") }
        }
        for l in leagues.prefix(4) { if let s = l.slug { urls.append("\(ESPN.site)/\(s)/news?limit=15") } }
        urls.append("\(ESPN.site)/eng.1/news?limit=10")
        let espn = await Self.parallel(urls, limit: 6) { u -> [NewsArticle] in
            guard let j = try? await APIClient.shared.json(u, ttl: 900) else { return [] }
            return ESPN.news(j)
        }.flatMap { $0 }
        let bbc = (try? await RSS.fetch("https://feeds.bbci.co.uk/sport/football/rss.xml", publisher: "BBC Sport")) ?? []
        let guardian = (try? await RSS.fetch("https://www.theguardian.com/football/rss", publisher: "The Guardian")) ?? []
        var topics: [(String, Int)] = teams.map { ($0.name, 3) } + players.map { ($0, 3) } + leagues.map { ($0.name, 2) }
        if let club = myClub { topics.insert((club.name, 5), at: 0) }
        var seen = Set<String>()
        return (espn + bbc + guardian).compactMap { a -> (NewsArticle, Int)? in
            guard seen.insert(a.headline.lowercased()).inserted else { return nil }
            let text = (a.headline + " " + a.summary).lowercased()
            let matched = topics.filter { text.contains($0.0.lowercased()) }
            var x = a; x.matchedTopics = matched.map(\.0)
            return (x, matched.reduce(0) { $0 + $1.1 })
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : ($0.0.publishedAt ?? .distantPast) > ($1.0.publishedAt ?? .distantPast) }
        .prefix(60).map(\.0)
    }
}

// MARK: - RSS (free publisher feeds)

enum RSS {
    static func fetch(_ url: String, publisher: String) async throws -> [NewsArticle] {
        let d = try await APIClient.shared.data(url, ttl: 900)
        guard let xml = String(data: d, encoding: .utf8) else { return [] }
        return parse(xml, publisher: publisher)
    }

    static func parse(_ xml: String, publisher: String) -> [NewsArticle] {
        func tag(_ name: String, in block: String) -> String? {
            guard let r = block.range(of: "<\(name)[^>]*>([\\s\\S]*?)</\(name)>", options: [.regularExpression, .caseInsensitive]) else { return nil }
            var inner = String(block[r])
            inner = inner.replacingOccurrences(of: "^<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "</[^>]+>$", with: "", options: .regularExpression)
            return decode(inner)
        }
        func attr(_ pattern: String, in block: String) -> String? {
            guard let r = block.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
            let s = String(block[r])
            guard let u = s.range(of: "url=\"[^\"]+\"", options: .regularExpression) else { return nil }
            return String(s[u].dropFirst(5).dropLast())
        }
        var out: [NewsArticle] = []
        var rest = xml[...]
        while let r = rest.range(of: "<item[\\s\\S]*?</item>", options: .regularExpression) {
            let block = String(rest[r]); rest = rest[r.upperBound...]
            guard let title = tag("title", in: block), let linkS = tag("link", in: block), let link = URL(string: linkS) else { continue }
            let summary = String((tag("description", in: block) ?? "").prefix(280))
            let date = tag("pubDate", in: block).flatMap { s -> Date? in
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"; return f.date(from: s)
            }
            let image = attr("<media:(thumbnail|content)[^>]*>", in: block).flatMap(URL.init(string:))
            out.append(NewsArticle(id: link.absoluteString, headline: title, summary: summary, image: image, url: link,
                                   publisher: publisher, publishedAt: date, kind: NewsClassifier.classify(title, summary)))
        }
        return out
    }

    static func decode(_ s: String) -> String {
        s.replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: "")
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Weather (Open-Meteo, free, no key)

enum Weather {
    static let wmo: [Int: String] = [0: "Clear", 1: "Mainly clear", 2: "Partly cloudy", 3: "Overcast", 45: "Fog", 48: "Fog",
        51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle", 61: "Light rain", 63: "Rain", 65: "Heavy rain",
        71: "Light snow", 73: "Snow", 75: "Heavy snow", 80: "Showers", 81: "Showers", 82: "Heavy showers", 95: "Thunderstorm"]

    /// Forecast exists ~16 days ahead; outside that we return nil rather than guess.
    static func kickoff(city: String?, at kickoff: Date) async -> PitchPulse_Weather? {
        guard let city, !city.isEmpty else { return nil }
        let days = kickoff.timeIntervalSinceNow / 86400
        guard days < 15, days > -1 else { return nil }
        let name = city.split(separator: ",").first.map(String.init) ?? city
        let enc = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        guard let geo = try? await APIClient.shared.json("https://geocoding-api.open-meteo.com/v1/search?count=1&name=\(enc)", ttl: 86400 * 30),
              let place = geo.a("results").first, let lat = place.dbl("latitude"), let lon = place.dbl("longitude") else { return nil }
        let day = ESPN.ymd(kickoff)
        let dayISO = "\(day.prefix(4))-\(day.dropFirst(4).prefix(2))-\(day.suffix(2))"
        guard let wx = try? await APIClient.shared.json("https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&hourly=temperature_2m,weather_code,precipitation_probability,wind_speed_10m&timezone=UTC&start_date=\(dayISO)&end_date=\(dayISO)", ttl: 1800),
              let hourly = wx.d("hourly"), let times = hourly["time"] as? [String] else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH':00'"
        guard let idx = times.firstIndex(of: f.string(from: kickoff)) else { return nil }
        func n(_ k: String) -> Double? { (hourly[k] as? [Any])?[safe: idx].flatMap { ($0 as? NSNumber)?.doubleValue } }
        guard let t = n("temperature_2m") else { return nil }
        let code = Int(n("weather_code") ?? -1)
        return PitchPulse_Weather(source: "Open-Meteo forecast", place: "\(place.s("name") ?? name), \(place.s("country") ?? "")",
                                  temperatureC: t, condition: wmo[code] ?? "—", code: code,
                                  precipitationChance: n("precipitation_probability").map { Int($0) }, windKph: n("wind_speed_10m"))
    }
}

typealias PitchPulse_Weather = WeatherInfo

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
