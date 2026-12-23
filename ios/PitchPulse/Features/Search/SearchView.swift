import SwiftUI

@Observable @MainActor
final class SearchModel {
    var query = ""
    var results: SearchResults?
    var searching = false
    var error: Error?
    private var task: Task<Void, Never>?

    /// Debounced so typing "barcelona" triggers one request, not nine.
    func update(_ q: String) {
        task?.cancel()
        let term = q.trimmingCharacters(in: .whitespaces)
        guard term.count >= 3 else { results = nil; searching = false; return }
        searching = true
        task = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            do { let r = try await APIClient.shared.search(term); if !Task.isCancelled { results = r; error = nil } }
            catch { if !Task.isCancelled { self.error = error } }
            searching = false
        }
    }
}

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var vm = SearchModel()
    @State private var scope = 0

    var body: some View {
        @Bindable var vm = vm
        ScrollView {
            VStack(alignment: .leading, spacing: PP.S.lg) {
                if let r = vm.results {
                    SegmentBar(items: [(0, "All"), (1, "Players \(r.players.count)"), (2, "Teams \(r.teams.count)"), (3, "Competitions \(r.leagues.count)")], selection: $scope)
                        .padding(.horizontal, -PP.S.lg)
                    if r.players.isEmpty && r.teams.isEmpty && r.leagues.isEmpty {
                        EmptyState(icon: "magnifyingglass", title: "No results for “\(vm.query)”")
                    }
                    if scope == 0 || scope == 1, !r.players.isEmpty { players(r.players) }
                    if scope == 0 || scope == 2, !r.teams.isEmpty { teams(r.teams) }
                    if scope == 0 || scope == 3, !r.leagues.isEmpty { leagues(r.leagues) }
                } else if vm.searching {
                    SkeletonList(count: 6, height: 56)
                } else if let e = vm.error {
                    ErrorState(error: e)
                } else {
                    suggestions
                }
            }
            .padding(PP.S.lg).padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("Search")
        .searchable(text: $vm.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Players, clubs, nations, competitions")
        .onChange(of: vm.query) { _, q in vm.update(q) }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: PP.S.md) {
            SectionHeader(title: "Popular competitions")
            let popular: [(Int, String)] = ["eng.1", "uefa.champions", "esp.1", "ita.1", "ger.1", "fra.1", "ksa.1", "fifa.world"]
                .compactMap { LeagueCatalog.entry($0) }.map { (ESPN.leagueID($0.slug), $0.name) }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(popular.indices, id: \.self) { i in
                    let item = popular[i]
                    NavigationLink(value: Route.league(item.0, item.1)) {
                        HStack(spacing: 10) {
                            Crest(url: LeagueCatalog.slug(for: item.0).flatMap(LeagueCatalog.logo), name: item.1, size: 26)
                            Text(item.1).font(PP.F.callout.weight(.semibold)).foregroundStyle(PP.C.text).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(12).background(PP.C.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }.buttonStyle(PressableStyle())
                }
            }
            Text("Type 3+ letters. Search covers current and retired players.").font(PP.F.caption).foregroundStyle(PP.C.text3)
        }
    }

    private func players(_ list: [SearchPlayer]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Players")
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(list) { p in
                        NavigationLink(value: Route.player(p.id)) {
                            row(leading: AnyView(PlayerAvatar(url: p.photo, name: p.name, size: 38)), title: p.name,
                                subtitle: [p.position, p.nationality, p.age.map { "\($0)" }].compactMap { $0 }.joined(separator: " · "))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func teams(_ list: [SearchTeam]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Teams")
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(list) { t in
                        NavigationLink(value: Route.team(t.id)) {
                            row(leading: AnyView(Crest(url: t.logo, name: t.name, size: 32)), title: t.name,
                                subtitle: [t.national == true ? "National team" : "Club", t.country].compactMap { $0 }.joined(separator: " · "))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func leagues(_ list: [SearchLeague]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Competitions")
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(list) { l in
                        NavigationLink(value: Route.league(l.id, l.name)) {
                            row(leading: AnyView(Crest(url: l.logo, name: l.name, size: 32)), title: l.name, subtitle: [l.type, l.country].compactMap { $0 }.joined(separator: " · "))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func row(leading: AnyView, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(PP.F.callout.weight(.semibold)).foregroundStyle(PP.C.text)
                Text(subtitle).font(PP.F.caption).foregroundStyle(PP.C.text2)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(PP.C.text3)
        }
        .padding(.horizontal, PP.S.md).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
