import SwiftUI

/// Competition ordering for the scores list (followed leagues always come first).
enum LeaguePriority {
    static let ids: [Int] = [1, 2, 4, 39, 140, 135, 78, 61, 3, 848, 5, 307, 9, 6, 7, 40, 141, 136, 79, 62]
    static func rank(_ id: Int) -> Int { ids.firstIndex(of: id) ?? 1000 }
}

@Observable @MainActor
final class MatchesModel {
    var byDay: [String: [Fixture]] = [:]
    var loadingDay: String?
    var error: Error?

    static func key(_ d: Date, tz: TimeZone) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = tz
        let x = c.dateComponents([.year, .month, .day], from: d)
        return "\(x.year!)-\(x.month!)-\(x.day!)"
    }

    func load(_ date: Date, tz: TimeZone, force: Bool = false) async {
        let k = Self.key(date, tz: tz)
        if byDay[k] == nil { loadingDay = k }
        do {
            byDay[k] = try await APIClient.shared.fixtures(on: date, timeZone: tz, force: force)
            error = nil
        } catch { if byDay[k] == nil { self.error = error } }
        if loadingDay == k { loadingDay = nil }
    }

    /// Live refresh: only re-downloads competitions with something live or about to start.
    func refresh(_ date: Date, tz: TimeZone) async {
        let k = Self.key(date, tz: tz)
        guard let current = byDay[k] else { return await load(date, tz: tz) }
        if let fresh = try? await APIClient.shared.refreshLive(current, on: date, timeZone: tz) {
            withAnimation(.snappy) { byDay[k] = fresh }
        }
    }
}

struct MatchesView: View {
    enum Filter: String, CaseIterable { case all = "All", live = "Live", following = "Following" }

    @Environment(AppModel.self) private var model
    @State private var vm = MatchesModel()
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var filter: Filter = .all
    @State private var collapsed: Set<Int> = []

    private var tz: TimeZone { model.prefs.timeZone }
    private var days: [Date] {
        var cal = Calendar.current; cal.timeZone = tz
        let today = cal.startOfDay(for: .now)
        return (-7...7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        VStack(spacing: 0) {
            DateStrip(days: days, selected: $selectedDay, tz: tz)
            filterBar
            content
        }
        .navigationTitle("Matches")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: selectedDay) { await vm.load(selectedDay, tz: tz) }
        .task(id: selectedDay) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                let list = vm.byDay[MatchesModel.key(selectedDay, tz: tz)] ?? []
                if list.contains(where: { $0.status.isLive || ($0.status.isScheduled && abs($0.kickoff.timeIntervalSinceNow) < 1200) }) {
                    await vm.refresh(selectedDay, tz: tz)
                }
            }
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(Filter.allCases, id: \.self) { f in
                Button { filter = f; Haptics.select() } label: {
                    HStack(spacing: 5) {
                        if f == .live { Circle().fill(PP.C.live).frame(width: 6, height: 6) }
                        Text(f.rawValue)
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(filter == f ? PP.C.pulseInk : PP.C.text2)
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(filter == f ? PP.C.pulse : PP.C.surface, in: Capsule())
                }.buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, PP.S.lg).padding(.vertical, 10)
    }

    @ViewBuilder private var content: some View {
        let key = MatchesModel.key(selectedDay, tz: tz)
        if let list = vm.byDay[key] {
            let groups = grouped(list)
            if groups.isEmpty {
                EmptyState(icon: filter == .live ? "dot.radiowaves.left.and.right" : "calendar.badge.exclamationmark",
                           title: filter == .live ? "Nothing live right now" : "No matches",
                           message: filter == .following ? "None of the teams or competitions you follow play on this day." : nil)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10, pinnedViews: []) {
                        ForEach(groups) { g in
                            leagueBlock(g.league, g.fixtures)
                        }
                    }
                    .padding(.horizontal, PP.S.lg).padding(.bottom, 40)
                }
                .refreshable { await vm.load(selectedDay, tz: tz, force: true) }
            }
        } else if let err = vm.error {
            ErrorState(error: err) { Task { await vm.load(selectedDay, tz: tz, force: true) } }
            Spacer()
        } else {
            ScrollView { SkeletonList(count: 8, height: 120).padding(PP.S.lg) }
        }
    }

    private func grouped(_ list: [Fixture]) -> [LeagueGroup] {
        let followed = model.prefs.followedTeamIDs
        let followedLeagues = Set(model.prefs.leagues.map(\.id))
        let filtered = list.filter {
            switch filter {
            case .all: return true
            case .live: return $0.status.isLive
            case .following: return $0.involves(followed) || followedLeagues.contains($0.league.id)
            }
        }
        let dict = Dictionary(grouping: filtered, by: \.league.id)
        return dict.values.compactMap { fx -> LeagueGroup? in
            guard let l = fx.first?.league else { return nil }
            return LeagueGroup(league: l, fixtures: fx.sorted { $0.timestamp < $1.timestamp || ($0.timestamp == $1.timestamp && $0.id < $1.id) })
        }
        .sorted { a, b in
            let fa = a.fixtures.contains { $0.involves(followed) } || followedLeagues.contains(a.league.id)
            let fb = b.fixtures.contains { $0.involves(followed) } || followedLeagues.contains(b.league.id)
            if fa != fb { return fa }
            let ra = LeaguePriority.rank(a.league.id), rb = LeaguePriority.rank(b.league.id)
            if ra != rb { return ra < rb }
            return ((a.league.country ?? "") + a.league.name) < ((b.league.country ?? "") + b.league.name)
        }
    }

    private func leagueBlock(_ league: LeagueRef, _ fixtures: [Fixture]) -> some View {
        let isCollapsed = collapsed.contains(league.id)
        let followed = model.prefs.followedTeamIDs
        return VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { if isCollapsed { collapsed.remove(league.id) } else { collapsed.insert(league.id) } }
            } label: {
                HStack(spacing: 10) {
                    Crest(url: league.logo, name: league.name, size: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(league.name).font(.system(size: 14, weight: .bold)).foregroundStyle(PP.C.text).lineLimit(1)
                        if let c = league.country { Text(c).font(PP.F.caption).foregroundStyle(PP.C.text3) }
                    }
                    Spacer()
                    let liveCount = fixtures.filter(\.status.isLive).count
                    if liveCount > 0 { Pill(text: "\(liveCount) LIVE", color: PP.C.live) }
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(PP.C.text3)
                        .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                }
                .padding(.horizontal, PP.S.md).padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Open competition", systemImage: "list.number") { model.open(.league(league.id, league.name)) }
                Button(model.isFollowing(league: league.id) ? "Unfollow" : "Follow competition", systemImage: "star") { model.toggleFollow(league: league) }
            }
            if !isCollapsed {
                Divider().overlay(PP.C.stroke)
                ForEach(fixtures) { f in
                    NavigationLink(value: Route.match(f.id)) { MatchRow(fixture: f, highlight: followed) }
                        .buttonStyle(.plain)
                }
            }
        }
        .background(PP.C.surface, in: RoundedRectangle(cornerRadius: PP.R.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PP.R.card, style: .continuous).strokeBorder(PP.C.stroke))
    }
}

struct LeagueGroup: Identifiable {
    let league: LeagueRef
    let fixtures: [Fixture]
    var id: Int { league.id }
}

struct DateStrip: View {
    let days: [Date]
    @Binding var selected: Date
    let tz: TimeZone

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(days, id: \.self) { d in
                        let isSel = Calendar.current.isDate(d, inSameDayAs: selected)
                        Button { withAnimation(.snappy) { selected = d }; Haptics.select() } label: {
                            VStack(spacing: 3) {
                                Text(weekday(d)).font(.system(size: 11, weight: .bold)).foregroundStyle(isSel ? PP.C.pulseInk : PP.C.text3)
                                Text(dayNum(d)).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(isSel ? PP.C.pulseInk : PP.C.text)
                            }
                            .frame(width: 48, height: 56)
                            .background(isSel ? PP.C.pulse : PP.C.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain).id(d)
                    }
                }
                .padding(.horizontal, PP.S.lg).padding(.top, 6)
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
        }
    }

    private func weekday(_ d: Date) -> String {
        var cal = Calendar.current; cal.timeZone = tz
        if cal.isDateInToday(d) { return "TODAY" }
        let f = DateFormatter(); f.timeZone = tz; f.dateFormat = "EEE"; return f.string(from: d).uppercased()
    }
    private func dayNum(_ d: Date) -> String {
        let f = DateFormatter(); f.timeZone = tz; f.dateFormat = "d"; return f.string(from: d)
    }
}
