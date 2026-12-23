import SwiftUI

@Observable @MainActor
final class PlayerModel {
    var detail: PlayerDetail?
    var error: Error?
    var season: Int?

    func load(_ id: Int, season: Int? = nil) async {
        do {
            let d = try await APIClient.shared.player(id, season: season)
            withAnimation(.snappy) { detail = d }
            self.season = season ?? d.player.seasons.first?.league.season ?? d.availableSeasons.first
            error = nil
        } catch { if detail == nil { self.error = error } }
    }
}

struct PlayerProfileView: View {
    let playerID: Int
    @Environment(AppModel.self) private var model
    @State private var vm = PlayerModel()
    @State private var tab = 0
    @State private var showAlerts = false

    var body: some View {
        Group {
            if let d = vm.detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: PP.S.lg) {
                        header(d.player)
                        bioGrid(d.player)
                        SegmentBar(items: [(0, "Season"), (1, "Career"), (2, "Transfers")], selection: $tab).padding(.horizontal, -PP.S.lg)
                        switch tab {
                        case 0: seasonSection(d)
                        case 1: careerSection(d)
                        default: transfersSection(d)
                        }
                    }
                    .padding(PP.S.lg).padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            } else if let e = vm.error {
                ErrorState(error: e) { Task { await vm.load(playerID) } }
            } else {
                VStack(spacing: 14) { Skeleton(height: 160, radius: PP.R.hero); SkeletonList(count: 4) }.padding(PP.S.lg)
                Spacer()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(vm.detail?.player.name ?? "")
        .task { await vm.load(playerID) }
        .sheet(isPresented: $showAlerts) { if let p = vm.detail?.player { PlayerAlertsSheet(player: p) } }
    }

    private func header(_ p: PlayerProfile) -> some View {
        let following = model.isFollowing(player: p.id)
        let currentTeam = vm.detail?.player.seasons.first?.team
        return HStack(spacing: PP.S.lg) {
            PlayerAvatar(url: p.photo, name: p.name, size: 92, ring: PP.C.pulse.opacity(0.6))
            VStack(alignment: .leading, spacing: 6) {
                Text(p.name).font(.system(size: 24, weight: .heavy)).foregroundStyle(PP.C.text).lineLimit(2).minimumScaleFactor(0.8)
                if let t = currentTeam {
                    Button { model.open(.team(t.id)) } label: {
                        HStack(spacing: 6) { Crest(url: t.logo, name: t.name, size: 18); Text(t.name).font(PP.F.callout).foregroundStyle(PP.C.text2) }
                    }.buttonStyle(.plain)
                }
                HStack(spacing: 8) {
                    FollowButton(following: following) {
                        model.toggleFollow(player: FollowedPlayer(id: p.id, name: p.name, photo: p.photo, teamId: currentTeam?.id, alerts: PlayerAlert.defaults))
                    }
                    if following {
                        Button { showAlerts = true } label: { Image(systemName: "bell.badge.fill").frame(width: 34, height: 34).background(PP.C.surfaceHi, in: Circle()) }
                            .buttonStyle(.plain).foregroundStyle(PP.C.pulse)
                    }
                }
            }
        }
        .padding(PP.S.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ZStack { PP.heroGradient; PP.pulseGlow }.clipShape(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous)) }
        .overlay(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous).strokeBorder(PP.C.strokeHi))
    }

    private func bioGrid(_ p: PlayerProfile) -> some View {
        let raw: [(String, String?)] = [
            ("Age", p.age.map(String.init)),
            ("Born", p.birthDate.flatMap(formatBirth)),
            ("Nationality", p.nationality),
            ("Height", p.height),
            ("Position", p.position),
            ("Shirt", p.number.map { "#\($0)" }),
            ("Birthplace", p.birthPlace),
            ("Status", p.injured == true ? "Injured" : nil),
        ]
        let items = raw.compactMap { pair in pair.1.map { BioItem(label: pair.0, value: $0) } }
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.label.uppercased()).font(PP.F.micro).foregroundStyle(PP.C.text3)
                    Text(item.value).font(PP.F.callout.weight(.semibold)).foregroundStyle(item.label == "Status" ? PP.C.loss : PP.C.text).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(PP.C.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func formatBirth(_ s: String) -> String? {
        let i = DateFormatter(); i.dateFormat = "yyyy-MM-dd"; i.locale = Locale(identifier: "en_US_POSIX")
        guard let d = i.date(from: s) else { return s }
        let o = DateFormatter(); o.dateStyle = .medium; return o.string(from: d)
    }

    @ViewBuilder private func seasonSection(_ d: PlayerDetail) -> some View {
        if d.availableSeasons.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(d.availableSeasons.prefix(12), id: \.self) { s in
                        Button(String(format: "%d/%02d", s, (s + 1) % 100)) { Task { await vm.load(playerID, season: s) } }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(vm.season == s ? PP.C.pulseInk : PP.C.text2)
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(vm.season == s ? PP.C.pulse : PP.C.surface, in: Capsule())
                    }
                }
            }
        }
        let seasons = d.player.seasons.filter { ($0.appearances ?? 0) > 0 }
        if seasons.isEmpty {
            Card { EmptyState(icon: "chart.bar", title: "No appearances recorded this season") }
        } else {
            let totals = totalsOf(seasons)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                StatTile(label: "Apps", value: totals.apps); StatTile(label: "Starts", value: totals.starts); StatTile(label: "Minutes", value: totals.minutes)
                if d.player.position == "Goalkeeper" {
                    StatTile(label: "Saves", value: totals.saves); StatTile(label: "Conceded", value: totals.conceded)
                } else {
                    StatTile(label: "Goals", value: totals.goals, accent: true); StatTile(label: "Assists", value: totals.assists, accent: true)
                }
                StatTile(label: "Avg rating", text: totals.rating.map { String(format: "%.2f", $0) }, color: PP.C.rating(totals.rating))
                StatTile(label: "Yellow", value: totals.yellow); StatTile(label: "Red", value: totals.red)
                StatTile(label: "Shots", value: totals.shots)
            }
            ForEach(seasons) { s in competitionCard(s) }
            Text("Per-match ratings, heatmaps and xG aren't in the free data feed, so they're not shown rather than estimated.").font(PP.F.micro).foregroundStyle(PP.C.text3)
        }
    }

    private struct Totals { var apps = 0, starts = 0, minutes = 0, goals = 0, assists = 0, yellow = 0, red = 0, shots = 0, saves = 0, conceded = 0; var rating: Double? }
    private func totalsOf(_ s: [PlayerSeason]) -> Totals {
        var t = Totals()
        var ratingSum = 0.0, ratingApps = 0
        for x in s {
            t.apps += x.appearances ?? 0; t.starts += x.starts ?? 0; t.minutes += x.minutes ?? 0
            t.goals += x.goals ?? 0; t.assists += x.assists ?? 0; t.yellow += x.yellow ?? 0; t.red += x.red ?? 0
            t.shots += x.shots?.total ?? 0; t.saves += x.saves ?? 0; t.conceded += x.conceded ?? 0
            if let r = x.rating, let a = x.appearances, a > 0 { ratingSum += r * Double(a); ratingApps += a }
        }
        t.rating = ratingApps > 0 ? ratingSum / Double(ratingApps) : nil
        return t
    }

    private func competitionCard(_ s: PlayerSeason) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Crest(url: s.league.logo, name: s.league.name, size: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.league.name).font(PP.F.headline).foregroundStyle(PP.C.text)
                        if let t = s.team { Text(t.name).font(PP.F.caption).foregroundStyle(PP.C.text2) }
                    }
                    Spacer()
                    RatingBadge(rating: s.rating)
                }
                HStack {
                    mini("Apps", s.appearances); mini("Goals", s.goals); mini("Assists", s.assists); mini("Min", s.minutes)
                }
                if let p = s.passes, p.total != nil {
                    HStack { mini("Passes", p.total); mini("Key", p.key); mini("Tackles", s.tackles?.total); mini("Duels won", s.duels?.won) }
                }
            }
        }
    }
    private func mini(_ l: String, _ v: Int?) -> some View {
        VStack(spacing: 2) {
            Text(v.map(String.init) ?? "–").font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(PP.C.text)
            Text(l).font(PP.F.micro).foregroundStyle(PP.C.text3)
        }.frame(maxWidth: .infinity)
    }

    @ViewBuilder private func careerSection(_ d: PlayerDetail) -> some View {
        if d.career.isEmpty { Card { EmptyState(icon: "clock", title: "No career history from provider") } }
        else {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(d.career) { c in
                        Button { model.open(.team(c.team.id)) } label: {
                            HStack(spacing: 12) {
                                Crest(url: c.team.logo, name: c.team.name, size: 28)
                                Text(c.team.name).font(PP.F.callout.weight(.semibold)).foregroundStyle(PP.C.text)
                                Spacer()
                                Text(seasonRange(c.seasons)).font(PP.F.caption).foregroundStyle(PP.C.text2).monospacedDigit()
                            }
                            .padding(.horizontal, PP.S.md).padding(.vertical, 10)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
    private func seasonRange(_ s: [Int]) -> String {
        guard let lo = s.min(), let hi = s.max() else { return "" }
        return lo == hi ? String(lo) : "\(lo) – \(hi + 1)"
    }

    @ViewBuilder private func transfersSection(_ d: PlayerDetail) -> some View {
        if d.transfers.isEmpty { Card { EmptyState(icon: "arrow.left.arrow.right", title: "No transfers on record") } }
        else {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(d.transfers) { t in
                        HStack(spacing: 10) {
                            Text(t.date ?? "").font(PP.F.caption).foregroundStyle(PP.C.text3).frame(width: 78, alignment: .leading).monospacedDigit()
                            Crest(url: t.from?.logo, size: 22)
                            Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(PP.C.text3)
                            Crest(url: t.to?.logo, size: 22)
                            Text(t.to?.name ?? "").font(PP.F.callout).foregroundStyle(PP.C.text).lineLimit(1)
                            Spacer()
                            if let type = t.type, type != "N/A" { Pill(text: type) }
                        }
                        .padding(.horizontal, PP.S.md).padding(.vertical, 10)
                    }
                }
            }
        }
    }
}

struct BioItem: Identifiable { let label: String; let value: String; var id: String { label } }

struct StatTile: View {
    let label: String
    var value: Int? = nil
    var text: String? = nil
    var accent = false
    var color: Color? = nil
    var body: some View {
        VStack(spacing: 4) {
            Text(text ?? value.map(String.init) ?? "–").font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(color ?? (accent ? PP.C.pulse : PP.C.text)).contentTransition(.numericText())
            Text(label).font(PP.F.micro).foregroundStyle(PP.C.text2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14)
        .background(PP.C.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct PlayerAlertsSheet: View {
    let player: PlayerProfile
    @Environment(AppModel.self) private var model
    var body: some View {
        NavigationStack {
            List {
                Section { ForEach(PlayerAlert.allCases) { a in Toggle(a.title, isOn: binding(a)) } }
                footer: { Text("Rating alerts fire when the provider's live rating moves by 0.3 or more, plus once at full-time.") }
            }
            .navigationTitle(player.name).navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden).background(PP.C.bgRaised)
        }
        .presentationDetents([.medium, .large])
    }
    private func binding(_ a: PlayerAlert) -> Binding<Bool> {
        Binding(
            get: { model.prefs.players.first { $0.id == player.id }?.alerts.contains(a) ?? false },
            set: { on in
                guard let i = model.prefs.players.firstIndex(where: { $0.id == player.id }) else { return }
                if on { model.prefs.players[i].alerts.insert(a) } else { model.prefs.players[i].alerts.remove(a) }
            })
    }
}
