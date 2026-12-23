import SwiftUI

/// Per-player match indicators derived from the timeline.
struct PlayerMarks {
    var goals = 0, ownGoals = 0, assists = 0
    var yellow = false, red = false
    var subOff: String?, subOn: String?

    static func build(_ events: [MatchEvent]) -> [Int: PlayerMarks] {
        var m: [Int: PlayerMarks] = [:]
        for e in events {
            switch e.kind {
            case "goal", "penaltyGoal":
                if let p = e.player { m[p.id, default: .init()].goals += 1 }
                if let a = e.assist { m[a.id, default: .init()].assists += 1 }
            case "ownGoal": if let p = e.player { m[p.id, default: .init()].ownGoals += 1 }
            case "yellowCard": if let p = e.player { m[p.id, default: .init()].yellow = true }
            case "redCard", "secondYellow": if let p = e.player { m[p.id, default: .init()].red = true }
            case "substitution":
                if e.directionCertain != false {
                    if let o = e.playerOut { m[o.id, default: .init()].subOff = e.clock }
                    if let i = e.playerIn { m[i.id, default: .init()].subOn = e.clock }
                }
            default: break
            }
        }
        return m
    }
}

struct LineupsTab: View {
    let core: MatchCentre
    let onPlayer: (Int) -> Void
    let onRating: (PlayerSheetTarget) -> Void

    var body: some View {
        let marks = PlayerMarks.build(core.events)
        let f = core.fixture
        let home = core.lineups.first { $0.team.id == f.home.id }
        let away = core.lineups.first { $0.team.id == f.away.id }

        VStack(alignment: .leading, spacing: PP.S.lg) {
            if let home, let away {
                HStack(spacing: 8) {
                    Pill(text: home.isConfirmed && away.isConfirmed ? "Confirmed line-ups" : "Predicted line-ups", color: home.isConfirmed ? PP.C.win : PP.C.yellow)
                    Spacer()
                }
                teamBar(away, alignTop: true)
                if home.rows != nil && away.rows != nil {
                    PitchView(home: home, away: away, marks: marks, onPlayer: onPlayer, onRating: onRating)
                } else {
                    Card { Text("Formation positions not supplied for this match — showing lists.").font(PP.F.caption).foregroundStyle(PP.C.text2) }
                    listXI(home, marks); listXI(away, marks)
                }
                teamBar(home, alignTop: false)
                bench(home, marks)
                bench(away, marks)
            } else {
                Card {
                    EmptyState(icon: "person.3.sequence", title: "Line-ups not announced yet",
                               message: "Clubs usually confirm their XI about an hour before kick-off. The provider doesn't supply predicted line-ups for this match, so none are shown.")
                }
            }
        }
    }

    private func teamBar(_ l: Lineup, alignTop: Bool) -> some View {
        HStack(spacing: 10) {
            Crest(url: l.team.logo, name: l.team.name, size: 24)
            Text(l.team.name).font(PP.F.headline).foregroundStyle(PP.C.text)
            Spacer()
            if let c = l.coach?.name { Text(c).font(PP.F.caption).foregroundStyle(PP.C.text2) }
            if let fm = l.formation { Pill(text: fm, color: PP.C.text) }
        }
    }

    private func listXI(_ l: Lineup, _ marks: [Int: PlayerMarks]) -> some View {
        Card(padding: 0) {
            VStack(spacing: 0) { ForEach(l.startXI) { p in playerRow(p, marks[p.id]) } }
        }
    }

    private func bench(_ l: Lineup, _ marks: [Int: PlayerMarks]) -> some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Crest(url: l.team.logo, size: 18)
                    Text("Substitutes").font(PP.F.eyebrow).foregroundStyle(PP.C.text3)
                }
                .padding(PP.S.md)
                ForEach(l.substitutes) { p in playerRow(p, marks[p.id]) }
            }
        }
    }

    private func playerRow(_ p: LineupPlayer, _ mk: PlayerMarks?) -> some View {
        HStack(spacing: 12) {
            Button { onPlayer(p.id) } label: {
                HStack(spacing: 12) {
                    PlayerAvatar(url: p.photo, name: p.name, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(PP.F.callout.weight(.semibold)).foregroundStyle(PP.C.text)
                        HStack(spacing: 6) {
                            if let n = p.number { Text("#\(n)") }
                            if let pos = p.position { Text(positionName(pos)) }
                            if let on = mk?.subOn { Label(on, systemImage: "arrow.up").foregroundStyle(PP.C.win) }
                            if let off = mk?.subOff { Label(off, systemImage: "arrow.down").foregroundStyle(PP.C.loss) }
                        }
                        .font(PP.F.caption).foregroundStyle(PP.C.text2)
                    }
                }
            }.buttonStyle(.plain)
            Spacer()
            MarkIcons(mark: mk)
            Button { onRating(PlayerSheetTarget(id: p.id, name: p.name, photo: p.photo)) } label: { RatingBadge(rating: p.rating) }
                .buttonStyle(.plain)
        }
        .padding(.horizontal, PP.S.md).padding(.vertical, 8)
    }
}

func positionName(_ p: String) -> String {
    switch p { case "G": return "Goalkeeper"; case "D": return "Defender"; case "M": return "Midfielder"; case "F": return "Forward"; default: return p }
}

struct MarkIcons: View {
    let mark: PlayerMarks?
    var body: some View {
        HStack(spacing: 3) {
            if let m = mark {
                ForEach(0..<m.goals, id: \.self) { _ in EventIcon(kind: "goal", size: 13) }
                if m.ownGoals > 0 { EventIcon(kind: "ownGoal", size: 13) }
                if m.assists > 0 { Image(systemName: "shoeprints.fill").font(.system(size: 9)).foregroundStyle(PP.C.text2) }
                if m.red { EventIcon(kind: "redCard", size: 13) } else if m.yellow { EventIcon(kind: "yellowCard", size: 13) }
            }
        }
    }
}

// MARK: - Pitch

struct PitchView: View {
    let home: Lineup
    let away: Lineup
    let marks: [Int: PlayerMarks]
    let onPlayer: (Int) -> Void
    let onRating: (PlayerSheetTarget) -> Void

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                PitchSurface()
                // Away: top half, goalkeeper at the top.
                ForEach(placements(away, top: true, w: w, h: h), id: \.player.id) { pl in
                    PitchPlayer(player: pl.player, mark: marks[pl.player.id], onPlayer: onPlayer, onRating: onRating)
                        .position(pl.point)
                }
                // Home: bottom half, goalkeeper at the bottom.
                ForEach(placements(home, top: false, w: w, h: h), id: \.player.id) { pl in
                    PitchPlayer(player: pl.player, mark: marks[pl.player.id], onPlayer: onPlayer, onRating: onRating)
                        .position(pl.point)
                }
            }
        }
        .aspectRatio(0.66, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: PP.R.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PP.R.card, style: .continuous).strokeBorder(PP.C.stroke))
    }

    struct Placement { let player: LineupPlayer; let point: CGPoint }

    private func placements(_ l: Lineup, top: Bool, w: CGFloat, h: CGFloat) -> [Placement] {
        guard let rows = l.rows else { return [] }
        let byID = Dictionary(l.startXI.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let half = h / 2
        let n = CGFloat(rows.count)
        var out: [Placement] = []
        for (ri, row) in rows.enumerated() {
            // Row 0 (GK) sits near the goal line; last row near halfway.
            let t = (CGFloat(ri) + 0.5) / n
            let y = top ? half * (0.06 + 0.88 * t) : h - half * (0.06 + 0.88 * t)
            let count = CGFloat(row.count)
            // Mirror the away side so both teams read naturally facing each other.
            let ordered: [Int] = top ? Array(row.reversed()) : row
            for (ci, pid) in ordered.enumerated() {
                guard let p = byID[pid] else { continue }
                let x = w * (CGFloat(ci) + 0.5) / count
                out.append(Placement(player: p, point: CGPoint(x: x, y: y)))
            }
        }
        return out
    }
}

struct PitchSurface: View {
    var body: some View {
        Canvas { ctx, size in
            let stripes = 12
            for i in 0..<stripes {
                let r = CGRect(x: 0, y: size.height * CGFloat(i) / CGFloat(stripes), width: size.width, height: size.height / CGFloat(stripes) + 1)
                ctx.fill(Path(r), with: .color(i.isMultiple(of: 2) ? PP.C.pitch : PP.C.pitchStripe))
            }
            let line = GraphicsContext.Shading.color(PP.C.pitchLine)
            let inset: CGFloat = 8
            let field = CGRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2)
            ctx.stroke(Path(roundedRect: field, cornerRadius: 2), with: line, lineWidth: 1.2)
            ctx.stroke(Path { $0.move(to: CGPoint(x: field.minX, y: field.midY)); $0.addLine(to: CGPoint(x: field.maxX, y: field.midY)) }, with: line, lineWidth: 1.2)
            let r = field.width * 0.13
            ctx.stroke(Path(ellipseIn: CGRect(x: field.midX - r, y: field.midY - r, width: r * 2, height: r * 2)), with: line, lineWidth: 1.2)
            for top in [true, false] {
                let boxW = field.width * 0.56, boxH = field.height * 0.14
                let sixW = field.width * 0.26, sixH = field.height * 0.05
                let y = top ? field.minY : field.maxY - boxH
                let y6 = top ? field.minY : field.maxY - sixH
                ctx.stroke(Path(CGRect(x: field.midX - boxW / 2, y: y, width: boxW, height: boxH)), with: line, lineWidth: 1.2)
                ctx.stroke(Path(CGRect(x: field.midX - sixW / 2, y: y6, width: sixW, height: sixH)), with: line, lineWidth: 1.2)
            }
        }
    }
}

struct PitchPlayer: View {
    let player: LineupPlayer
    let mark: PlayerMarks?
    let onPlayer: (Int) -> Void
    let onRating: (PlayerSheetTarget) -> Void

    var body: some View {
        VStack(spacing: 3) {
            ZStack(alignment: .topTrailing) {
                Button { onPlayer(player.id) } label: {
                    PlayerAvatar(url: player.photo, name: player.name, size: 40, ring: player.captain == true ? PP.C.pulse : Color.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                }.buttonStyle(PressableStyle())
                Button { onRating(PlayerSheetTarget(id: player.id, name: player.name, photo: player.photo)) } label: {
                    RatingBadge(rating: player.rating, compact: true)
                }
                .buttonStyle(.plain)
                .offset(x: 12, y: -6)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 1) {
                    if let m = mark {
                        if m.goals > 0 { EventIcon(kind: "goal", size: 12).background(Circle().fill(.white)) }
                        if m.red { EventIcon(kind: "redCard", size: 12) } else if m.yellow { EventIcon(kind: "yellowCard", size: 12) }
                    }
                }
                .offset(x: -10, y: 4)
            }
            .overlay(alignment: .bottomTrailing) {
                if let off = mark?.subOff {
                    Text(off).font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 3).padding(.vertical, 1)
                        .background(PP.C.loss, in: Capsule()).offset(x: 12, y: 4)
                }
            }
            HStack(spacing: 3) {
                if let n = player.number { Text("\(n)").foregroundStyle(.white.opacity(0.7)) }
                Text(Fmt.shortName(player.name)).foregroundStyle(.white)
            }
            .font(.system(size: 10.5, weight: .bold))
            .lineLimit(1)
            .frame(maxWidth: 74)
            .shadow(color: .black.opacity(0.6), radius: 2)
        }
    }
}
