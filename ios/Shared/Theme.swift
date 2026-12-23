import SwiftUI

// PitchPulse design system.
// Identity: the app icon's night navy, club colours on every match, scoreboard numerals, one signature
// "Pulse" lime used sparingly for brand + focus, and a separate live red that only ever means LIVE.

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum PP {
    enum C {
        static let bg = Color(hex: 0x0B1220)
        static let bgRaised = Color(hex: 0x101A2B)
        static let surface = Color(hex: 0x152034)
        static let surfaceHi = Color(hex: 0x213049)
        static let stroke = Color.white.opacity(0.07)
        static let strokeHi = Color.white.opacity(0.12)

        static let text = Color(hex: 0xF2F4F7)
        static let text2 = Color(hex: 0xAEBBD0)
        static let text3 = Color(hex: 0x8291AB)

        static let pulse = Color(hex: 0xC6F432)      // brand accent
        static let pulseInk = Color(hex: 0x0A0D05)   // text on pulse
        static let live = Color(hex: 0xFF3B4D)       // only for live state
        static let win = Color(hex: 0x2FD27A)
        static let draw = Color(hex: 0x8A94A3)
        static let loss = Color(hex: 0xFF5A5F)
        static let yellow = Color(hex: 0xFFD23F)
        static let red = Color(hex: 0xFF3B4D)
        static let blue = Color(hex: 0x4DA3FF)
        static let pitch = Color(hex: 0x0F3B24)
        static let pitchStripe = Color(hex: 0x124429)
        static let pitchLine = Color.white.opacity(0.22)

        static func rating(_ r: Double?) -> Color {
            guard let r else { return text3 }
            switch r {
            case 8...: return Color(hex: 0x1EC8E6)
            case 7..<8: return Color(hex: 0x2FD27A)
            case 6.5..<7: return Color(hex: 0xA6D93A)
            case 6..<6.5: return Color(hex: 0xF5B83D)
            default: return Color(hex: 0xFF6A4D)
            }
        }
    }

    enum S { static let xs: CGFloat = 4, sm: CGFloat = 8, md: CGFloat = 12, lg: CGFloat = 16, xl: CGFloat = 20, xxl: CGFloat = 28 }
    enum R { static let chip: CGFloat = 10, card: CGFloat = 14, hero: CGFloat = 18, small: CGFloat = 8 }

    enum F {
        static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .default) }
        static func score(_ size: CGFloat) -> Font { .system(size: size * 1.12, weight: .heavy).width(.compressed).monospacedDigit() }
        static let title = Font.system(size: 22, weight: .bold)
        static let headline = Font.system(size: 16, weight: .semibold)
        static let body = Font.system(size: 15, weight: .regular)
        static let callout = Font.system(size: 14, weight: .medium)
        static let caption = Font.system(size: 12, weight: .medium)
        static let micro = Font.system(size: 10.5, weight: .semibold)
        static let eyebrow = Font.system(size: 13, weight: .semibold)
    }

    static let heroGradient = LinearGradient(colors: [Color(hex: 0x1A2230), Color(hex: 0x0B0F15)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let pulseGlow = RadialGradient(colors: [C.pulse.opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
}

// MARK: - Formatting

enum Fmt {
    static func time(_ date: Date, tz: TimeZone) -> String {
        let f = DateFormatter(); f.timeZone = tz; f.locale = .current
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: date)
    }
    static func day(_ date: Date, tz: TimeZone) -> String {
        var cal = Calendar.current; cal.timeZone = tz
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let f = DateFormatter(); f.timeZone = tz; f.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return f.string(from: date)
    }
    static func dayShort(_ date: Date, tz: TimeZone) -> String {
        let f = DateFormatter(); f.timeZone = tz; f.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return f.string(from: date)
    }
    static func full(_ date: Date, tz: TimeZone) -> String {
        let f = DateFormatter(); f.timeZone = tz; f.dateStyle = .full; f.timeStyle = .short
        return f.string(from: date)
    }
    static func relative(_ date: Date) -> String {
        RelativeDateTimeFormatter().localizedString(for: date, relativeTo: .now)
    }
    static func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").filter { !$0.hasSuffix(".") }
        let letters = (parts.count > 1 ? [parts.first, parts.last] : [parts.first]).compactMap { $0?.first }
        return String(letters).uppercased()
    }
    static func shortName(_ name: String) -> String {
        let parts = name.split(separator: " ")
        return parts.count > 1 ? String(parts.last!) : name
    }
}
