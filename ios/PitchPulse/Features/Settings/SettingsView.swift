import SwiftUI
import WidgetKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var alerts = LocalAlerts.shared
    @State private var cacheSize: Int64 = 0
    @State private var editingTeam: TeamRef?
    @State private var showOnboarding = false

    var body: some View {
        @Bindable var model = model
        List {
            Section("My Club") {
                if let club = model.prefs.myClub {
                    NavigationLink(value: Route.team(club.id)) { teamLabel(club, subtitle: "Prioritised on Home, widgets and alerts") }
                } else {
                    Text("Not chosen — open any club and tap “Set as My Club”.").foregroundStyle(PP.C.text2)
                }
            }

            Section("Clubs") {
                ForEach(model.prefs.clubs) { t in followedRow(t) }
                    .onDelete { idx in remove(idx, from: model.prefs.clubs) }
                Button("Add clubs, leagues & nations") { showOnboarding = true }
            }

            if !model.prefs.nationalTeams.isEmpty {
                Section("National teams") {
                    ForEach(model.prefs.nationalTeams) { t in followedRow(t) }
                        .onDelete { idx in remove(idx, from: model.prefs.nationalTeams) }
                }
            }

            Section("Competitions") {
                ForEach(model.prefs.leagues) { l in
                    NavigationLink(value: Route.league(l.id, l.name)) {
                        HStack(spacing: 12) { Crest(url: l.logo, name: l.name, size: 26); Text(l.name) }
                    }
                }
                .onDelete { model.prefs.leagues.remove(atOffsets: $0) }
                .onMove { model.prefs.leagues.move(fromOffsets: $0, toOffset: $1) }
            }

            Section("Players") {
                if model.prefs.players.isEmpty { Text("Follow players from their profile.").foregroundStyle(PP.C.text2) }
                ForEach(model.prefs.players) { p in
                    NavigationLink(value: Route.player(p.id)) {
                        HStack(spacing: 12) {
                            PlayerAvatar(url: p.photo, name: p.name, size: 32)
                            VStack(alignment: .leading) { Text(p.name); Text("\(p.alerts.count) alerts on").font(PP.F.caption).foregroundStyle(PP.C.text3) }
                        }
                    }
                }
                .onDelete { model.prefs.players.remove(atOffsets: $0) }
            }

            Section {
                HStack {
                    Label("Notifications", systemImage: "bell.fill")
                    Spacer()
                    Text(alerts.authorized ? "On" : "Off").foregroundStyle(alerts.authorized ? PP.C.win : PP.C.text2)
                }
                if !alerts.authorized {
                    Button("Turn on notifications") { Task { await alerts.requestAuthorization() } }
                } else {
                    LabeledContent("Kick-off alerts scheduled", value: "\(alerts.scheduledKickoffs)")
                    if let c = alerts.lastCheck { Text("Last live check \(Fmt.relative(c))").font(PP.F.caption).foregroundStyle(PP.C.text3) }
                    Button("Check live matches now") { Task { await alerts.checkLive() } }
                }
            } header: { Text("Alerts") } footer: { Text("Kick-off alerts fire at the exact time. Goals, cards and results are checked every minute while PitchPulse is open, and in the background whenever iOS allows (usually every 15–30 min). Free — no server or paid account needed.") }

            Section("Region") {
                Picker("Main TV country", selection: $model.prefs.broadcastCountry) {
                    ForEach(Self.countries, id: \.self) { c in Text("\(flag(c)) \(countryName(c))").tag(c) }
                }
                NavigationLink("Countries under Where to watch") { WatchCountriesView() }
                Picker("Time zone", selection: Binding(get: { model.prefs.timeZoneID ?? "" }, set: { model.prefs.timeZoneID = $0.isEmpty ? nil : $0 })) {
                    Text("Device (\(TimeZone.current.identifier))").tag("")
                    ForEach(Self.zones, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) }
                }
            }

            Section {
                Picker("Appearance", selection: $model.prefs.appearance) { ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) } }
                Toggle("Haptics", isOn: $model.prefs.hapticsEnabled).tint(PP.C.pulse)
            } header: { Text("Appearance") }

            Section {
                Text("Long-press your Home Screen → + → PitchPulse. Then long-press the widget → Edit Widget to pick My Club, any club, national team or competition.")
                    .font(PP.F.caption).foregroundStyle(PP.C.text2)
                Button("Refresh widgets now") { WidgetCenter.shared.reloadAllTimelines(); Haptics.success() }
            } header: { Text("Widgets") }

            Section("Storage") {
                HStack { Text("Cached images & data"); Spacer(); Text(ByteCountFormatter.string(fromByteCount: cacheSize, countStyle: .file)).foregroundStyle(PP.C.text2) }
                Button("Clear cache", role: .destructive) {
                    Task {
                        await ImagePipeline.shared.clearDisk(); await APIClient.shared.clearAll()
                        cacheSize = ImagePipeline.shared.diskSize() + DiskCache.size(); Haptics.success()
                    }
                }
            }

            Section("About") {
                LabeledContent("Scores & stats", value: "ESPN public feeds (free)")
                LabeledContent("News", value: "ESPN · BBC Sport · The Guardian")
                LabeledContent("TV listings", value: "Curated rights with sources")
                LabeledContent("Player ratings", value: "PitchPulse, from match stats")
                LabeledContent("Weather", value: "Open-Meteo")
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Following")
        .toolbar { EditButton() }
        .onAppear { cacheSize = ImagePipeline.shared.diskSize() + DiskCache.size() }
        .sheet(item: $editingTeam) { TeamAlertsSheet(team: $0) }
        .fullScreenCover(isPresented: $showOnboarding) { OnboardingFlow(isEditing: true) }
    }

    private func teamLabel(_ t: TeamRef, subtitle: String? = nil) -> some View {
        HStack(spacing: 12) {
            Crest(url: t.logo, name: t.name, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name)
                if let subtitle { Text(subtitle).font(PP.F.caption).foregroundStyle(PP.C.text3) }
            }
        }
    }

    private func followedRow(_ t: FollowedTeam) -> some View {
        HStack {
            NavigationLink(value: Route.team(t.id)) { teamLabel(t.team, subtitle: "\(t.alerts.count) alerts on") }
            Button { editingTeam = t.team } label: { Image(systemName: "bell") }.buttonStyle(.borderless)
        }
    }

    private func remove(_ offsets: IndexSet, from subset: [FollowedTeam]) {
        let ids = Set(offsets.map { subset[$0].id })
        model.prefs.teams.removeAll { ids.contains($0.id) }
        if let c = model.prefs.myClub, ids.contains(c.id) { model.prefs.myClub = nil }
    }

    static let countries = ["BH", "US", "IL", "GB", "ES", "PL", "SA", "AE", "QA", "KW", "OM", "EG", "JO", "IE", "CA", "PT", "FR", "DE", "IT", "NL", "TR", "IN", "AU"]
    static let zones = ["Asia/Bahrain", "Asia/Riyadh", "Asia/Dubai", "Asia/Qatar", "Asia/Kuwait", "Europe/London", "Europe/Madrid", "Europe/Lisbon", "Europe/Paris", "Europe/Warsaw", "Asia/Jerusalem", "America/New_York", "America/Los_Angeles", "Asia/Kolkata", "Australia/Sydney"]
}

struct WatchCountriesView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        List(SettingsView.countries, id: \.self) { c in
            Toggle("\(flag(c)) \(countryName(c))", isOn: Binding(
                get: { model.prefs.watchCountries.contains(c) },
                set: { on in
                    var list = model.prefs.tvCountries ?? Preferences.defaultTVCountries
                    list.removeAll { $0 == c }
                    if on { list.append(c) }
                    model.prefs.tvCountries = list
                }))
            .tint(PP.C.pulse).disabled(c == model.prefs.broadcastCountry)
        }
        .scrollContentBackground(.hidden).background(PP.C.bg)
        .navigationTitle("Where to watch")
    }
}
