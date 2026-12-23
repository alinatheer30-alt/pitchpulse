import SwiftUI

@Observable @MainActor
final class AnalysisModel {
    struct Next: Identifiable { let team: TeamRef; let fixture: Fixture; let prediction: MatchPrediction?; var id: Int { team.id } }
    var next: [Next] = []
    var preview: MatchPrediction?
    var loaded = false

    func load(_ f: Fixture) async {
        guard !loaded else { return }
        if f.status.isScheduled {
            preview = await APIClient.shared.prediction(for: f)
        } else {
            async let h = APIClient.shared.nextMatch(team: f.home.id, after: f)
            async let a = APIClient.shared.nextMatch(team: f.away.id, after: f)
            let (hn, an) = await (h, a)
            next = [hn.map { Next(team: f.home, fixture: $0.fixture, prediction: $0.prediction) }, an.map { Next(team: f.away, fixture: $0.fixture, prediction: $0.prediction) }].compactMap { $0 }
        }
        if !Task.isCancelled { withAnimation(.easeOut) { loaded = true } }
    }
}

struct AnalysisTab: View {
    let core: MatchCentre
    @State private var vm = AnalysisModel()

    var body: some View {
        let f = core.fixture
        VStack(alignment: .leading, spacing: PP.S.xxl) {
            if let r = MatchAnalysis.report(core) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(r.headline).font(PP.F.display(26, .heavy)).foregroundStyle(PP.C.text).fixedSize(horizontal: false, vertical: true)
                    if f.status.isLive { Text("So far, at \(f.status.shortLabel). This updates as the match goes on.").font(PP.F.caption).foregroundStyle(PP.C.live) }
                    ForEach(r.summary, id: \.self) { Text($0).font(PP.F.body).lineSpacing(3).foregroundStyle(PP.C.text).fixedSize(horizontal: false, vertical: true) }
                    if !r.hasStats { Text("The feed has no shot or possession stats for this match, so this is based on goals and cards only.").font(PP.F.caption).foregroundStyle(PP.C.text2) }
                }
                if let star = PlayerRatings.best(core), let rating = star.rating {
                    HStack(spacing: 12) {
                        PlayerAvatar(url: star.photo, name: star.name, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(star.name).font(PP.F.headline).foregroundStyle(PP.C.text)
                            Text("Highest PitchPulse rating").font(PP.F.caption).foregroundStyle(PP.C.text2)
                        }
                        Spacer(); RatingBadge(rating: rating)
                    }
                }
                teamSection(r.home, colors.home.bar)
                teamSection(r.away, colors.away.bar)
                VStack(alignment: .leading, spacing: PP.S.lg) {
                    SectionHeader(title: "What's next")
                    if !vm.loaded { Skeleton(height: 150) }
                    else if vm.next.isEmpty { Text("Neither side's next fixture has been published yet.").font(PP.F.callout).foregroundStyle(PP.C.text2) }
                    ForEach(vm.next) { n in PredictionCard(fixture: n.fixture, prediction: n.prediction, showsDate: true) }
                }
            } else if f.status.isScheduled {
                VStack(alignment: .leading, spacing: PP.S.lg) {
                    SectionHeader(title: "Prediction")
                    if vm.loaded { PredictionCard(fixture: f, prediction: vm.preview, showsDate: false) } else { Skeleton(height: 170) }
                    Text("The full analysis appears here once the match starts.").font(PP.F.callout).foregroundStyle(PP.C.text2)
                }
            } else {
                EmptyState(icon: "chart.bar.xaxis", title: "Nothing to analyse", message: "This match is \(f.status.label.lowercased()).")
            }
            Text("Written on your phone from the match stats. Predictions are estimates, not betting advice.").font(PP.F.caption).foregroundStyle(PP.C.text3)
        }
        .task(id: f.status.isScheduled) { vm.loaded = false; await vm.load(f) }
    }

    private var colors: (home: RGB, away: RGB) { TeamColors.shared.pair(home: core.fixture.home.id, away: core.fixture.away.id) }

    private func teamSection(_ t: TeamReport, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Crest(url: t.team.logo, name: t.team.name, size: 26)
                Text(t.team.name).font(PP.F.title).foregroundStyle(PP.C.text)
            }
            list("What worked", t.strengths, "plus", PP.C.win, empty: "Nothing stood out in the stats.")
            list("What didn't", t.weaknesses, "minus", PP.C.loss, empty: "No clear weakness in the stats.")
        }
        .padding(.leading, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4) }
    }

    private func list(_ title: String, _ items: [Insight], _ icon: String, _ color: Color, empty: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(PP.F.callout).foregroundStyle(PP.C.text2)
            if items.isEmpty { Text(empty).font(PP.F.callout).foregroundStyle(PP.C.text3) }
            ForEach(items) { i in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: icon).font(.system(size: 11, weight: .black)).foregroundStyle(color).frame(width: 12)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.title).font(PP.F.headline).foregroundStyle(PP.C.text)
                        Text(i.detail).font(PP.F.callout).foregroundStyle(PP.C.text2)
                    }
                }.accessibilityElement(children: .combine)
            }
        }
    }
}

struct PredictionCard: View {
    let fixture: Fixture
    let prediction: MatchPrediction?
    let showsDate: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let c = TeamColors.shared.pair(home: fixture.home.id, away: fixture.away.id)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                if showsDate {
                    Text("\(fixture.league.name), \(Fmt.day(fixture.kickoff, tz: model.prefs.timeZone)) \(Fmt.time(fixture.kickoff, tz: model.prefs.timeZone))").font(PP.F.caption).foregroundStyle(PP.C.text2)
                }
                HStack(spacing: 8) {
                    Crest(url: fixture.home.logo, name: fixture.home.name, size: 24)
                    Text(fixture.home.name).lineLimit(2)
                    Spacer(minLength: 4)
                    if let s = prediction?.likelyScore { Text("\(s.home ?? 0)–\(s.away ?? 0)").font(PP.F.score(30)).foregroundStyle(PP.C.text).fixedSize() }
                    Spacer(minLength: 4)
                    Text(fixture.away.name).lineLimit(2).multilineTextAlignment(.trailing)
                    Crest(url: fixture.away.logo, name: fixture.away.name, size: 24)
                }
                .font(PP.F.headline).foregroundStyle(PP.C.text)
                if let p = prediction {
                    let pct = Self.percentages(p)
                    GeometryReader { g in
                        let w = g.size.width - 6
                        HStack(spacing: 3) {
                            Rectangle().fill(c.home.bar).frame(width: w * p.home)
                            Rectangle().fill(PP.C.draw.opacity(0.5)).frame(width: w * p.draw)
                            Rectangle().fill(c.away.bar).frame(width: w * p.away)
                        }
                    }
                    .frame(height: 10).clipShape(RoundedRectangle(cornerRadius: 3))
                    HStack {
                        outcome(pct[0], "\(fixture.home.name) win", .leading); outcome(pct[1], "Draw", .center); outcome(pct[2], "\(fixture.away.name) win", .trailing)
                    }
                    Text("Likeliest score shown. Based on \(p.basis).\(p.lowConfidence ? " Low confidence: these sides don't share a league table." : "")")
                        .font(PP.F.caption).foregroundStyle(PP.C.text3).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Not enough recent results to make a fair prediction.").font(PP.F.callout).foregroundStyle(PP.C.text2)
                }
            }
        }
    }

    /// Whole percentages that always add up to 100.
    static func percentages(_ p: MatchPrediction) -> [Int] {
        let raw = [p.home, p.draw, p.away].map { $0 * 100 }
        var out = raw.map { Int($0) }
        let order = raw.indices.sorted { raw[$0] - Double(out[$0]) > raw[$1] - Double(out[$1]) }
        for i in 0..<max(0, 100 - out.reduce(0, +)) { out[order[i % 3]] += 1 }
        return out
    }
    private func outcome(_ v: Int, _ label: String, _ a: HorizontalAlignment) -> some View {
        VStack(alignment: a, spacing: 1) {
            Text("\(v)%").font(PP.F.score(22)).foregroundStyle(PP.C.text)
            Text(label).font(PP.F.caption).foregroundStyle(PP.C.text2).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: a, vertical: .center))
        .accessibilityElement(children: .combine)
    }
}

/// Where to watch: one button per official service.
struct WatchCard: View {
    let info: BroadcastInfo
    let blackout: Bool
    let channels: [String]
    let openDetails: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Where to watch").font(PP.F.headline).foregroundStyle(PP.C.text)
                    Spacer()
                    Button("All countries", action: openDetails).font(PP.F.callout).foregroundStyle(PP.C.text2)
                }
                if blackout { BlackoutNote() } else { ChannelNames(names: channels, hasRights: !info.competitionRights.isEmpty) }
                if channels.isEmpty, info.competitionRights.isEmpty {
                    Text("No official broadcaster verified for \(countryName(info.country)).").font(PP.F.callout).foregroundStyle(PP.C.text2)
                }
                ForEach(blackout ? [] : info.competitionRights) { r in
                    Text("\(r.broadcaster) holds the rights in \(countryName(info.country)).").font(PP.F.callout).foregroundStyle(PP.C.text2)
                    ForEach(r.watch) { w in
                        Button { openURL(w.url) } label: {
                            HStack { Image(systemName: "play.fill"); Text("Open \(w.name)"); Spacer(); Text(w.free ? "Free" : "Subscription").font(PP.F.caption).opacity(0.7) }
                        }.buttonStyle(PrimaryButtonStyle())
                    }
                }
            }
        }
    }
}
