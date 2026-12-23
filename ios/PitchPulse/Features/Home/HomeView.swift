import SwiftUI

@Observable @MainActor
final class HomeModel {
    var myClubNext: [Fixture] = []
    var myClubRecent: Fixture?
    var today: [Fixture] = []
    var loading = true
    var error: Error?
    var stale = false

    func load(prefs: Preferences, force: Bool = false) async {
        error = nil
        let clubID = prefs.myClub?.id
        async let todayTask = APIClient.shared.fixtures(on: .now, timeZone: prefs.timeZone, force: force)
        async let clubTask = Self.upcoming(clubID)
        async let recentTask = Self.lastResult(clubID)
        do {
            today = try await todayTask
        } catch { self.error = error }
        myClubNext = await clubTask
        myClubRecent = await recentTask
        loading = false
    }

    func refreshLive(prefs: Preferences) async {
        if let fresh = try? await APIClient.shared.refreshLive(today, on: .now, timeZone: prefs.timeZone) { withAnimation(.snappy) { today = fresh } }
        if let id = prefs.myClub?.id, myClubNext.first?.status.isLive == true || (myClubNext.first.map { abs($0.kickoff.timeIntervalSinceNow) < 1200 } ?? false) {
            myClubNext = await Self.upcoming(id)
        }
    }

    private static func upcoming(_ id: Int?) async -> [Fixture] {
        guard let id else { return [] }
        return (try? await APIClient.shared.teamUpcoming(id, count: 3)) ?? []
    }
    private static func lastResult(_ id: Int?) async -> Fixture? {
        guard let id, let detail = try? await APIClient.shared.team(id) else { return nil }
        return detail.recent.first { $0.status.isFinished }
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var vm = HomeModel()

    private var followed: Set<Int> { model.prefs.followedTeamIDs }
    private var followedLeagues: Set<Int> { Set(model.prefs.leagues.map(\.id)) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PP.S.xl) {
                header
                if vm.loading && vm.today.isEmpty {
                    Skeleton(height: 210, radius: PP.R.hero)
                    SkeletonList(count: 4)
                } else if let err = vm.error, vm.today.isEmpty {
                    ErrorState(error: err) { Task { await vm.load(prefs: model.prefs, force: true) } }
                } else {
                    myClubSection
                    liveSection
                    forYouSection
                    leaguesSection
                }
            }
            .padding(.horizontal, PP.S.lg)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .refreshable { await vm.load(prefs: model.prefs, force: true) }
        .task(id: model.prefs.myClub?.id) { await vm.load(prefs: model.prefs) }
        .task {
            // Live refresh loop while Home is on screen.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                if vm.today.contains(where: { $0.status.isLive || ($0.status.isScheduled && abs($0.kickoff.timeIntervalSinceNow) < 1200) }) {
                    await vm.refreshLive(prefs: model.prefs)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image("BrandMark").resizable().scaledToFit().frame(width: 30, height: 30)
            Text("PitchPulse").font(.system(size: 26, weight: .heavy)).foregroundStyle(PP.C.text)
            Spacer()
            Text(Fmt.dayShort(.now, tz: model.prefs.timeZone)).font(PP.F.caption).foregroundStyle(PP.C.text2)
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var myClubSection: some View {
        if let club = model.prefs.myClub {
            VStack(alignment: .leading, spacing: PP.S.md) {
                SectionHeader(title: "My Club", subtitle: club.name, action: ("Club page", { model.open(.team(club.id)) }))
                if let next = vm.myClubNext.first {
                    NavigationLink(value: Route.match(next.id)) {
                        HeroMatchCard(fixture: next, label: next.status.isLive ? nil : "NEXT")
                    }.buttonStyle(PressableStyle())
                    if vm.myClubNext.count > 1 {
                        Card(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(vm.myClubNext.dropFirst()) { f in
                                    NavigationLink(value: Route.match(f.id)) { MatchRow(fixture: f, highlight: [club.id]) }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                } else {
                    Card { EmptyState(icon: "calendar", title: "No scheduled fixtures", message: "The provider hasn't published \(club.name)'s next fixture yet.") }
                }
                if let last = vm.myClubRecent {
                    NavigationLink(value: Route.match(last.id)) {
                        Card(padding: 0) { VStack(alignment: .leading, spacing: 0) {
                            Text("LAST RESULT").font(PP.F.eyebrow).foregroundStyle(PP.C.text3).padding([.top, .horizontal], PP.S.md)
                            MatchRow(fixture: last, highlight: [club.id])
                        } }
                    }.buttonStyle(.plain)
                }
            }
        } else {
            Button { model.tab = .me } label: {
                Card { HStack { Image(systemName: "star.circle.fill").font(.title).foregroundStyle(PP.C.pulse)
                    VStack(alignment: .leading) { Text("Choose My Club").font(PP.F.headline); Text("Get your club first everywhere — home, widgets and alerts.").font(PP.F.caption).foregroundStyle(PP.C.text2) }
                } }
            }.buttonStyle(.plain)
        }
    }

    @ViewBuilder private var liveSection: some View {
        let live = vm.today.filter { $0.status.isLive }
            .sorted { ($0.involves(followed) ? 0 : 1, followedLeagues.contains($0.league.id) ? 0 : 1) < ($1.involves(followed) ? 0 : 1, followedLeagues.contains($1.league.id) ? 0 : 1) }
        if !live.isEmpty {
            VStack(alignment: .leading, spacing: PP.S.md) {
                SectionHeader(title: "Live now", subtitle: "\(live.count) matches", action: ("All", { model.tab = .matches }))
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(live.prefix(12)) { f in
                            NavigationLink(value: Route.match(f.id)) { LiveTile(fixture: f) }.buttonStyle(PressableStyle())
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder private var forYouSection: some View {
        let mine = vm.today.filter { $0.involves(followed) }
        if !mine.isEmpty {
            VStack(alignment: .leading, spacing: PP.S.md) {
                SectionHeader(title: "Today · Your teams")
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(mine) { f in
                            NavigationLink(value: Route.match(f.id)) { MatchRow(fixture: f, highlight: followed) }.buttonStyle(.plain)
                            if f.id != mine.last?.id { Divider().overlay(PP.C.stroke).padding(.leading, 70) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var leaguesSection: some View {
        let groups = Dictionary(grouping: vm.today.filter { followedLeagues.contains($0.league.id) }, by: \.league.id)
        ForEach(model.prefs.leagues.filter { groups[$0.id] != nil }) { league in
            VStack(alignment: .leading, spacing: PP.S.md) {
                SectionHeader(title: league.name, action: ("Table", { model.open(.league(league.id, league.name)) }))
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(groups[league.id] ?? []) { f in
                            NavigationLink(value: Route.match(f.id)) { MatchRow(fixture: f, highlight: followed) }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

struct LiveTile: View {
    let fixture: Fixture
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { LiveBadge(text: fixture.status.shortLabel); Spacer()
                Crest(url: fixture.league.logo, size: 14) }
            ForEach([fixture.home, fixture.away], id: \.id) { t in
                HStack(spacing: 8) {
                    Crest(url: t.logo, name: t.name, size: 22)
                    Text(t.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).foregroundStyle(PP.C.text)
                    Spacer(minLength: 2)
                    Text("\((t.id == fixture.home.id ? fixture.goals.home : fixture.goals.away) ?? 0)").font(PP.F.score(18)).foregroundStyle(PP.C.text)
                        .contentTransition(.numericText())
                }
            }
        }
        .padding(14)
        .frame(width: 210)
        .background(PP.C.surface, in: RoundedRectangle(cornerRadius: PP.R.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PP.R.card, style: .continuous).strokeBorder(PP.C.live.opacity(0.25)))
    }
}
