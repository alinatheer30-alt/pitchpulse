import Foundation
import UserNotifications
import BackgroundTasks
import UIKit

/// Free notifications — no server, no paid Apple account.
///  • Kick-off alerts are scheduled on the phone at the exact kick-off time (reliable).
///  • Goals, red cards, line-ups, half/full-time are detected by checking followed matches:
///    every 60 s while the app is open, and in background refreshes iOS grants (best-effort timing).
@MainActor @Observable
final class LocalAlerts {
    static let shared = LocalAlerts()
    static let taskID = "com.pitchpulse.refresh"

    var authorized = false
    var lastCheck: Date?
    var scheduledKickoffs = 0

    private var foregroundTask: Task<Void, Never>?
    private let sentKey = "pp.alerts.sent.v1"
    private let phaseKey = "pp.alerts.phase.v1"
    private let ratingKey = "pp.alerts.rating.v1"
    private func anyTracked(_ p: Preferences) -> Bool { p.players.contains { $0.alerts.contains(.ratingChanges) } }

    // MARK: Permission

    func requestAuthorization() async {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        authorized = granted
        if granted { await reschedule(prefs: AppModel.shared.prefs) }
    }

    func refreshStatus() async {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        authorized = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    // MARK: Background refresh

    static func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            let work = Task { @MainActor in
                await LocalAlerts.shared.checkLive()
                await LocalAlerts.shared.reschedule(prefs: AppModel.shared.prefs)
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
            LocalAlerts.scheduleBackgroundRefresh(soon: false)
        }
    }

    static func scheduleBackgroundRefresh(soon: Bool) {
        let req = BGAppRefreshTaskRequest(identifier: taskID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: soon ? 5 * 60 : 30 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    func startForegroundLoop() {
        foregroundTask?.cancel()
        foregroundTask = Task {
            while !Task.isCancelled {
                await checkLive()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
    func stopForegroundLoop() { foregroundTask?.cancel(); foregroundTask = nil }

    // MARK: Kick-off schedule

    func reschedule(prefs: Preferences) async {
        await refreshStatus()
        guard authorized else { return }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("ko-") }
        center.removePendingNotificationRequests(withIdentifiers: pending)

        let teams = prefs.teams.filter { $0.alerts.contains(.kickoff) }.prefix(10)
        var count = 0
        var seen = Set<Int>()
        let guide = await APIClient.shared.channelGuide()
        for t in teams {
            guard let fixtures = try? await APIClient.shared.teamUpcoming(t.id, count: 3) else { continue }
            for f in fixtures where f.status.isScheduled && f.kickoff > .now && seen.insert(f.id).inserted {
                let c = UNMutableNotificationContent()
                c.title = "Kick-off"
                let watch = Broadcasts.rightsFor(slug: f.league.slug, country: prefs.broadcastCountry, on: f.kickoff).first
                c.body = "\(f.home.name) v \(f.away.name) · \(f.league.name)" + ((guide?.channels(for: f)[prefs.broadcastCountry]?.first ?? watch.map { $0.watch.first?.name ?? $0.broadcaster }).map { " · \($0)" } ?? "")
                c.sound = .default
                c.threadIdentifier = "fixture-\(f.id)"
                c.userInfo = ["fixtureId": f.id]
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: f.kickoff)
                try? await center.add(UNNotificationRequest(identifier: "ko-\(f.id)", content: c,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                count += 1
            }
        }
        scheduledKickoffs = count
    }

    // MARK: Live checks

    func checkLive() async {
        // Read permission every time: in a background launch no screen has loaded it yet.
        await refreshStatus()
        guard authorized else { return }
        let prefs = AppModel.shared.prefs
        let followedTeams = Dictionary(prefs.teams.map { ($0.id, $0.alerts) }, uniquingKeysWith: { a, _ in a })
        let followedPlayers = Dictionary(prefs.players.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let teamIDs = Set(followedTeams.keys).union(prefs.players.compactMap(\.teamId))
        guard !teamIDs.isEmpty else { return }
        lastCheck = .now

        // Find followed matches that are live or within their alert window.
        var candidates: [Int: Fixture] = [:]
        for id in teamIDs.prefix(12) {
            for f in (try? await APIClient.shared.teamUpcoming(id, count: 2)) ?? [] {
                let window = f.kickoff.timeIntervalSinceNow
                if f.status.isLive || (window < 75 * 60 && window > -3 * 3600) { candidates[f.id] = f }
            }
        }
        var anyLive = false
        var sent = Set(AppGroup.defaults.stringArray(forKey: sentKey) ?? [])
        var phases = AppGroup.defaults.dictionary(forKey: phaseKey) as? [String: String] ?? [:]
        var ratings = anyTracked(prefs) ? AppGroup.defaults.dictionary(forKey: ratingKey) as? [String: Double] ?? [:] : [:]
        // Keep following matches we were already tracking until we've seen them finish
        // (finished matches drop out of "upcoming", but the full-time alert still has to fire).
        let done: Set<String> = ["fullTime", "afterExtraTime", "afterPenalties", "postponed", "cancelled", "abandoned", "done"]
        var ids = Set(candidates.keys)
        for (k, v) in phases where !done.contains(v) { if let id = Int(k) { ids.insert(id) } }

        for id in ids {
            guard let mc = try? await APIClient.shared.matchCentre(id, force: true) else { continue }
            let fx = mc.fixture
            if fx.status.isLive { anyLive = true }
            // First time we see a match that is already under way: record what has happened so far
            // without alerting, so opening the app at 70' doesn't replay every earlier goal.
            let silent = phases[String(fx.id)] == nil && (fx.status.isLive || fx.status.isFinished)
            let score = "\(fx.home.name) \(fx.goals.home ?? 0)–\(fx.goals.away ?? 0) \(fx.away.name)"
            func teamWants(_ teamID: Int?, _ a: TeamAlert) -> Bool { teamID.flatMap { followedTeams[$0]?.contains(a) } ?? false }
            func anySide(_ a: TeamAlert) -> Bool { teamWants(fx.home.id, a) || teamWants(fx.away.id, a) }
            func playerWants(_ id: Int?, _ a: PlayerAlert) -> Bool { id.flatMap { followedPlayers[$0]?.alerts.contains(a) } ?? false }
            func post(_ key: String, _ title: String, _ body: String) {
                guard sent.insert("\(fx.id):\(key)").inserted, !silent else { return }
                let c = UNMutableNotificationContent()
                c.title = title; c.body = body; c.sound = .default
                c.threadIdentifier = "fixture-\(fx.id)"; c.userInfo = ["fixtureId": fx.id]
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ev-\(fx.id)-\(key)", content: c, trigger: nil))
            }

            // Phase changes (HT / FT) — kick-off itself is already scheduled at the exact time.
            let prevPhase = phases[String(fx.id)]
            if prevPhase != fx.status.phase {
                if fx.status.phase == "halfTime", anySide(.halfTime) { post("ht", "Half-time", score) }
                if fx.status.isFinished, anySide(.fullTime) { post("ft", "Full-time", score) }
                phases[String(fx.id)] = fx.status.isFinished ? "done" : fx.status.phase
            }

            // Line-ups published
            for l in mc.lineups where l.isConfirmed && !l.startXI.isEmpty {
                if teamWants(l.team.id, .lineups) {
                    post("lu-\(l.team.id)", "\(l.team.name) line-up", "\(l.formation ?? "") · " + l.startXI.prefix(6).map { Fmt.shortName($0.name) }.joined(separator: ", ") + "…")
                }
                for p in l.startXI where playerWants(p.id, .startingXI) { post("xi-\(p.id)", "\(p.name) starts", "\(fx.home.name) v \(fx.away.name)") }
            }

            // Followed players' PitchPulse ratings
            for p in mc.players {
                guard let r = p.rating else { continue }
                let text = String(format: "%.1f", r)
                if fx.status.isFinished, playerWants(p.id, .finalRating) { post("rt-\(p.id)", "\(p.name): \(text)", "PitchPulse rating · \(score)") }
                else if fx.status.isLive, playerWants(p.id, .ratingChanges) {
                    let key = "\(fx.id):\(p.id)"
                    if let old = ratings[key], abs(old - r) >= 0.5 { post("rc-\(p.id)-\(text)", "\(p.name) \(r > old ? "up" : "down") to \(text)", "PitchPulse rating · \(score)"); ratings[key] = r }
                    else if ratings[key] == nil { ratings[key] = r }
                }
            }

            // Events
            for e in mc.events {
                let team = e.teamId == fx.home.id ? fx.home.name : fx.away.name
                switch e.kind {
                case "goal", "penaltyGoal", "ownGoal":
                    let label = e.kind == "ownGoal" ? "Own goal" : e.kind == "penaltyGoal" ? "Penalty goal" : "GOAL"
                    let body = "\(e.clock) \(e.player?.name ?? "")\(e.assist.map { " (assist \($0.name))" } ?? "") · \(score)"
                    if anySide(.goals) || playerWants(e.player?.id, .goals) { post(e.id, "\(label) — \(team)", body) }
                    else if playerWants(e.assist?.id, .assists) { post(e.id, "Assist — \(e.assist?.name ?? "")", body) }
                case "redCard", "secondYellow":
                    if anySide(.redCards) || playerWants(e.player?.id, .redCards) { post(e.id, "Red card — \(team)", "\(e.clock) \(e.player?.name ?? "")") }
                case "yellowCard":
                    if anySide(.yellowCards) { post(e.id, "Yellow card — \(team)", "\(e.clock) \(e.player?.name ?? "")") }
                case "missedPenalty":
                    if anySide(.penalties) { post(e.id, "Penalty missed — \(team)", "\(e.clock) \(e.player?.name ?? "")") }
                case "var":
                    if anySide(.var) { post(e.id, "VAR — \(team)", "\(e.clock) \(e.decision ?? "Review")") }
                case "substitution":
                    if anySide(.substitutions) || playerWants(e.playerIn?.id, .substitutions) || playerWants(e.playerOut?.id, .substitutions) {
                        post(e.id, "Substitution — \(team)", "\(e.clock) ↑ \(e.playerIn?.name ?? "?")  ↓ \(e.playerOut?.name ?? "?")")
                    }
                default: break
                }
            }
        }

        if phases.count > 200 { phases = phases.filter { !done.contains($0.value) } }
        if sent.count > 3000 { sent = Set(sent.suffix(1500)) }
        AppGroup.defaults.set(Array(sent), forKey: sentKey)
        AppGroup.defaults.set(phases, forKey: phaseKey)
        if ratings.count > 300 { ratings.removeAll() }
        AppGroup.defaults.set(ratings, forKey: ratingKey)
        LocalAlerts.scheduleBackgroundRefresh(soon: anyLive || !candidates.isEmpty)
    }
}
