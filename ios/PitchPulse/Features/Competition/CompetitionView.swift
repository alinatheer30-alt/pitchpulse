import SwiftUI

struct CompetitionView: View {
    let leagueID: Int
    let name: String
    @Environment(AppModel.self) private var model
    @State private var standings: StandingsEnvelope?
    @State private var fixtures: [Fixture] = []
    @State private var error: Error?
    @State private var tab = 0
    private var slug: String? { LeagueCatalog.slug(for: leagueID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PP.S.lg) {
                HStack(spacing: 12) {
                    Crest(url: slug.flatMap(LeagueCatalog.logo), name: name, size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).font(.system(size: 22, weight: .heavy)).foregroundStyle(PP.C.text)
                        if let s = standings?.season { Text(String(format: "Season %d/%02d", s, (s + 1) % 100)).font(PP.F.caption).foregroundStyle(PP.C.text2) }
                    }
                    Spacer()
                    FollowButton(following: model.isFollowing(league: leagueID)) {
                        model.toggleFollow(league: LeagueRef(id: leagueID, name: name, logo: slug.flatMap(LeagueCatalog.logo), slug: slug))
                    }
                }
                SegmentBar(items: [(0, "Table"), (1, "Fixtures")], selection: $tab).padding(.horizontal, -PP.S.lg)
                if tab == 0 {
                    if let s = standings, !s.groups.isEmpty { StandingsTable(groups: s.groups) }
                    else if error != nil { Card { EmptyState(icon: "list.number", title: "No table for this competition", message: "Knockout competitions and friendlies have no standings.") } }
                    else { SkeletonList(count: 8, height: 40) }
                } else {
                    if fixtures.isEmpty { Card { EmptyState(icon: "calendar", title: "No fixtures in the next two weeks") } }
                    else {
                        let byDay = Dictionary(grouping: fixtures) { Calendar.current.startOfDay(for: $0.kickoff) }
                        ForEach(byDay.keys.sorted(), id: \.self) { day in
                            SectionHeader(title: Fmt.day(day, tz: model.prefs.timeZone))
                            Card(padding: 0) {
                                VStack(spacing: 0) {
                                    ForEach(byDay[day] ?? []) { f in
                                        NavigationLink(value: Route.match(f.id)) { MatchRow(fixture: f, highlight: model.prefs.followedTeamIDs) }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(PP.S.lg).padding(.bottom, 40)
        }
        .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        .task {
            do { standings = try await APIClient.shared.standings(leagueID) } catch { self.error = error }
            fixtures = (try? await APIClient.shared.leagueFixtures(leagueID, from: .now.addingTimeInterval(-3 * 86400), to: .now.addingTimeInterval(14 * 86400))) ?? []
        }
    }
}
