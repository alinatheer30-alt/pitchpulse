import WidgetKit
import SwiftUI
import UIKit

@main
struct PitchPulseWidgets: WidgetBundle {
    var body: some Widget {
        ClubWidget()
        LeagueWidget()
    }
}

// MARK: - Shared entry + loading

struct FixturesEntry: TimelineEntry {
    let date: Date
    let title: String
    let titleLogo: UIImage?
    let teamID: Int?
    let fixtures: [Fixture]
    let crests: [Int: UIImage]
    let timeZone: TimeZone
    let fetchedAt: Date?
    let message: String?

    static func placeholder(_ title: String) -> FixturesEntry {
        FixturesEntry(date: .now, title: title, titleLogo: nil, teamID: nil, fixtures: [], crests: [:], timeZone: .current, fetchedAt: nil, message: nil)
    }
}

enum WidgetLoader {
    /// Downloads and downsamples crests up front — widget views can't load images asynchronously.
    static func crests(for urls: [Int: URL]) async -> [Int: UIImage] {
        await withTaskGroup(of: (Int, UIImage?).self) { group in
            for (id, url) in urls {
                group.addTask { (id, await ImagePipeline.shared.image(for: url, pixelSize: 96)) }
            }
            var out: [Int: UIImage] = [:]
            for await (id, img) in group { if let img { out[id] = img } }
            return out
        }
    }

    static func nextRefresh(for fixtures: [Fixture], now: Date = .now) -> Date { WidgetSchedule.nextRefresh(for: fixtures, now: now) }
    static func pruneForOffline(_ list: [Fixture], now: Date = .now) -> [Fixture] { WidgetSchedule.pruneForOffline(list, now: now) }

    static func cacheKey(_ name: String) -> String { "widget.cache.\(name)" }
    static func save(_ fixtures: [Fixture], key: String) {
        if let d = try? JSON.encoder.encode(fixtures) { AppGroup.defaults.set(d, forKey: cacheKey(key)) }
    }
    static func load(key: String) -> [Fixture] {
        guard let d = AppGroup.defaults.data(forKey: cacheKey(key)) else { return [] }
        return (try? JSON.decoder.decode([Fixture].self, from: d)) ?? []
    }
}

// MARK: - Club widget

struct ClubProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FixturesEntry { .placeholder("My Club") }
    func snapshot(for configuration: ClubWidgetIntent, in context: Context) async -> FixturesEntry { await entry(for: configuration) }
    func timeline(for configuration: ClubWidgetIntent, in context: Context) async -> Timeline<FixturesEntry> {
        let e = await entry(for: configuration)
        return Timeline(entries: [e], policy: .after(WidgetLoader.nextRefresh(for: e.fixtures)))
    }

    private func entry(for c: ClubWidgetIntent) async -> FixturesEntry {
        let prefs = Preferences.load()
        let target: (id: Int, name: String, logo: URL?)?
        if c.useMyClub, let club = prefs.myClub { target = (club.id, club.name, club.logo) }
        else if let t = c.team { target = (t.id, t.name, t.logo) }
        else { target = nil }
        guard let target else {
            return FixturesEntry(date: .now, title: "PitchPulse", titleLogo: nil, teamID: nil, fixtures: [], crests: [:], timeZone: prefs.timeZone, fetchedAt: nil,
                                 message: c.useMyClub ? "Open PitchPulse and choose My Club" : "Edit widget to choose a team")
        }
        var fixtures: [Fixture] = []
        var fetchedAt: Date?
        var message: String?
        do {
            fixtures = try await APIClient.shared.teamUpcoming(target.id, count: 3)
            fetchedAt = .now
            WidgetLoader.save(fixtures, key: "team.\(target.id)")
        } catch {
            fixtures = WidgetLoader.pruneForOffline(WidgetLoader.load(key: "team.\(target.id)"))
            message = fixtures.isEmpty ? "Can't reach PitchPulse right now" : nil
        }
        if fixtures.isEmpty && message == nil { message = "No fixtures published yet" }
        var urls: [Int: URL] = [:]
        if let l = target.logo { urls[target.id] = l }
        for f in fixtures.prefix(3) { if let u = f.home.logo { urls[f.home.id] = u }; if let u = f.away.logo { urls[f.away.id] = u } }
        let crests = await WidgetLoader.crests(for: urls)
        return FixturesEntry(date: .now, title: target.name, titleLogo: crests[target.id], teamID: target.id, fixtures: fixtures, crests: crests, timeZone: prefs.timeZone, fetchedAt: fetchedAt, message: message)
    }
}

struct ClubWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PitchPulseClub", intent: ClubWidgetIntent.self, provider: ClubProvider()) { entry in
            ClubWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Next match")
        .description("My Club, any club or national team — next opponent, date and kick-off.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - League widget

struct LeagueProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FixturesEntry { .placeholder("Premier League") }
    func snapshot(for configuration: LeagueWidgetIntent, in context: Context) async -> FixturesEntry { await entry(for: configuration, family: context.family) }
    func timeline(for configuration: LeagueWidgetIntent, in context: Context) async -> Timeline<FixturesEntry> {
        let e = await entry(for: configuration, family: context.family)
        return Timeline(entries: [e], policy: .after(WidgetLoader.nextRefresh(for: e.fixtures)))
    }

    private func entry(for c: LeagueWidgetIntent, family: WidgetFamily) async -> FixturesEntry {
        let prefs = Preferences.load()
        let league = c.league.map { ($0.id, $0.name, $0.logo) } ?? prefs.leagues.first.map { ($0.id, $0.name, $0.logo) }
        guard let league else {
            return FixturesEntry(date: .now, title: "PitchPulse", titleLogo: nil, teamID: nil, fixtures: [], crests: [:], timeZone: prefs.timeZone, fetchedAt: nil, message: "Edit widget to choose a competition")
        }
        let (id, name, logo) = league
        let count = family == .systemLarge ? 7 : 3
        var fixtures: [Fixture] = []
        var fetchedAt: Date?
        var message: String?
        do {
            fixtures = try await APIClient.shared.leagueUpcoming(id, count: count)
            fetchedAt = .now
            WidgetLoader.save(fixtures, key: "league.\(id)")
        } catch {
            fixtures = WidgetLoader.pruneForOffline(WidgetLoader.load(key: "league.\(id)"))
            message = fixtures.isEmpty ? "Can't reach PitchPulse right now" : nil
        }
        if fixtures.isEmpty && message == nil { message = "No fixtures published yet" }
        var urls: [Int: URL] = [:]
        for f in fixtures.prefix(count) { if let u = f.home.logo { urls[f.home.id] = u }; if let u = f.away.logo { urls[f.away.id] = u } }
        if let logo { urls[-id] = logo }
        let crests = await WidgetLoader.crests(for: urls)
        return FixturesEntry(date: .now, title: name, titleLogo: crests[-id], teamID: nil, fixtures: Array(fixtures.prefix(count)), crests: crests, timeZone: prefs.timeZone, fetchedAt: fetchedAt, message: message)
    }
}

struct LeagueWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PitchPulseLeague", intent: LeagueWidgetIntent.self, provider: LeagueProvider()) { entry in
            LeagueWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Competition fixtures")
        .description("Upcoming fixtures from any league or competition.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Views

struct WidgetBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x141A24), Color(hex: 0x07090D)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [PP.C.pulse.opacity(0.16), .clear], center: .topLeading, startRadius: 0, endRadius: 180)
        }
    }
}

struct CrestImage: View {
    let image: UIImage?
    var size: CGFloat
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else { Image(systemName: "shield.fill").resizable().scaledToFit().foregroundStyle(PP.C.text3).padding(size * 0.15) }
        }
        .frame(width: size, height: size)
    }
}

struct ClubWidgetView: View {
    let entry: FixturesEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let next = entry.fixtures.first, let teamID = entry.teamID {
            switch family {
            case .accessoryInline:
                Text("\(next.isHome(teamID) ? "vs" : "@") \(next.opponent(of: teamID).name) · \(Fmt.dayShort(next.kickoff, tz: entry.timeZone)) \(Fmt.time(next.kickoff, tz: entry.timeZone))")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title).font(.headline).widgetAccentable()
                    Text("\(next.isHome(teamID) ? "vs" : "@") \(next.opponent(of: teamID).name)").font(.caption)
                    Text(next.status.isLive ? "LIVE \(next.goals.home ?? 0)–\(next.goals.away ?? 0)" : "\(Fmt.dayShort(next.kickoff, tz: entry.timeZone)) \(Fmt.time(next.kickoff, tz: entry.timeZone))").font(.caption2)
                }
            case .systemMedium: medium(next, teamID)
            default: small(next, teamID)
            }
        } else {
            emptyView
        }
    }

    private func small(_ f: Fixture, _ teamID: Int) -> some View {
        let opp = f.opponent(of: teamID)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                CrestImage(image: entry.titleLogo, size: 22)
                Spacer()
                if f.status.isLive { liveTag(f) } else { Text(f.isHome(teamID) ? "HOME" : "AWAY").font(.system(size: 9, weight: .heavy)).foregroundStyle(PP.C.text3) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                CrestImage(image: entry.crests[opp.id], size: 28)
                Text(opp.name).font(.system(size: 14, weight: .bold)).foregroundStyle(PP.C.text).lineLimit(2).minimumScaleFactor(0.8)
            }
            if f.status.isLive {
                Text("\(f.goals.home ?? 0) – \(f.goals.away ?? 0)").font(PP.F.score(22)).foregroundStyle(PP.C.text)
            } else {
                Text(Fmt.time(f.kickoff, tz: entry.timeZone)).font(PP.F.score(22)).foregroundStyle(PP.C.pulse)
                Text(Fmt.day(f.kickoff, tz: entry.timeZone)).font(.system(size: 11, weight: .semibold)).foregroundStyle(PP.C.text2)
            }
            Text(f.league.name).font(.system(size: 9, weight: .semibold)).foregroundStyle(PP.C.text3).lineLimit(1)
        }
        .widgetURL(URL(string: "pitchpulse://match/\(f.id)"))
    }

    private func medium(_ f: Fixture, _ teamID: Int) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    CrestImage(image: entry.titleLogo, size: 18)
                    Text(entry.title.uppercased()).font(.system(size: 10, weight: .heavy)).foregroundStyle(PP.C.text2).lineLimit(1)
                }
                HStack(spacing: 10) {
                    CrestImage(image: entry.crests[f.home.id], size: 38)
                    VStack(spacing: 2) {
                        if f.status.isLive {
                            Text("\(f.goals.home ?? 0)–\(f.goals.away ?? 0)").font(PP.F.score(24)).foregroundStyle(PP.C.text)
                            liveTag(f)
                        } else {
                            Text(Fmt.time(f.kickoff, tz: entry.timeZone)).font(PP.F.score(22)).foregroundStyle(PP.C.pulse)
                            Text(Fmt.day(f.kickoff, tz: entry.timeZone)).font(.system(size: 10, weight: .semibold)).foregroundStyle(PP.C.text2)
                        }
                    }
                    .frame(minWidth: 64)
                    CrestImage(image: entry.crests[f.away.id], size: 38)
                }
                Text("\(f.isHome(teamID) ? "vs" : "@") \(f.opponent(of: teamID).name)").font(.system(size: 13, weight: .bold)).foregroundStyle(PP.C.text).lineLimit(1)
                Text(f.league.name).font(.system(size: 10, weight: .semibold)).foregroundStyle(PP.C.text3).lineLimit(1)
            }
            .widgetURL(URL(string: "pitchpulse://match/\(f.id)"))
            if entry.fixtures.count > 1 {
                Rectangle().fill(PP.C.stroke).frame(width: 1)
                VStack(alignment: .leading, spacing: 10) {
                    Text("THEN").font(.system(size: 9, weight: .heavy)).foregroundStyle(PP.C.text3)
                    ForEach(entry.fixtures.dropFirst().prefix(2)) { g in
                        Link(destination: URL(string: "pitchpulse://match/\(g.id)")!) {
                            HStack(spacing: 6) {
                                CrestImage(image: entry.crests[g.opponent(of: teamID).id], size: 18)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(g.opponent(of: teamID).name).font(.system(size: 11, weight: .bold)).foregroundStyle(PP.C.text).lineLimit(1)
                                    Text("\(Fmt.dayShort(g.kickoff, tz: entry.timeZone)) · \(Fmt.time(g.kickoff, tz: entry.timeZone))").font(.system(size: 9.5)).foregroundStyle(PP.C.text2)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func liveTag(_ f: Fixture) -> some View {
        Text("● \(f.status.shortLabel)").font(.system(size: 9.5, weight: .heavy)).foregroundStyle(PP.C.live)
    }

    private var emptyView: some View {
        VStack(alignment: .leading, spacing: 6) {
            CrestImage(image: entry.titleLogo, size: 24)
            Spacer()
            Text(entry.title).font(.system(size: 13, weight: .bold)).foregroundStyle(PP.C.text)
            Text(entry.message ?? "No fixtures").font(.system(size: 11)).foregroundStyle(PP.C.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LeagueWidgetView: View {
    let entry: FixturesEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                CrestImage(image: entry.titleLogo, size: 18)
                Text(entry.title).font(.system(size: 12, weight: .heavy)).foregroundStyle(PP.C.text).lineLimit(1)
                Spacer()
                if let t = entry.fetchedAt { Text(Fmt.time(t, tz: entry.timeZone)).font(.system(size: 9)).foregroundStyle(PP.C.text3) }
            }
            if entry.fixtures.isEmpty {
                Spacer()
                Text(entry.message ?? "No fixtures").font(.system(size: 12)).foregroundStyle(PP.C.text2)
                Spacer()
            } else {
                ForEach(entry.fixtures) { f in
                    Link(destination: URL(string: "pitchpulse://match/\(f.id)")!) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(Fmt.dayShort(f.kickoff, tz: entry.timeZone)).font(.system(size: 9, weight: .semibold)).foregroundStyle(PP.C.text3)
                                if f.status.isLive { Text("● \(f.status.shortLabel)").font(.system(size: 11, weight: .heavy)).foregroundStyle(PP.C.live) }
                                else { Text(Fmt.time(f.kickoff, tz: entry.timeZone)).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(PP.C.pulse) }
                            }
                            .frame(width: 58, alignment: .leading)
                            CrestImage(image: entry.crests[f.home.id], size: 18)
                            Text(f.home.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(PP.C.text).lineLimit(1)
                            Spacer(minLength: 2)
                            if f.status.isLive { Text("\(f.goals.home ?? 0)–\(f.goals.away ?? 0)").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(PP.C.text) }
                            else { Text("v").font(.system(size: 10)).foregroundStyle(PP.C.text3) }
                            Spacer(minLength: 2)
                            Text(f.away.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(PP.C.text).lineLimit(1)
                            CrestImage(image: entry.crests[f.away.id], size: 18)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}
