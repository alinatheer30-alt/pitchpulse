import SwiftUI

@Observable @MainActor
final class OnboardingModel {
    enum Step: Int, CaseIterable { case welcome, leagues, clubs, nations, myClub, alerts }

    var step: Step = .welcome
    var allLeagues: [LeagueSummary] = []
    var leagueError: Error?
    var selectedLeagues: [LeagueRef] = []
    var clubsByLeague: [Int: [SearchTeam]] = [:]
    var selectedClubs: [TeamRef] = []
    var nations: [SearchTeam] = []
    var selectedNations: [TeamRef] = []
    var myClub: TeamRef?
    var searchResults: [SearchTeam] = []

    static let featuredSlugs = LeagueCatalog.featured

    init(prefs: Preferences) {
        selectedLeagues = prefs.leagues
        selectedClubs = prefs.clubs.map(\.team)
        selectedNations = prefs.nationalTeams.map(\.team)
        myClub = prefs.myClub
    }

    func loadLeagues() async {
        guard allLeagues.isEmpty else { return }
        do { allLeagues = try await APIClient.shared.leagues() } catch { leagueError = error }
    }
    func loadClubs() async {
        await withTaskGroup(of: (Int, [SearchTeam]).self) { group in
            for l in selectedLeagues where clubsByLeague[l.id] == nil {
                let id = l.id
                group.addTask { (id, ((try? await APIClient.shared.leagueTeams(id: id)) ?? []).filter { $0.national != true }) }
            }
            for await (id, teams) in group { clubsByLeague[id] = teams }
        }
    }
    func loadNations() async {
        guard nations.isEmpty else { return }
        // Every World Cup participant, then search for anyone else.
        nations = ((try? await APIClient.shared.leagueTeams("fifa.world")) ?? []).sorted { $0.name < $1.name }
    }
    func search(_ q: String, national: Bool) async {
        guard q.count >= 3 else { searchResults = []; return }
        let r = try? await APIClient.shared.search(q)
        searchResults = (r?.teams ?? []).filter { ($0.national == true) == national }
    }

    func toggle(_ l: LeagueRef) {
        if let i = selectedLeagues.firstIndex(where: { $0.id == l.id }) { selectedLeagues.remove(at: i) } else { selectedLeagues.append(l) }
        Haptics.select()
    }
    func toggleClub(_ t: TeamRef) {
        if let i = selectedClubs.firstIndex(where: { $0.id == t.id }) { selectedClubs.remove(at: i); if myClub?.id == t.id { myClub = nil } }
        else { selectedClubs.append(t) }
        Haptics.select()
    }
    func toggleNation(_ t: TeamRef) {
        if let i = selectedNations.firstIndex(where: { $0.id == t.id }) { selectedNations.remove(at: i) } else { selectedNations.append(t) }
        Haptics.select()
    }

    func commit(into prefs: inout Preferences) {
        prefs.leagues = selectedLeagues
        let existing = Dictionary(prefs.teams.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        prefs.teams = selectedClubs.map { existing[$0.id] ?? FollowedTeam(team: $0, national: false, alerts: TeamAlert.defaults) }
            + selectedNations.map { existing[$0.id] ?? FollowedTeam(team: $0, national: true, alerts: TeamAlert.defaults) }
        if let c = myClub, let i = prefs.teams.firstIndex(where: { $0.id == c.id }) { prefs.teams[i].alerts = Set(TeamAlert.allCases) }
        prefs.myClub = myClub
        prefs.onboarded = true
    }
}

struct OnboardingFlow: View {
    var isEditing = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var vm: OnboardingModel?
    @State private var query = ""

    var body: some View {
        ZStack {
            ScreenBackground()
            if let vm {
                VStack(spacing: 0) {
                    if vm.step != .welcome { progress(vm) }
                    Group {
                        switch vm.step {
                        case .welcome: welcome(vm)
                        case .leagues: leagues(vm)
                        case .clubs: clubs(vm)
                        case .nations: nations(vm)
                        case .myClub: myClub(vm)
                        case .alerts: alerts(vm)
                        }
                    }
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                    .id(vm.step)
                }
            }
        }
        .onAppear { if vm == nil { vm = OnboardingModel(prefs: model.prefs); if isEditing { vm?.step = .leagues } } }
    }

    // MARK: chrome

    private func progress(_ vm: OnboardingModel) -> some View {
        HStack(spacing: 6) {
            if vm.step.rawValue > 1 || isEditing {
                Button { go(vm, back: true) } label: { Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)) }
                    .foregroundStyle(PP.C.text).frame(width: 32)
            }
            ForEach(1..<OnboardingModel.Step.allCases.count, id: \.self) { i in
                Capsule().fill(i <= vm.step.rawValue ? PP.C.pulse : PP.C.surfaceHi).frame(height: 4)
            }
            if isEditing { Button("Close") { dismiss() }.font(PP.F.callout).foregroundStyle(PP.C.text2).padding(.leading, 8) }
        }
        .padding(.horizontal, PP.S.lg).padding(.top, 12).padding(.bottom, 8)
    }

    private func go(_ vm: OnboardingModel, back: Bool = false) {
        query = ""; vm.searchResults = []
        let next = vm.step.rawValue + (back ? -1 : 1)
        if back && isEditing && next < 1 { dismiss(); return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) { vm.step = OnboardingModel.Step(rawValue: max(0, next)) ?? .alerts }
        Haptics.tap()
    }

    private func footer(_ title: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(title, action: action).buttonStyle(PrimaryButtonStyle()).disabled(!enabled).opacity(enabled ? 1 : 0.5)
        }
        .padding(PP.S.lg)
        .background(LinearGradient(colors: [PP.C.bg.opacity(0), PP.C.bg], startPoint: .top, endPoint: .center).ignoresSafeArea())
    }

    private func title(_ t: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.system(size: 30, weight: .heavy)).foregroundStyle(PP.C.text)
            Text(sub).font(PP.F.callout).foregroundStyle(PP.C.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PP.S.lg).padding(.vertical, 8)
    }

    // MARK: steps

    private func welcome(_ vm: OnboardingModel) -> some View {
        VStack(spacing: 24) {
            Spacer()
            Image("BrandMark").resizable().scaledToFit().frame(width: 120, height: 120)
                .shadow(color: PP.C.pulse.opacity(0.35), radius: 30)
            VStack(spacing: 10) {
                Text("PitchPulse").font(.system(size: 40, weight: .black)).foregroundStyle(PP.C.text)
                Text("Every match. Every minute. Your clubs first.").font(PP.F.body).foregroundStyle(PP.C.text2)
            }
            Spacer()
            footer("Get started") { go(vm) }
        }
    }

    private func leagues(_ vm: OnboardingModel) -> some View {
        VStack(spacing: 0) {
            title("Your competitions", "Pick the leagues and cups you want first in your feed.")
            SearchField(text: $query, prompt: "Search 900+ competitions")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PP.S.lg) {
                    if vm.allLeagues.isEmpty {
                        if let e = vm.leagueError { ErrorState(error: e) { Task { await vm.loadLeagues() } } } else { SkeletonList(count: 6, height: 56) }
                    } else if !query.isEmpty {
                        leagueGrid(vm, vm.allLeagues.filter { $0.name.localizedCaseInsensitiveContains(query) || ($0.country ?? "").localizedCaseInsensitiveContains(query) }.prefix(60).map { $0 })
                    } else {
                        SectionHeader(title: "Popular")
                        leagueGrid(vm, OnboardingModel.featuredSlugs.compactMap { s in vm.allLeagues.first { $0.slug == s } })
                        SectionHeader(title: "International")
                        leagueGrid(vm, vm.allLeagues.filter { LeagueCatalog.isInternational($0.slug ?? "") })
                        SectionHeader(title: "All competitions")
                        leagueGrid(vm, vm.allLeagues.filter { !LeagueCatalog.featured.contains($0.slug ?? "") && !LeagueCatalog.isInternational($0.slug ?? "") })
                    }
                }
                .padding(PP.S.lg).padding(.bottom, 100)
            }
            .overlay(alignment: .bottom) {
                footer(vm.selectedLeagues.isEmpty ? "Skip" : "Continue · \(vm.selectedLeagues.count)") { go(vm) }
            }
        }
        .task { await vm.loadLeagues() }
    }

    private func leagueGrid(_ vm: OnboardingModel, _ list: [LeagueSummary]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(list) { l in
                let on = vm.selectedLeagues.contains { $0.id == l.id }
                Button { vm.toggle(l.ref) } label: {
                    HStack(spacing: 10) {
                        Crest(url: l.logo, name: l.name, size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l.name).font(.system(size: 13, weight: .bold)).foregroundStyle(PP.C.text).lineLimit(2)
                            Text(l.country ?? "").font(PP.F.micro).foregroundStyle(PP.C.text3)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12).frame(minHeight: 60)
                    .background(on ? PP.C.pulse.opacity(0.14) : PP.C.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? PP.C.pulse : PP.C.stroke, lineWidth: on ? 1.5 : 1))
                }.buttonStyle(PressableStyle())
            }
        }
    }

    private func clubs(_ vm: OnboardingModel) -> some View {
        VStack(spacing: 0) {
            title("Your clubs", "Browse your leagues or search any club in the world.")
            SearchField(text: $query, prompt: "Search clubs")
                .onChange(of: query) { _, q in Task { await vm.search(q, national: false) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PP.S.lg) {
                    if !query.isEmpty {
                        teamGrid(vm.searchResults, selected: vm.selectedClubs) { vm.toggleClub($0) }
                    } else {
                        if vm.selectedLeagues.isEmpty { Text("Search above, or go back and pick some leagues to browse their clubs.").font(PP.F.callout).foregroundStyle(PP.C.text2) }
                        ForEach(vm.selectedLeagues.filter { sel in vm.allLeagues.first(where: { $0.id == sel.id })?.type != "Cup" }) { l in
                            SectionHeader(title: l.name)
                            if let teams = vm.clubsByLeague[l.id] { teamGrid(teams, selected: vm.selectedClubs) { vm.toggleClub($0) } }
                            else { Skeleton(height: 80) }
                        }
                    }
                }
                .padding(PP.S.lg).padding(.bottom, 100)
            }
            .overlay(alignment: .bottom) { footer(vm.selectedClubs.isEmpty ? "Skip" : "Continue · \(vm.selectedClubs.count)") { go(vm) } }
        }
        .task { await vm.loadClubs() }
    }

    private func nations(_ vm: OnboardingModel) -> some View {
        VStack(spacing: 0) {
            title("National teams", "Follow internationals — World Cup, qualifiers, Asian Cup, friendlies.")
            SearchField(text: $query, prompt: "Search nations")
                .onChange(of: query) { _, q in Task { await vm.search(q, national: true) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PP.S.lg) {
                    if !query.isEmpty { teamGrid(vm.searchResults, selected: vm.selectedNations) { vm.toggleNation($0) } }
                    else if vm.nations.isEmpty { SkeletonList(count: 4, height: 80) }
                    else { teamGrid(vm.nations, selected: vm.selectedNations) { vm.toggleNation($0) } }
                }
                .padding(PP.S.lg).padding(.bottom, 100)
            }
            .overlay(alignment: .bottom) { footer(vm.selectedNations.isEmpty ? "Skip" : "Continue · \(vm.selectedNations.count)") { go(vm) } }
        }
        .task { await vm.loadNations() }
    }

    private func teamGrid(_ teams: [SearchTeam], selected: [TeamRef], toggle: @escaping (TeamRef) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(teams) { t in
                let on = selected.contains { $0.id == t.id }
                Button { toggle(TeamRef(id: t.id, name: t.name, logo: t.logo)) } label: {
                    VStack(spacing: 8) {
                        Crest(url: t.logo, name: t.name, size: 44)
                        Text(t.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(PP.C.text).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 104).padding(8)
                    .background(on ? PP.C.pulse.opacity(0.14) : PP.C.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? PP.C.pulse : PP.C.stroke, lineWidth: on ? 1.5 : 1))
                    .overlay(alignment: .topTrailing) {
                        if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(PP.C.pulse).padding(6) }
                    }
                }.buttonStyle(PressableStyle())
            }
        }
    }

    private func myClub(_ vm: OnboardingModel) -> some View {
        VStack(spacing: 0) {
            title("My Club", "The one club you support. It leads your home screen, widgets and alerts.")
            ScrollView {
                VStack(spacing: 10) {
                    if vm.selectedClubs.isEmpty { Text("Pick clubs first, or skip — you can set My Club from any club page later.").font(PP.F.callout).foregroundStyle(PP.C.text2) }
                    ForEach(vm.selectedClubs) { t in
                        let on = vm.myClub?.id == t.id
                        Button { vm.myClub = on ? nil : t; Haptics.select() } label: {
                            HStack(spacing: 14) {
                                Crest(url: t.logo, name: t.name, size: 36)
                                Text(t.name).font(PP.F.headline).foregroundStyle(PP.C.text)
                                Spacer()
                                Image(systemName: on ? "star.fill" : "star").foregroundStyle(on ? PP.C.pulse : PP.C.text3).font(.title3)
                            }
                            .padding(14)
                            .background(on ? PP.C.pulse.opacity(0.14) : PP.C.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? PP.C.pulse : PP.C.stroke))
                        }.buttonStyle(PressableStyle())
                    }
                }
                .padding(PP.S.lg).padding(.bottom, 100)
            }
            .overlay(alignment: .bottom) { footer(vm.myClub == nil ? "Skip" : "Continue") { go(vm) } }
        }
    }

    private func alerts(_ vm: OnboardingModel) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "bell.badge.fill").font(.system(size: 64)).foregroundStyle(PP.C.pulse).symbolEffect(.bounce, value: vm.step)
            Text("Never miss a goal").font(.system(size: 30, weight: .heavy)).foregroundStyle(PP.C.text)
            Text("Kick-off, line-ups, goals, red cards, VAR and full-time — tuned per team and player.")
                .font(PP.F.callout).foregroundStyle(PP.C.text2).multilineTextAlignment(.center).padding(.horizontal, 30)
            Spacer()
            VStack(spacing: 10) {
                Button("Allow notifications") { Task { finish(vm); await LocalAlerts.shared.requestAuthorization() } }.buttonStyle(PrimaryButtonStyle())
                Button("Not now") { finish(vm) }.font(PP.F.callout).foregroundStyle(PP.C.text2)
            }
            .padding(PP.S.lg)
        }
    }

    private func finish(_ vm: OnboardingModel) {
        var p = model.prefs
        vm.commit(into: &p)
        model.prefs = p
        Haptics.success()
        if isEditing { dismiss() }
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(PP.C.text3)
            TextField(prompt, text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(PP.C.text3) } }
        }
        .padding(.horizontal, 12).frame(height: 42)
        .background(PP.C.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, PP.S.lg)
    }
}
