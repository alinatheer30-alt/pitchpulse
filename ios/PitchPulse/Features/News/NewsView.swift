import SwiftUI

struct NewsView: View {
    @Environment(AppModel.self) private var model
    @State private var articles: [NewsArticle] = []
    @State private var error: Error?
    @State private var loading = true
    @State private var open: URL?
    @State private var onlyMine = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PP.S.lg) {
                Toggle(isOn: $onlyMine) { Text("Only my teams & players").font(PP.F.callout) }
                    .tint(PP.C.pulse)
                    .padding(.horizontal, 4)
                let list = onlyMine ? articles.filter { !($0.matchedTopics ?? []).isEmpty } : articles
                if loading && articles.isEmpty { SkeletonList(count: 5, height: 220) }
                else if let error, articles.isEmpty { ErrorState(error: error) { Task { await load() } } }
                else if list.isEmpty { EmptyState(icon: "newspaper", title: "No stories right now") }
                else {
                    if let first = list.first { lead(first) }
                    ForEach(list.dropFirst()) { a in row(a) }
                    Text("Stories link to the original publisher. ‘Transfer talk’ labels are applied automatically from the headline wording — open the article to judge.")
                        .font(PP.F.micro).foregroundStyle(PP.C.text3)
                }
            }
            .padding(PP.S.lg).padding(.bottom, 40)
        }
        .navigationTitle("News")
        .refreshable { await load() }
        .task(id: model.prefs.followedTeamIDs.hashValue) { await load() }
        .sheet(item: $open) { SafariView(url: $0).ignoresSafeArea() }
    }

    private func load() async {
        let p = model.prefs
        do {
            articles = try await APIClient.shared.news(
                myClub: p.myClub,
                teams: p.teams.filter { $0.id != p.myClub?.id }.map(\.team),
                players: p.players.map(\.name),
                leagues: p.leagues)
            error = nil
        } catch { self.error = error }
        loading = false
    }

    private func lead(_ a: NewsArticle) -> some View {
        Button { open = a.url } label: {
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { g in
                    RemoteImage(url: a.image, size: g.size.width, contentMode: .fill) { PP.heroGradient }
                        .frame(width: g.size.width, height: 200).clipped()
                }
                .frame(height: 200)
                VStack(alignment: .leading, spacing: 8) {
                    meta(a)
                    Text(a.headline).font(.system(size: 20, weight: .heavy)).foregroundStyle(PP.C.text).multilineTextAlignment(.leading)
                    if !a.summary.isEmpty { Text(a.summary).font(PP.F.callout).foregroundStyle(PP.C.text2).lineLimit(3).multilineTextAlignment(.leading) }
                }
                .padding(PP.S.lg)
            }
            .background(PP.C.surface)
            .clipShape(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous).strokeBorder(PP.C.stroke))
        }.buttonStyle(PressableStyle())
    }

    private func row(_ a: NewsArticle) -> some View {
        Button { open = a.url } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    meta(a)
                    Text(a.headline).font(.system(size: 15, weight: .bold)).foregroundStyle(PP.C.text).lineLimit(3).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                RemoteImage(url: a.image, size: 84, contentMode: .fill) { PP.C.surfaceHi }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(PP.S.md)
            .background(PP.C.surface, in: RoundedRectangle(cornerRadius: PP.R.card, style: .continuous))
        }.buttonStyle(PressableStyle())
    }

    private func meta(_ a: NewsArticle) -> some View {
        HStack(spacing: 6) {
            Text(a.publisher).font(PP.F.micro).foregroundStyle(PP.C.text2)
            if let d = a.publishedAt { Text("· \(Fmt.relative(d))").font(PP.F.micro).foregroundStyle(PP.C.text3) }
            if a.kind == "speculation" { Pill(text: "TRANSFER TALK", color: PP.C.yellow) }
            if let t = a.matchedTopics?.first { Pill(text: t.uppercased(), color: PP.C.pulse) }
        }
    }
}
