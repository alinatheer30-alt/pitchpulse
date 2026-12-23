import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            ScreenBackground()
            if model.prefs.onboarded {
                MainTabs().transition(.opacity)
            } else {
                OnboardingFlow().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.prefs.onboarded)
        .task { await LocalAlerts.shared.refreshStatus() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { LocalAlerts.shared.startForegroundLoop() }
            else { LocalAlerts.shared.stopForegroundLoop(); LocalAlerts.scheduleBackgroundRefresh(soon: true) }
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            stack(.home) { HomeView() }
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(Tab.home)
            stack(.matches) { MatchesView() }
                .tabItem { Label("Matches", systemImage: "sportscourt.fill") }.tag(Tab.matches)
            stack(.search) { SearchView() }
                .tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Tab.search)
            stack(.news) { NewsView() }
                .tabItem { Label("News", systemImage: "newspaper.fill") }.tag(Tab.news)
            stack(.me) { SettingsView() }
                .tabItem { Label("Following", systemImage: "star.fill") }.tag(Tab.me)
        }
        .onChange(of: model.tab) { _, _ in Haptics.select() }
    }

    private func stack<Content: View>(_ tab: Tab, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: Binding(
            get: { model.paths[tab] ?? NavigationPath() },
            set: { model.paths[tab] = $0 }
        )) {
            content()
                .withRoutes()
                .background(ScreenBackground())
        }
    }
}

extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .match(let id): MatchCentreView(fixtureID: id)
            case .team(let id): TeamView(teamID: id)
            case .player(let id): PlayerProfileView(playerID: id)
            case .league(let id, let name): CompetitionView(leagueID: id, name: name)
            }
        }
    }
}
