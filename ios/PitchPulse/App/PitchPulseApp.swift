import SwiftUI
import WidgetKit
import UserNotifications

@main
struct PitchPulseApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.prefs.appearance == .dark ? .dark : nil)
                .tint(PP.C.pulse)
                .onOpenURL { model.handle(url: $0) }
        }
    }
}

/// Navigation destinations shared by every tab.
enum Route: Hashable {
    case match(Int)
    case team(Int)
    case player(Int)
    case league(Int, String)
}

enum Tab: Hashable { case home, matches, search, news, me }

@Observable @MainActor
final class AppModel {
    static let shared = AppModel()

    var prefs: Preferences = .load() {
        didSet {
            guard prefs != oldValue else { return }
            prefs.save()
            WidgetCenter.shared.reloadAllTimelines()
            let p = prefs
            Task { await LocalAlerts.shared.reschedule(prefs: p) }
        }
    }
    var tab: Tab = .home
    var paths: [Tab: NavigationPath] = [.home: .init(), .matches: .init(), .search: .init(), .news: .init(), .me: .init()]

    // MARK: Following
    func isFollowing(team id: Int) -> Bool { prefs.teams.contains { $0.id == id } || prefs.myClub?.id == id }
    func isFollowing(player id: Int) -> Bool { prefs.players.contains { $0.id == id } }
    func isFollowing(league id: Int) -> Bool { prefs.leagues.contains { $0.id == id } }

    func toggleFollow(team: TeamRef, national: Bool) {
        if let i = prefs.teams.firstIndex(where: { $0.id == team.id }) {
            prefs.teams.remove(at: i)
            if prefs.myClub?.id == team.id { prefs.myClub = nil }
        } else {
            prefs.teams.append(FollowedTeam(team: team, national: national, alerts: TeamAlert.defaults))
        }
        Haptics.tap()
    }
    func setMyClub(_ team: TeamRef) {
        if !prefs.teams.contains(where: { $0.id == team.id }) {
            prefs.teams.insert(FollowedTeam(team: team, national: false, alerts: Set(TeamAlert.allCases)), at: 0)
        }
        prefs.myClub = team
        Haptics.success()
    }
    func toggleFollow(player: FollowedPlayer) {
        if let i = prefs.players.firstIndex(where: { $0.id == player.id }) { prefs.players.remove(at: i) }
        else { prefs.players.append(player) }
        Haptics.tap()
    }
    func toggleFollow(league: LeagueRef) {
        if let i = prefs.leagues.firstIndex(where: { $0.id == league.id }) { prefs.leagues.remove(at: i) }
        else { prefs.leagues.append(league) }
        Haptics.tap()
    }

    func open(_ route: Route) {
        paths[tab, default: .init()].append(route)
    }

    /// pitchpulse://match/123, pitchpulse://team/529 — used by widgets and notifications.
    func handle(url: URL) {
        guard url.scheme == "pitchpulse", let host = url.host(), let id = Int(url.lastPathComponent) else { return }
        tab = .home
        switch host {
        case "match": paths[.home] = NavigationPath([Route.match(id)])
        case "team": paths[.home] = NavigationPath([Route.team(id)])
        case "player": paths[.home] = NavigationPath([Route.player(id)])
        default: break
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        LocalAlerts.registerBackgroundTask()
        #if DEBUG
        DebugLaunch.apply()
        #endif
        configureAppearance()
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let id = response.notification.request.content.userInfo["fixtureId"] as? Int {
            await MainActor.run { AppModel.shared.handle(url: URL(string: "pitchpulse://match/\(id)")!) }
        }
    }

    private func configureAppearance() {
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.backgroundEffect = UIBlurEffect(style: .systemChromeMaterialDark)
        nav.titleTextAttributes = [.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 32, weight: .heavy)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = {
            let a = UINavigationBarAppearance(); a.configureWithTransparentBackground()
            a.largeTitleTextAttributes = nav.largeTitleTextAttributes; a.titleTextAttributes = nav.titleTextAttributes
            return a
        }()
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        tab.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        tab.backgroundColor = UIColor(red: 0.03, green: 0.035, blue: 0.05, alpha: 0.72)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }
}

enum Haptics {
    @MainActor static var enabled: Bool { AppModel.shared.prefs.hapticsEnabled }
    @MainActor static func tap() { guard enabled else { return }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    @MainActor static func select() { guard enabled else { return }; UISelectionFeedbackGenerator().selectionChanged() }
    @MainActor static func success() { guard enabled else { return }; UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
