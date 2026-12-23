import SwiftUI
import SafariServices

// MARK: - Overview

struct OverviewTab: View {
    let core: MatchCentre
    let extras: MatchExtras?
    let openTab: (MatchTab) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let f = core.fixture
        VStack(alignment: .leading, spacing: PP.S.lg) {
            if let b = extras?.broadcast { tvSummary(b) }
            factsCard(f)
            if let e = extras, !e.form.home.isEmpty || !e.form.away.isEmpty { formCard(f, e) }
            if let e = extras, !e.injuries.isEmpty { injuriesCard(f, e) }
            if extras == nil { Skeleton(height: 120) }
        }
    }

    private func tvSummary(_ b: BroadcastInfo) -> some View {
        Button { openTab(.tv) } label: {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: "tv.fill").foregroundStyle(b.summary == "confirmed" ? PP.C.pulse : PP.C.text2)
                    VStack(alignment: .leading, spacing: 2) {
                        switch b.summary {
                        case "confirmed":
                            Text(b.confirmed.stations.compactMap(\.name).joined(separator: " · ")).font(PP.F.headline).foregroundStyle(PP.C.text)
                            Text("Confirmed for this match · \(countryName(b.country))").font(PP.F.caption).foregroundStyle(PP.C.win)
                        case "rightsOnly":
                            Text(b.competitionRights.map(\.broadcaster).joined(separator: " · ")).font(PP.F.headline).foregroundStyle(PP.C.text)
                            Text("Competition rights holder · not confirmed for this match").font(PP.F.caption).foregroundStyle(PP.C.yellow)
                        default:
                            Text("No verified TV info").font(PP.F.headline).foregroundStyle(PP.C.text)
                            Text("for \(countryName(b.country))").font(PP.F.caption).foregroundStyle(PP.C.text3)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(PP.C.text3)
                }
            }
        }.buttonStyle(PressableStyle())
    }

    private func factsCard(_ f: Fixture) -> some View {
        let tz = model.prefs.timeZone
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                fact("calendar", "Kick-off", Fmt.full(f.kickoff, tz: tz))
                fact("trophy", "Competition", [f.league.name, f.league.round].compactMap { $0 }.joined(separator: " · "))
                if let v = f.venue?.name { fact("building.columns", "Stadium", [v, f.venue?.city].compactMap { $0 }.joined(separator: ", ")) }
                if let r = f.referee { fact("person.badge.shield.checkmark", "Referee", r) }
                if let a = f.attendance, a > 0 { fact("person.3", "Attendance", a.formatted()) }
                if let coaches = coachesLine { fact("person.2", "Managers", coaches) }
                if let w = extras?.weather {
                    fact(weatherIcon(w.code), "Weather (forecast)", "\(Int(w.temperatureC.rounded()))°C · \(w.condition)\(w.precipitationChance.map { " · \($0)% rain" } ?? "")")
                }
                if let rows = extras?.tableRows, rows.count == 2 {
                    fact("list.number", "League position", rows.map { "\($0.team.name) \(ordinal($0.rank))" }.joined(separator: " · "))
                }
            }
        }
    }

    private var coachesLine: String? {
        let names = core.lineups.compactMap { $0.coach?.name }
        return names.count == 2 ? names.joined(separator: " v ") : nil
    }

    private func fact(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(PP.C.text3).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(PP.F.caption).foregroundStyle(PP.C.text3)
                Text(value).font(PP.F.callout).foregroundStyle(PP.C.text)
            }
        }
    }

    private func formCard(_ f: Fixture, _ e: MatchExtras) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("FORM").font(PP.F.eyebrow).foregroundStyle(PP.C.text3)
                formLine(f.home, e.form.home)
                formLine(f.away, e.form.away)
            }
        }
    }
    private func formLine(_ t: TeamRef, _ items: [FormItem]) -> some View {
        HStack {
            Crest(url: t.logo, name: t.name, size: 20)
            Text(t.name).font(PP.F.callout).foregroundStyle(PP.C.text).lineLimit(1)
            Spacer()
            FormDots(results: items.sorted { $0.kickoff < $1.kickoff }.map(\.result))
        }
    }

    private func injuriesCard(_ f: Fixture, _ e: MatchExtras) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("INJURIES & SUSPENSIONS").font(PP.F.eyebrow).foregroundStyle(PP.C.text3)
                ForEach(e.injuries, id: \.player.id) { i in
                    Button { model.open(.player(i.player.id)) } label: {
                        HStack(spacing: 10) {
                            PlayerAvatar(url: i.player.photo, name: i.player.name, size: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(i.player.name).font(PP.F.callout).foregroundStyle(PP.C.text)
                                Text([i.reason, i.type].compactMap { $0 }.joined(separator: " · ")).font(PP.F.caption).foregroundStyle(PP.C.text2)
                            }
                            Spacer()
                            Crest(url: i.teamId == f.home.id ? f.home.logo : f.away.logo, size: 18)
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private func weatherIcon(_ code: Int) -> String {
        switch code {
        case 0, 1: return "sun.max"
        case 2: return "cloud.sun"
        case 3, 45, 48: return "cloud"
        case 51...67, 80...82: return "cloud.rain"
        case 71...77: return "cloud.snow"
        case 95...99: return "cloud.bolt.rain"
        default: return "thermometer.medium"
        }
    }
}

func ordinal(_ n: Int) -> String {
    let f = NumberFormatter(); f.numberStyle = .ordinal
    return f.string(from: NSNumber(value: n)) ?? "\(n)"
}
func countryName(_ code: String) -> String { Locale.current.localizedString(forRegionCode: code) ?? code }

// MARK: - Timeline

struct TimelineTab: View {
    let core: MatchCentre
    @Environment(AppModel.self) private var model

    var body: some View {
        let f = core.fixture
        if core.events.isEmpty {
            Card { EmptyState(icon: "list.bullet.rectangle", title: "No events yet", message: f.status.isLive ? "Events appear here as the provider reports them." : nil) }
        } else {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    if f.status.isFinished { marker("Full-time  \(f.goals.home ?? 0) – \(f.goals.away ?? 0)") }
                    ForEach(core.events.reversed()) { e in
                        if e.id == halfTimeAnchorID, let ht = f.score?.halftime {
                            marker("Half-time  \(ht.home ?? 0) – \(ht.away ?? 0)")
                        }
                        EventRow(event: e, isHome: e.teamId == f.home.id) { model.open(.player($0)) }
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }

    /// The latest first-half event; the HT marker is drawn just above it (list is newest-first)
    /// once the match has gone past half-time.
    private var halfTimeAnchorID: String? {
        let phase = core.fixture.status.phase
        guard !["scheduled", "firstHalf"].contains(phase) else { return nil }
        return core.events.last(where: { $0.minute <= 45 })?.id
    }

    private func marker(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .bold)).foregroundStyle(PP.C.text2)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(PP.C.surfaceHi, in: Capsule())
            .frame(maxWidth: .infinity).padding(.vertical, 10)
    }
}

struct EventRow: View {
    let event: MatchEvent
    let isHome: Bool
    let onPlayer: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Group { if isHome { content } else { Color.clear.frame(height: 1) } }
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(event.clock).font(.system(size: 12, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(PP.C.text2).frame(width: 46)
                .padding(.vertical, 3).background(PP.C.surfaceHi, in: Capsule())
            Group { if !isHome { content } else { Color.clear.frame(height: 1) } }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PP.S.md).padding(.vertical, 9)
    }

    /// Icon sits next to the centre clock; names extend outwards.
    private var content: some View {
        HStack(spacing: 8) {
            if isHome { texts.multilineTextAlignment(.trailing); EventIcon(kind: event.kind) }
            else { EventIcon(kind: event.kind); texts }
        }
    }

    @ViewBuilder private var texts: some View {
        VStack(alignment: isHome ? .trailing : .leading, spacing: 2) {
            switch event.kind {
            case "substitution":
                if let pin = event.playerIn {
                    Button { onPlayer(pin.id) } label: { Label(pin.name, systemImage: event.directionCertain == false ? "arrow.left.arrow.right" : "arrow.up").font(PP.F.callout).foregroundStyle(PP.C.win) }.buttonStyle(.plain)
                }
                if let pout = event.playerOut {
                    Button { onPlayer(pout.id) } label: { Label(pout.name, systemImage: event.directionCertain == false ? "arrow.left.arrow.right" : "arrow.down").font(PP.F.caption).foregroundStyle(PP.C.loss) }.buttonStyle(.plain)
                }
            case "var":
                Text(event.decision ?? "VAR review").font(PP.F.callout.weight(.semibold)).foregroundStyle(PP.C.text)
                if let p = event.player { Text(p.name).font(PP.F.caption).foregroundStyle(PP.C.text2) }
            default:
                if let p = event.player {
                    Button { onPlayer(p.id) } label: { Text(p.name).font(PP.F.callout.weight(event.isGoal ? .bold : .medium)).foregroundStyle(PP.C.text) }.buttonStyle(.plain)
                }
                if let sub = subtitle { Text(sub).font(PP.F.caption).foregroundStyle(PP.C.text2) }
            }
        }
    }

    private var subtitle: String? {
        switch event.kind {
        case "goal": return event.assist.map { "Assist: \($0.name)" }
        case "penaltyGoal": return "Penalty"
        case "ownGoal": return "Own goal"
        case "missedPenalty": return "Missed penalty"
        case "secondYellow": return "Second yellow"
        default: return event.comment
        }
    }
}

struct EventIcon: View {
    let kind: String
    var size: CGFloat = 18
    var body: some View {
        Group {
            switch kind {
            case "goal", "penaltyGoal": Image(systemName: "soccerball").foregroundStyle(PP.C.text)
            case "ownGoal": Image(systemName: "soccerball").foregroundStyle(PP.C.loss)
            case "missedPenalty": Image(systemName: "xmark.circle").foregroundStyle(PP.C.loss)
            case "yellowCard": RoundedRectangle(cornerRadius: 2).fill(PP.C.yellow).frame(width: size * 0.55, height: size * 0.75)
            case "redCard": RoundedRectangle(cornerRadius: 2).fill(PP.C.red).frame(width: size * 0.55, height: size * 0.75)
            case "secondYellow":
                ZStack {
                    RoundedRectangle(cornerRadius: 2).fill(PP.C.yellow).frame(width: size * 0.55, height: size * 0.75).offset(x: -2, y: -2)
                    RoundedRectangle(cornerRadius: 2).fill(PP.C.red).frame(width: size * 0.55, height: size * 0.75).offset(x: 2, y: 2)
                }
            case "substitution": Image(systemName: "arrow.left.arrow.right").foregroundStyle(PP.C.blue)
            case "var": Text("VAR").font(.system(size: 8, weight: .black)).foregroundStyle(PP.C.text).padding(2).overlay(RoundedRectangle(cornerRadius: 3).stroke(PP.C.text2))
            default: Image(systemName: "circle.fill").foregroundStyle(PP.C.text3)
            }
        }
        .font(.system(size: size * 0.8, weight: .semibold))
        .frame(width: size, height: size)
    }
}

// MARK: - Stats

struct StatsTab: View {
    let core: MatchCentre
    var body: some View {
        let f = core.fixture
        Card {
            VStack(spacing: 18) {
                HStack {
                    Crest(url: f.home.logo, name: f.home.name, size: 24); Spacer()
                    Text("TEAM STATS").font(PP.F.eyebrow).foregroundStyle(PP.C.text3); Spacer()
                    Crest(url: f.away.logo, name: f.away.name, size: 24)
                }
                if let poss = core.statistics.first(where: { $0.type == "Ball Possession" }) { PossessionBar(home: poss.home.numeric, away: poss.away.numeric) }
                ForEach(core.statistics.filter { $0.type != "Ball Possession" }) { s in StatBar(stat: s) }
            }
        }
    }
}

struct PossessionBar: View {
    let home: Double; let away: Double
    @State private var shown = false
    var body: some View {
        VStack(spacing: 6) {
            Text("Possession").font(PP.F.caption).foregroundStyle(PP.C.text2)
            GeometryReader { g in
                let total = max(home + away, 1)
                HStack(spacing: 3) {
                    Capsule().fill(PP.C.pulse).frame(width: shown ? g.size.width * home / total : g.size.width / 2)
                        .overlay(alignment: .leading) { Text("\(Int(home))%").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(PP.C.pulseInk).padding(.leading, 10) }
                    Capsule().fill(PP.C.blue.opacity(0.85))
                        .overlay(alignment: .trailing) { Text("\(Int(away))%").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white).padding(.trailing, 10) }
                }
            }
            .frame(height: 26)
        }
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { shown = true } }
    }
}

struct StatBar: View {
    let stat: TeamStat
    @State private var shown = false
    var body: some View {
        let h = stat.home.numeric, a = stat.away.numeric, total = max(h + a, 0.0001)
        VStack(spacing: 6) {
            HStack {
                Text(stat.home.display).font(.system(size: 14, weight: h >= a ? .heavy : .medium, design: .rounded)).foregroundStyle(h >= a ? PP.C.text : PP.C.text2)
                Spacer()
                Text(label).font(PP.F.caption).foregroundStyle(PP.C.text2)
                Spacer()
                Text(stat.away.display).font(.system(size: 14, weight: a >= h ? .heavy : .medium, design: .rounded)).foregroundStyle(a >= h ? PP.C.text : PP.C.text2)
            }
            HStack(spacing: 4) {
                GeometryReader { g in
                    Capsule().fill(h >= a ? PP.C.pulse : PP.C.surfaceHi)
                        .frame(width: shown ? g.size.width * h / total : 0).frame(maxWidth: .infinity, alignment: .trailing)
                }
                GeometryReader { g in
                    Capsule().fill(a >= h ? PP.C.blue : PP.C.surfaceHi)
                        .frame(width: shown ? g.size.width * a / total : 0)
                }
            }
            .frame(height: 6)
        }
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.9).delay(0.05)) { shown = true } }
    }
    private var label: String { stat.type == "expected_goals" ? "Expected goals (xG)" : stat.type == "goals_prevented" ? "Goals prevented" : stat.type }
}

// MARK: - Table

struct StandingsTable: View {
    let groups: [[StandingRow]]
    var highlight: Set<Int> = []
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: PP.S.lg) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, rows in
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        HStack {
                            Text(rows.first?.group ?? "Table").font(PP.F.eyebrow).foregroundStyle(PP.C.text3)
                            Spacer()
                            Group { Text("P").frame(width: 24); Text("GD").frame(width: 32); Text("PTS").frame(width: 34) }
                                .font(PP.F.micro).foregroundStyle(PP.C.text3)
                        }
                        .padding(.horizontal, PP.S.md).padding(.vertical, 10)
                        ForEach(rows) { r in
                            Button { model.open(.team(r.team.id)) } label: { row(r) }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func row(_ r: StandingRow) -> some View {
        let hl = highlight.contains(r.team.id) || model.prefs.myClub?.id == r.team.id
        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5).fill(zoneColor(r.description)).frame(width: 3, height: 18)
            Text("\(r.rank)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(PP.C.text2).frame(width: 20)
            Crest(url: r.team.logo, name: r.team.name, size: 20)
            Text(r.team.name).font(.system(size: 14, weight: hl ? .bold : .medium)).foregroundStyle(PP.C.text).lineLimit(1)
            Spacer()
            Text("\(r.played)").frame(width: 24)
            Text(r.goalsDiff > 0 ? "+\(r.goalsDiff)" : "\(r.goalsDiff)").frame(width: 32)
            Text("\(r.points)").fontWeight(.heavy).foregroundStyle(PP.C.text).frame(width: 34)
        }
        .font(.system(size: 13, weight: .medium, design: .rounded)).monospacedDigit().foregroundStyle(PP.C.text2)
        .padding(.horizontal, PP.S.md).padding(.vertical, 8)
        .background(hl ? PP.C.pulse.opacity(0.08) : .clear)
    }

    private func zoneColor(_ d: String?) -> Color {
        guard let d = d?.lowercased() else { return .clear }
        if d.contains("champions league") || d.contains("promotion") && !d.contains("play") { return PP.C.blue }
        if d.contains("europa") || d.contains("conference") || d.contains("play") { return PP.C.win }
        if d.contains("relegation") { return PP.C.loss }
        return PP.C.text3
    }
}

// MARK: - H2H

struct H2HTab: View {
    let fixture: Fixture
    let items: [Fixture]
    @Environment(AppModel.self) private var model

    var body: some View {
        let played = items.filter(\.status.isFinished)
        let homeWins = played.filter { ($0.home.id == fixture.home.id && $0.home.winner == true) || ($0.away.id == fixture.home.id && $0.away.winner == true) }.count
        let awayWins = played.filter { ($0.home.id == fixture.away.id && $0.home.winner == true) || ($0.away.id == fixture.away.id && $0.away.winner == true) }.count
        let draws = played.count - homeWins - awayWins
        VStack(spacing: PP.S.lg) {
            if played.isEmpty {
                Card { EmptyState(icon: "arrow.left.arrow.right", title: "No previous meetings on record") }
            } else {
                Card {
                    HStack {
                        tally(homeWins, fixture.home.name, PP.C.pulse); Spacer()
                        tally(draws, "Draws", PP.C.draw); Spacer()
                        tally(awayWins, fixture.away.name, PP.C.blue)
                    }
                }
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(played.sorted { $0.kickoff > $1.kickoff }) { f in
                            NavigationLink(value: Route.match(f.id)) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("\(Fmt.dayShort(f.kickoff, tz: model.prefs.timeZone)) \(Calendar.current.component(.year, from: f.kickoff)) · \(f.league.name)")
                                        .font(PP.F.micro).foregroundStyle(PP.C.text3).padding([.top, .horizontal], PP.S.md)
                                    MatchRow(fixture: f)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
    private func tally(_ n: Int, _ label: String, _ c: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(n)").font(PP.F.score(28)).foregroundStyle(c)
            Text(label).font(PP.F.caption).foregroundStyle(PP.C.text2).lineLimit(1)
        }.frame(maxWidth: 110)
    }
}

// MARK: - Odds

struct OddsTab: View {
    let odds: OddsBundle
    @State private var live = false

    var body: some View {
        let board = (live ? odds.live : odds.preMatch) ?? odds.preMatch ?? odds.live
        VStack(alignment: .leading, spacing: PP.S.lg) {
            if odds.live != nil && odds.preMatch != nil {
                Picker("", selection: $live) { Text("Pre-match").tag(false); Text("Live").tag(true) }.pickerStyle(.segmented)
            }
            if let board {
                HStack(spacing: 6) {
                    Image(systemName: board.live ? "dot.radiowaves.left.and.right" : "clock")
                    Text(board.live ? "In-play prices" : "Pre-match prices")
                    if let u = board.updatedAt, let d = ISO8601DateFormatter().date(from: u) { Text("· updated \(Fmt.relative(d))") }
                }
                .font(PP.F.caption).foregroundStyle(board.live ? PP.C.live : PP.C.text2)
                ForEach(board.bookmakers.prefix(6)) { b in
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(b.name).font(PP.F.headline).foregroundStyle(PP.C.text)
                            ForEach(b.markets) { m in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(m.key).font(PP.F.caption).foregroundStyle(PP.C.text3)
                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)], spacing: 6) {
                                        ForEach(m.outcomes, id: \.label) { o in
                                            VStack(spacing: 2) {
                                                Text(o.label).font(PP.F.micro).foregroundStyle(PP.C.text2).lineLimit(1)
                                                Text(String(format: "%.2f", o.price)).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(PP.C.text)
                                            }
                                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                                            .background(PP.C.surfaceHi, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Text("Pre-match prices published by ESPN's betting partner (converted to decimal). Informational only. 18+.").font(PP.F.micro).foregroundStyle(PP.C.text3)
            }
        }
    }
}

// MARK: - TV

struct BroadcastTab: View {
    let info: BroadcastInfo?
    @Environment(AppModel.self) private var model
    @State private var safari: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: PP.S.lg) {
            HStack {
                Text("Viewing country").font(PP.F.caption).foregroundStyle(PP.C.text2)
                Spacer()
                Text("\(flag(model.prefs.broadcastCountry)) \(countryName(model.prefs.broadcastCountry))").font(PP.F.callout.weight(.semibold))
            }
            if let info {
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Confirmed for this match", systemImage: "checkmark.seal.fill").font(PP.F.headline)
                            .foregroundStyle(info.confirmed.stations.isEmpty ? PP.C.text2 : PP.C.win)
                        if info.confirmed.stations.isEmpty {
                            Text(info.confirmed.source == nil ? "No free per-match TV listing exists for \(countryName(info.country)) — competition rights are shown below." :
                                    info.confirmed.checked ? "No channel has been confirmed for this match in \(countryName(info.country)) yet." :
                                    "The listings provider has no entry for this match.")
                                .font(PP.F.callout).foregroundStyle(PP.C.text2)
                        }
                        ForEach(info.confirmed.stations) { s in
                            HStack(spacing: 10) {
                                RemoteImage(url: s.logo, size: 28) { Image(systemName: "tv").foregroundStyle(PP.C.text3) }
                                Text(s.name ?? "").font(PP.F.callout.weight(.semibold))
                                Spacer()
                                if let t = s.type { Pill(text: t.uppercased()) }
                            }
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Competition rights", systemImage: "doc.text.magnifyingglass").font(PP.F.headline).foregroundStyle(PP.C.text)
                        Text("Who holds the rights to this competition in \(countryName(info.country)). It does not guarantee this specific match is shown.")
                            .font(PP.F.caption).foregroundStyle(PP.C.text3)
                        if info.competitionRights.isEmpty {
                            Text("No verified rights record for this competition here.").font(PP.F.callout).foregroundStyle(PP.C.text2)
                        }
                        ForEach(info.competitionRights) { r in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack { Text(r.broadcaster).font(PP.F.callout.weight(.bold)); if r.exclusive { Pill(text: "EXCLUSIVE") } }
                                if !r.streaming.isEmpty { Text("Streaming: \(r.streaming.joined(separator: ", "))").font(PP.F.caption).foregroundStyle(PP.C.text2) }
                                Text("Rights until \(r.validUntil)").font(PP.F.caption).foregroundStyle(PP.C.text3)
                                Button("Source") { safari = r.source }.font(PP.F.caption.weight(.semibold))
                            }
                        }
                    }
                }
            } else {
                Card { EmptyState(icon: "tv.slash", title: "Broadcast info unavailable") }
            }
        }
        .sheet(item: $safari) { SafariView(url: $0).ignoresSafeArea() }
    }
}

func flag(_ iso: String) -> String {
    iso.uppercased().unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map(String.init).joined()
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(PP.C.pulse)
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

// MARK: - Commentary

struct CommentaryTab: View {
    let items: [CommentaryItem]
    var body: some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { c in
                    HStack(alignment: .top, spacing: 12) {
                        Text(c.extra.map { "\(c.minute)+\($0)'" } ?? "\(c.minute)'")
                            .font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(c.goal ? PP.C.pulse : PP.C.text2).frame(width: 44, alignment: .leading)
                        Text(c.text).font(PP.F.callout.weight(c.important ? .semibold : .regular)).foregroundStyle(PP.C.text)
                    }
                    .padding(PP.S.md)
                    Divider().overlay(PP.C.stroke)
                }
            }
        }
    }
}

// MARK: - Player match sheet (tap on a rating)

struct PlayerMatchSheet: View {
    let fixtureID: Int
    let target: PlayerSheetTarget
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var perf: MatchPlayer?
    @State private var error: Error?

    var body: some View {
        ScrollView {
            VStack(spacing: PP.S.lg) {
                HStack(spacing: 14) {
                    PlayerAvatar(url: target.photo, name: target.name, size: 58)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(target.name).font(PP.F.title).foregroundStyle(PP.C.text)
                        if let p = perf { Text([p.position, p.minutes.map { "\($0) min" }].compactMap { $0 }.joined(separator: " · ")).font(PP.F.caption).foregroundStyle(PP.C.text2) }
                    }
                    Spacer()
                    if let r = perf?.rating { RatingBadge(rating: r).scaleEffect(1.5) }
                }
                if let p = perf {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        tile("Goals", p.goals); tile("Assists", p.assists); tile("Shots", p.shots?.total)
                        tile("On target", p.shots?.on); tile("Passes", p.passes?.total); tile("Key passes", p.passes?.key)
                        tile("Accurate passes", p.passes?.accuracy?.value)
                        tile("Tackles", p.tackles?.total); tile("Interceptions", p.tackles?.interceptions)
                        tile("Duels won", p.duels?.won); tile("Dribbles", p.dribbles?.success); tile("Fouls", p.fouls?.committed)
                        if p.saves != nil { tile("Saves", p.saves) }
                    }
                } else if let error {
                    ErrorState(error: error)
                } else {
                    SkeletonList(count: 3, height: 70)
                }
                Button("Open full profile") { dismiss(); model.open(.player(target.id)) }.buttonStyle(PrimaryButtonStyle())
            }
            .padding(PP.S.xl)
        }
        .task {
            do { perf = try await APIClient.shared.playerPerformance(fixture: fixtureID, player: target.id) }
            catch { self.error = error }
        }
    }

    private func tile(_ label: String, _ value: Int?, suffix: String = "") -> some View {
        VStack(spacing: 4) {
            Text(value.map { "\($0)\(suffix)" } ?? "–").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(PP.C.text)
            Text(label).font(PP.F.micro).foregroundStyle(PP.C.text2).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(PP.C.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
