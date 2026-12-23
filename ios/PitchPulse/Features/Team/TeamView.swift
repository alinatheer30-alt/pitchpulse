import SwiftUI

struct TeamView: View {
    let teamID: Int
    @Environment(AppModel.self) private var model
    @State private var detail: TeamDetail?
    @State private var error: Error?
    @State private var tab = 0
    @State private var showAlerts = false

    var body: some View {
        Group {
            if let d = detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: PP.S.lg) {
                        header(d)
                        SegmentBar(items: [(0, "Fixtures"), (1, "Results"), (2, "Squad")], selection: $tab).padding(.horizontal, -PP.S.lg)
                        switch tab {
                        case 0: fixtureList(d.upcoming, empty: "No scheduled fixtures published yet.")
                        case 1: fixtureList(d.recent, empty: "No recent results.")
                        default: squad(d.squad)
                        }
                    }
                    .padding(PP.S.lg).padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            } else if let error {
                ErrorState(error: error) { Task { await load() } }
            } else {
                VStack(spacing: 14) { Skeleton(height: 170, radius: PP.R.hero); SkeletonList(count: 5) }.padding(PP.S.lg)
                Spacer()
            }
        }
        .navigationTitle(detail?.team.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(isPresented: $showAlerts) { if let d = detail { TeamAlertsSheet(team: d.team.ref) } }
    }

    private func load() async {
        do { detail = try await APIClient.shared.team(teamID); error = nil }
        catch { if detail == nil { self.error = error } }
    }

    private func header(_ d: TeamDetail) -> some View {
        let following = model.isFollowing(team: d.team.id)
        let isMyClub = model.prefs.myClub?.id == d.team.id
        return VStack(spacing: PP.S.lg) {
            HStack(spacing: PP.S.lg) {
                Crest(url: d.team.logo, name: d.team.name, size: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.team.name).font(.system(size: 24, weight: .heavy)).foregroundStyle(PP.C.text)
                    Text([d.team.country, d.team.founded.map { "Founded \($0)" }].compactMap { $0 }.joined(separator: " · "))
                        .font(PP.F.caption).foregroundStyle(PP.C.text2)
                    if let v = d.venue?.name {
                        Label([v, d.venue?.capacity.map { "\($0.formatted()) seats" }].compactMap { $0 }.joined(separator: " · "), systemImage: "building.columns")
                            .font(PP.F.caption).foregroundStyle(PP.C.text3)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                FollowButton(following: following) { model.toggleFollow(team: d.team.ref, national: d.team.national ?? false) }
                if following {
                    Button { showAlerts = true } label: { Image(systemName: "bell.badge.fill").frame(width: 34, height: 34).background(PP.C.surfaceHi, in: Circle()) }
                        .buttonStyle(.plain).foregroundStyle(PP.C.pulse)
                }
                Spacer()
                if d.team.national != true {
                    Button { model.setMyClub(d.team.ref) } label: {
                        Label(isMyClub ? "My Club" : "Set as My Club", systemImage: isMyClub ? "star.fill" : "star")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(isMyClub ? PP.C.pulse : PP.C.text2)
                    }
                    .disabled(isMyClub)
                }
            }
        }
        .padding(PP.S.lg)
        .background { ZStack { PP.heroGradient; PP.pulseGlow }.clipShape(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous)) }
        .overlay(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous).strokeBorder(PP.C.strokeHi))
    }

    @ViewBuilder private func fixtureList(_ list: [Fixture], empty: String) -> some View {
        if list.isEmpty { Card { EmptyState(icon: "calendar", title: empty) } }
        else {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(list) { f in
                        NavigationLink(value: Route.match(f.id)) {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 6) {
                                    Crest(url: f.league.logo, size: 12)
                                    Text("\(Fmt.day(f.kickoff, tz: model.prefs.timeZone)) · \(f.league.name)").font(PP.F.micro).foregroundStyle(PP.C.text3)
                                    Spacer()
                                    Text(f.isHome(teamID) ? "Home" : "Away").font(PP.F.micro).foregroundStyle(PP.C.text3)
                                }
                                .padding([.top, .horizontal], PP.S.md)
                                MatchRow(fixture: f, highlight: [teamID])
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder private func squad(_ players: [SquadPlayer]) -> some View {
        if players.isEmpty { Card { EmptyState(icon: "person.3", title: "Squad not available") } }
        else {
            ForEach(["Goalkeeper", "Defender", "Midfielder", "Attacker"], id: \.self) { pos in
                let group = players.filter { $0.position == pos }
                if !group.isEmpty {
                    SectionHeader(title: pos + "s")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(group) { p in
                            NavigationLink(value: Route.player(p.id)) {
                                VStack(spacing: 6) {
                                    PlayerAvatar(url: p.photo, name: p.name, size: 56)
                                    Text(Fmt.shortName(p.name)).font(PP.F.caption.weight(.semibold)).foregroundStyle(PP.C.text).lineLimit(1)
                                    Text([p.number.map { "#\($0)" }, p.age.map { "\($0) yrs" }].compactMap { $0 }.joined(separator: " · "))
                                        .font(PP.F.micro).foregroundStyle(PP.C.text3)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(PP.C.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }.buttonStyle(PressableStyle())
                        }
                    }
                }
            }
        }
    }
}

struct TeamAlertsSheet: View {
    let team: TeamRef
    @Environment(AppModel.self) private var model
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(TeamAlert.allCases) { a in Toggle(a.title, isOn: binding(a)) }
                } footer: { Text("Alerts are sent by the PitchPulse server from live provider updates, even when the app is closed.") }
            }
            .navigationTitle(team.name).navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden).background(PP.C.bgRaised)
        }
        .presentationDetents([.medium, .large])
    }
    private func binding(_ a: TeamAlert) -> Binding<Bool> {
        Binding(
            get: { model.prefs.teams.first { $0.id == team.id }?.alerts.contains(a) ?? false },
            set: { on in
                guard let i = model.prefs.teams.firstIndex(where: { $0.id == team.id }) else { return }
                if on { model.prefs.teams[i].alerts.insert(a) } else { model.prefs.teams[i].alerts.remove(a) }
            })
    }
}
