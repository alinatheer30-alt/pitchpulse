import SwiftUI

/// Compact fixture row used in every list. Fixed heights and no layout-dependent work keep
/// scrolling smooth with hundreds of rows.
struct MatchRow: View {
    let fixture: Fixture
    var highlight: Set<Int> = []
    @Environment(AppModel.self) private var model

    var body: some View {
        let tz = model.prefs.timeZone
        HStack(spacing: PP.S.md) {
            statusColumn(tz: tz).frame(width: 46)
            VStack(spacing: 7) {
                teamLine(fixture.home, goals: fixture.goals.home, isWinner: fixture.home.winner == true)
                teamLine(fixture.away, goals: fixture.goals.away, isWinner: fixture.away.winner == true)
            }
        }
        .padding(.vertical, 11).padding(.horizontal, PP.S.md)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func statusColumn(tz: TimeZone) -> some View {
        let s = fixture.status
        VStack(spacing: 2) {
            if s.isLive {
                Text(s.shortLabel).font(.system(size: 13, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(PP.C.live)
                Circle().fill(PP.C.live).frame(width: 5, height: 5)
            } else if s.isScheduled {
                Text(Fmt.time(fixture.kickoff, tz: tz)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(PP.C.text2)
            } else {
                Text(s.shortLabel).font(.system(size: 12, weight: .bold))
                    .foregroundStyle(s.isDisrupted ? PP.C.yellow : PP.C.text3)
            }
        }
    }

    private func teamLine(_ team: TeamRef, goals: Int?, isWinner: Bool) -> some View {
        let finished = fixture.status.isFinished
        return HStack(spacing: 10) {
            Crest(url: team.logo, name: team.name, size: 20)
            Text(team.name)
                .font(.system(size: 15, weight: highlight.contains(team.id) ? .bold : .medium))
                .foregroundStyle(finished && !isWinner && fixture.home.winner != nil ? PP.C.text2 : PP.C.text)
                .lineLimit(1)
            if highlight.contains(team.id) { Circle().fill(PP.C.pulse).frame(width: 5, height: 5) }
            Spacer(minLength: 4)
            if let goals, !fixture.status.isScheduled {
                Text("\(goals)").font(PP.F.score(16))
                    .foregroundStyle(fixture.status.isLive ? PP.C.text : (finished && !isWinner && fixture.home.winner != nil ? PP.C.text2 : PP.C.text))
                    .contentTransition(.numericText())
            }
        }
    }
}

/// Big card for My Club / featured matches.
struct HeroMatchCard: View {
    let fixture: Fixture
    var label: String? = nil
    @Environment(AppModel.self) private var model

    var body: some View {
        let tz = model.prefs.timeZone
        VStack(spacing: PP.S.lg) {
            HStack {
                Crest(url: fixture.league.logo, name: fixture.league.name, size: 16)
                Text(fixture.league.name).font(PP.F.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                Spacer()
                if let label { Pill(text: label, filled: true) }
            }
            HStack(alignment: .center) {
                side(fixture.home)
                Spacer(minLength: 8)
                center(tz: tz)
                Spacer(minLength: 8)
                side(fixture.away)
            }
        }
        .padding(PP.S.xl)
        .background { ClubColorsBackdrop(home: fixture.home.id, away: fixture.away.id) }
        .clipShape(RoundedRectangle(cornerRadius: PP.R.hero, style: .continuous))
    }

    private func side(_ t: TeamRef) -> some View {
        VStack(spacing: 8) {
            Crest(url: t.logo, name: t.name, size: 56)
            Text(t.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(PP.C.text)
                .lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(width: 104)
    }

    @ViewBuilder private func center(tz: TimeZone) -> some View {
        let s = fixture.status
        VStack(spacing: 6) {
            if s.isScheduled || (s.isDisrupted && fixture.goals.home == nil) {
                Text(Fmt.time(fixture.kickoff, tz: tz)).font(PP.F.score(38)).foregroundStyle(PP.C.text)
                Text(Fmt.day(fixture.kickoff, tz: tz)).font(PP.F.caption).foregroundStyle(.white.opacity(0.85))
                if s.isScheduled, fixture.kickoff > .now, fixture.kickoff.timeIntervalSinceNow < 86400 * 2 {
                    Text(fixture.kickoff, style: .relative).font(PP.F.micro).foregroundStyle(PP.C.pulse).monospacedDigit()
                }
                if s.isDisrupted { Pill(text: s.label, color: PP.C.yellow) }
            } else {
                Text("\(fixture.goals.home ?? 0) – \(fixture.goals.away ?? 0)")
                    .font(PP.F.score(52)).foregroundStyle(PP.C.text)
                    .contentTransition(.numericText())
                if s.isLive { LiveBadge(text: s.shortLabel) }
                else { Text(s.label).font(PP.F.caption).foregroundStyle(.white.opacity(0.85)) }
                if let pen = fixture.score?.penalty, let h = pen.home, let a = pen.away {
                    Text("Pens \(h)–\(a)").font(PP.F.micro).foregroundStyle(.white.opacity(0.85))
                }
            }
        }
    }
}

/// The match wears both clubs' colours, meeting on a diagonal like a half-and-half scarf.
struct ClubColorsBackdrop: View {
    let home: Int, away: Int
    var body: some View {
        let c = TeamColors.shared.pair(home: home, away: away)
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(c.away.backdrop))
            var p = Path()
            p.move(to: .zero); p.addLine(to: CGPoint(x: size.width * 0.62, y: 0)); p.addLine(to: CGPoint(x: size.width * 0.38, y: size.height)); p.addLine(to: CGPoint(x: 0, y: size.height)); p.closeSubpath()
            ctx.fill(p, with: .color(c.home.backdrop))
        }
        .overlay(LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.42)], startPoint: .top, endPoint: .bottom))
    }
}

/// Faint pitch markings used as texture on hero surfaces.
struct PitchLinesBackdrop: View {
    var body: some View {
        Canvas { ctx, size in
            let line = GraphicsContext.Shading.color(.white.opacity(0.06))
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.stroke(Path { $0.move(to: CGPoint(x: mid.x, y: 0)); $0.addLine(to: CGPoint(x: mid.x, y: size.height)) }, with: line, lineWidth: 1)
            ctx.stroke(Path(ellipseIn: CGRect(x: mid.x - 46, y: mid.y - 46, width: 92, height: 92)), with: line, lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}
