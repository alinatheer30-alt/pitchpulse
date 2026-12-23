import SwiftUI

@Observable @MainActor
final class MatchCentreModel {
    let id: Int
    var core: MatchCentre?
    var extras: MatchExtras?
    var channels: [String: [String]] = [:]
    var error: Error?
    var extrasError: Error?

    init(id: Int) { self.id = id }

    /// Core first (score, events, lineups), extras progressively — the header appears fast.
    func load(country: String, force: Bool = false) async {
        do {
            let c = try await APIClient.shared.matchCentre(id, force: force)
            withAnimation(.snappy) { core = c }
            error = nil
            channels = await APIClient.shared.channelGuide()?.channels(for: c.fixture) ?? channels
        } catch { if core == nil { self.error = error } }
        do {
            let e = try await APIClient.shared.matchExtras(id, country: country, force: force)
            withAnimation(.easeOut) { extras = e }
            extrasError = nil
        } catch { if extras == nil { extrasError = error } }
    }

    var isLive: Bool { core?.fixture.status.isLive ?? false }
}

enum MatchTab: Hashable {
    case overview, analysis, timeline, lineups, stats, table, h2h, odds, tv, commentary
    var title: String {
        switch self {
        case .overview: return "Overview"
        case .analysis: return "Analysis"
        case .timeline: return "Timeline"
        case .lineups: return "Line-ups"
        case .stats: return "Stats"
        case .table: return "Table"
        case .h2h: return "H2H"
        case .odds: return "Odds"
        case .tv: return "TV"
        case .commentary: return "Commentary"
        }
    }
}

struct MatchCentreView: View {
    let fixtureID: Int
    @Environment(AppModel.self) private var model
    @State private var vm: MatchCentreModel
    @State private var tab: MatchTab = .overview
    @State private var playerSheet: PlayerSheetTarget?

    init(fixtureID: Int) {
        self.fixtureID = fixtureID
        _vm = State(initialValue: MatchCentreModel(id: fixtureID))
        #if DEBUG
        if let t = DebugLaunch.matchTab { _tab = State(initialValue: t) }
        #endif
    }

    private var tabs: [MatchTab] {
        var t: [MatchTab] = [.overview]
        if let c = vm.core {
            t.append(.analysis)
            if !c.events.isEmpty || !c.fixture.status.isScheduled { t.append(.timeline) }
            t.append(.lineups)
            if !c.statistics.isEmpty { t.append(.stats) }
        }
        if let e = vm.extras {
            if !e.table.isEmpty { t.append(.table) }
            t.append(.h2h)
            if e.odds.preMatch != nil || e.odds.live != nil { t.append(.odds) }
            t.append(.tv)
            if let c = e.commentary, !c.isEmpty { t.append(.commentary) }
        }
        return t
    }

    var body: some View {
        Group {
            if let core = vm.core {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PP.S.lg, pinnedViews: [.sectionHeaders]) {
                        MatchHeader(core: core)
                            .padding(.horizontal, PP.S.lg)
                        if tab != .analysis, !core.fixture.status.isDisrupted {
                            Button { withAnimation { tab = .analysis } } label: {
                                Label(core.fixture.status.isScheduled ? "Predict this match" : "Analyse this match", systemImage: "waveform.path.ecg")
                            }
                            .buttonStyle(PrimaryButtonStyle()).padding(.horizontal, PP.S.lg)
                        }
                        if core.stale == true { StaleBanner().padding(.horizontal, PP.S.lg) }
                        Section {
                            tabContent(core).padding(.horizontal, PP.S.lg).padding(.bottom, 40)
                                .id(tab)
                                .transition(.opacity)
                        } header: {
                            SegmentBar(items: tabs.map { ($0, $0.title) }, selection: $tab)
                                .padding(.vertical, 8)
                                .background(PP.C.bg)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .refreshable { await vm.load(country: model.prefs.broadcastCountry, force: true) }
            } else if let err = vm.error {
                ErrorState(error: err) { Task { await vm.load(country: model.prefs.broadcastCountry, force: true) } }
            } else {
                VStack(spacing: 14) { Skeleton(height: 190, radius: PP.R.hero); SkeletonList(count: 5) }.padding(PP.S.lg)
                Spacer()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if let f = vm.core?.fixture {
                    HStack(spacing: 6) {
                        Crest(url: f.league.logo, size: 16)
                        Text(f.league.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let f = vm.core?.fixture { ShareLink(item: shareText(f)) { Image(systemName: "square.and.arrow.up") } }
            }
        }
        .task { await vm.load(country: model.prefs.broadcastCountry) }
        .task {
            // Live polling: 15 s while live, 60 s in the hour before kick-off.
            while !Task.isCancelled {
                let f = vm.core?.fixture
                let interval: Double = f?.status.isLive == true ? 15 : (f.map { $0.status.isScheduled && $0.kickoff.timeIntervalSinceNow < 3600 } ?? false) ? 60 : 300
                try? await Task.sleep(for: .seconds(interval))
                if f?.status.isFinished != true { await vm.load(country: model.prefs.broadcastCountry, force: true) }
            }
        }
        .sheet(item: $playerSheet) { target in
            PlayerMatchSheet(fixtureID: fixtureID, target: target).presentationDetents([.medium, .large]).presentationBackground(PP.C.bgRaised)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: (vm.core?.fixture.goals.home ?? 0) + (vm.core?.fixture.goals.away ?? 0))
    }

    @ViewBuilder private func tabContent(_ core: MatchCentre) -> some View {
        switch tab {
        case .overview: OverviewTab(core: core, extras: vm.extras, channels: vm.channels, openTab: { tab = $0 })
        case .analysis: AnalysisTab(core: core)
        case .timeline: TimelineTab(core: core)
        case .lineups: LineupsTab(core: core, onPlayer: { model.open(.player($0)) }, onRating: { playerSheet = $0 })
        case .stats: StatsTab(core: core)
        case .table: if let e = vm.extras { StandingsTable(groups: e.table, highlight: [core.fixture.home.id, core.fixture.away.id]) }
        case .h2h: if let e = vm.extras { H2HTab(fixture: core.fixture, items: e.headToHead) }
        case .odds: if let e = vm.extras { OddsTab(odds: e.odds) }
        case .tv: if let e = vm.extras { BroadcastTab(fixture: core.fixture, info: e.broadcast, channels: vm.channels) }
        case .commentary: if let e = vm.extras { CommentaryTab(items: e.commentary ?? []) }
        }
    }

    private func shareText(_ f: Fixture) -> String {
        f.status.isScheduled ? "\(f.home.name) v \(f.away.name) — \(Fmt.full(f.kickoff, tz: model.prefs.timeZone))"
            : "\(f.home.name) \(f.goals.home ?? 0)–\(f.goals.away ?? 0) \(f.away.name) (\(f.status.label))"
    }
}

struct PlayerSheetTarget: Identifiable, Hashable {
    let id: Int
    let name: String
    var photo: URL?
}

// MARK: - Header

struct MatchHeader: View {
    let core: MatchCentre
    @Environment(AppModel.self) private var model

    var body: some View {
        let f = core.fixture
        VStack(spacing: PP.S.lg) {
            HeroMatchCard(fixture: f, label: f.league.round)
                .overlay(alignment: .top) { teamTapTargets(f) }
            scorers(f)
        }
    }

    private func teamTapTargets(_ f: Fixture) -> some View {
        HStack {
            Button { model.open(.team(f.home.id)) } label: { Color.clear.frame(width: 110, height: 120) }
            Spacer()
            Button { model.open(.team(f.away.id)) } label: { Color.clear.frame(width: 110, height: 120) }
        }
        .padding(.top, 50).padding(.horizontal, 12)
    }

    @ViewBuilder private func scorers(_ f: Fixture) -> some View {
        let goals = core.events.filter { $0.isGoal }
        if !goals.isEmpty {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) { ForEach(goals.filter { $0.teamId == f.home.id }) { scorerLine($0) } }
                Spacer()
                Image(systemName: "soccerball").font(.system(size: 11)).foregroundStyle(PP.C.text3)
                Spacer()
                VStack(alignment: .trailing, spacing: 3) { ForEach(goals.filter { $0.teamId == f.away.id }) { scorerLine($0) } }
            }
            .padding(.horizontal, 8)
        }
    }

    private func scorerLine(_ e: MatchEvent) -> some View {
        let suffix = e.kind == "penaltyGoal" ? " (P)" : e.kind == "ownGoal" ? " (OG)" : ""
        return Text("\(Fmt.shortName(e.player?.name ?? "")) \(e.clock)\(suffix)")
            .font(PP.F.caption).foregroundStyle(PP.C.text2)
    }
}
