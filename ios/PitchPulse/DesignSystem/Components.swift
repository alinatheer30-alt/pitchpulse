import SwiftUI

// MARK: - Images

struct Crest: View {
    let url: URL?
    var name: String = ""
    var size: CGFloat = 28

    var body: some View {
        RemoteImage(url: url, size: size) {
            ZStack {
                Circle().fill(PP.C.surfaceHi)
                Image(systemName: "shield.fill").font(.system(size: size * 0.46)).foregroundStyle(PP.C.text3)
            }
        }
        .accessibilityLabel(name)
    }
}

struct PlayerAvatar: View {
    let url: URL?
    let name: String
    var size: CGFloat = 40
    var ring: Color? = nil

    var body: some View {
        RemoteImage(url: url, size: size, contentMode: .fill) {
            ZStack {
                LinearGradient(colors: [PP.C.surfaceHi, PP.C.surface], startPoint: .top, endPoint: .bottom)
                Text(Fmt.initials(name))
                    .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                    .foregroundStyle(PP.C.text2)
            }
        }
        .background(PP.C.surfaceHi)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(ring ?? PP.C.strokeHi, lineWidth: ring == nil ? 1 : 2))
        .accessibilityLabel(name)
    }
}

// MARK: - Badges

struct LiveBadge: View {
    let text: String
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(PP.C.live).frame(width: 6, height: 6)
                .scaleEffect(pulse ? 1.0 : 0.6).opacity(pulse ? 1 : 0.5)
            Text(text).font(PP.F.micro).monospacedDigit()
        }
        .foregroundStyle(PP.C.live)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(PP.C.live.opacity(0.14), in: Capsule())
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true } }
        .accessibilityLabel("Live, \(text)")
    }
}

struct RatingBadge: View {
    let rating: Double?
    var compact = false
    var body: some View {
        if let rating {
            Text(String(format: "%.1f", rating))
                .font(.system(size: compact ? 10 : 12, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(.black.opacity(0.85))
                .padding(.horizontal, compact ? 4 : 6).padding(.vertical, compact ? 1.5 : 3)
                .background(PP.C.rating(rating), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }
}

struct Pill: View {
    let text: String
    var color: Color = PP.C.text2
    var filled = false
    var body: some View {
        Text(text).font(PP.F.micro)
            .foregroundStyle(filled ? PP.C.pulseInk : color)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(filled ? AnyShapeStyle(PP.C.pulse) : AnyShapeStyle(color.opacity(0.13)), in: Capsule())
    }
}

struct FormDots: View {
    let results: [String] // W/D/L, most recent last
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                Text(r).font(.system(size: 10, weight: .heavy, design: .rounded))
                    .frame(width: 18, height: 18)
                    .foregroundStyle(.black.opacity(0.8))
                    .background(r == "W" ? PP.C.win : r == "L" ? PP.C.loss : PP.C.draw, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
    }
}

// MARK: - Containers

struct Card<Content: View>: View {
    var padding: CGFloat = PP.S.lg
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PP.C.surface, in: RoundedRectangle(cornerRadius: PP.R.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PP.R.card, style: .continuous).strokeBorder(PP.C.stroke))
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var action: (title: String, run: () -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased()).font(PP.F.eyebrow).foregroundStyle(PP.C.text2).tracking(0.6)
                if let subtitle { Text(subtitle).font(PP.F.caption).foregroundStyle(PP.C.text3) }
            }
            Spacer()
            if let action {
                Button(action.title, action: action.run).font(PP.F.caption.weight(.semibold)).foregroundStyle(PP.C.pulse)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct ScreenBackground: View {
    var body: some View {
        ZStack {
            PP.C.bg
            PP.pulseGlow.opacity(0.5)
        }
        .ignoresSafeArea()
    }
}

// MARK: - States

struct Skeleton: View {
    var height: CGFloat = 64
    var radius: CGFloat = PP.R.card
    @State private var phase: CGFloat = -1
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(PP.C.surface)
            .overlay(
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.06), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.6)
                        .offset(x: phase * g.size.width * 1.4)
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            )
            .frame(height: height)
            .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 } }
    }
}

struct SkeletonList: View {
    var count = 6
    var height: CGFloat = 64
    var body: some View {
        VStack(spacing: 10) { ForEach(0..<count, id: \.self) { _ in Skeleton(height: height) } }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    var message: String? = nil
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 30, weight: .semibold)).foregroundStyle(PP.C.text3)
            Text(title).font(PP.F.headline).foregroundStyle(PP.C.text)
            if let message { Text(message).font(PP.F.callout).foregroundStyle(PP.C.text2).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40).padding(.horizontal, 24)
    }
}

struct ErrorState: View {
    let error: Error
    var retry: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 12) {
            EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load", message: error.localizedDescription)
            if let retry { Button("Try again", action: retry).buttonStyle(PrimaryButtonStyle()) }
        }
    }
}

struct StaleBanner: View {
    var body: some View {
        Label("Showing saved data — live updates paused", systemImage: "clock.arrow.circlepath")
            .font(PP.F.caption).foregroundStyle(PP.C.yellow)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(PP.C.yellow.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(PP.C.pulseInk)
            .padding(.horizontal, 22).frame(height: 50)
            .frame(maxWidth: .infinity)
            .background(PP.C.pulse, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct FollowButton: View {
    let following: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: following ? "checkmark" : "plus").font(.system(size: 12, weight: .heavy))
                Text(following ? "Following" : "Follow").font(.system(size: 14, weight: .bold))
            }
            .foregroundStyle(following ? PP.C.text : PP.C.pulseInk)
            .padding(.horizontal, 14).frame(height: 34)
            .background(following ? AnyShapeStyle(PP.C.surfaceHi) : AnyShapeStyle(PP.C.pulse), in: Capsule())
            .overlay(Capsule().strokeBorder(following ? PP.C.strokeHi : .clear))
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.selection, trigger: following)
    }
}

/// Horizontally scrolling segmented control used by the match centre and profiles.
struct SegmentBar<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    @Namespace private var ns

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items.indices, id: \.self) { i in
                        let item = items[i]
                        let selected = item.0 == selection
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { selection = item.0 }
                            Haptics.select()
                        } label: {
                            Text(item.1)
                                .font(.system(size: 14, weight: selected ? .bold : .semibold))
                                .foregroundStyle(selected ? PP.C.pulseInk : PP.C.text2)
                                .padding(.horizontal, 14).frame(height: 34)
                                .background {
                                    if selected { Capsule().fill(PP.C.pulse).matchedGeometryEffect(id: "seg", in: ns) }
                                }
                        }
                        .buttonStyle(.plain)
                        .id(item.0)
                    }
                }
                .padding(.horizontal, PP.S.lg)
            }
            .onChange(of: selection) { _, v in withAnimation { proxy.scrollTo(v, anchor: .center) } }
        }
    }
}
