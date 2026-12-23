import Foundation

/// Exact TV channels per match, read from data/channels.json in the PitchPulse repo.
/// A match or country that isn't in the file is shown as "not published yet", never guessed.
struct ChannelGuide: Codable, Sendable {
    struct Entry: Codable, Sendable {
        let date: String // UTC day of kick-off, yyyy-MM-dd
        let home: String
        let away: String
        let channels: [String: [String]] // country code → channel names
    }
    let updated: String
    let matches: [Entry]

    static let url = "https://raw.githubusercontent.com/alinatheer30-alt/pitchpulse/main/data/channels.json"

    static func key(_ s: String) -> String { String(s.lowercased().filter { $0.isLetter || $0.isNumber }) }

    func channels(for f: Fixture) -> [String: [String]] {
        let d = ESPN.ymd(f.kickoff)
        return matches.first { $0.date.replacingOccurrences(of: "-", with: "") == d && Self.key($0.home) == Self.key(f.home.name) && Self.key($0.away) == Self.key(f.away.name) }?.channels ?? [:]
    }
}

extension APIClient {
    func channelGuide() async -> ChannelGuide? {
        guard let d = try? await data(ChannelGuide.url, ttl: 1800) else { return nil }
        return try? JSONDecoder().decode(ChannelGuide.self, from: d)
    }
}
