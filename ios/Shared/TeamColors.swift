import SwiftUI

/// Club colours learned from the feed (primary + alternate), remembered for every screen and widget.
final class TeamColors: @unchecked Sendable {
    static let shared = TeamColors()
    private let lock = NSLock()
    private var map: [String: String]
    private var dirty = false
    private let key = "pp.teamcolors.v1"
    private init() { map = AppGroup.defaults.dictionary(forKey: key) as? [String: String] ?? [:] }

    func record(_ id: Int, _ primary: String?, _ alternate: String?) {
        guard let p = primary, UInt32(p, radix: 16) != nil, p.count == 6 else { return }
        let v = p + "," + (alternate ?? "")
        lock.lock(); defer { lock.unlock() }
        if map[String(id)] != v { map[String(id)] = v; dirty = true }
    }
    func persist() {
        lock.lock(); defer { lock.unlock() }
        if dirty { AppGroup.defaults.set(map, forKey: key); dirty = false }
    }
    private func swatches(_ id: Int) -> [RGB] {
        lock.lock(); defer { lock.unlock() }
        return (map[String(id)] ?? "").split(separator: ",").compactMap { UInt32($0, radix: 16).map(RGB.init(hex:)) }
    }

    /// Two distinguishable colours for a match. If the kits clash the away side uses its alternate.
    func pair(home: Int, away: Int) -> (home: RGB, away: RGB) {
        let h = swatches(home).first ?? RGB(hex: 0x2B4C7E)
        let options = swatches(away) + [RGB(hex: 0x7A8699), RGB(hex: 0xB23A48)]
        return (h, options.first { $0.distance(h) > 0.32 } ?? options[0])
    }
}

struct RGB: Hashable, Sendable {
    var r: Double, g: Double, b: Double
    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    init(hex: UInt32) { r = Double((hex >> 16) & 255) / 255; g = Double((hex >> 8) & 255) / 255; b = Double(hex & 255) / 255 }
    var luma: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    func distance(_ o: RGB) -> Double { let x = r - o.r, y = g - o.g, z = b - o.b; return (x * x + y * y + z * z).squareRoot() }
    private func mix(_ o: Double, _ t: Double) -> RGB { RGB(r: r + (o - r) * t, g: g + (o - g) * t, b: b + (o - b) * t) }
    /// Dark enough to sit behind white text.
    var backdrop: Color { let l = luma; let c = l > 0.34 ? RGB(r: r * 0.34 / l, g: g * 0.34 / l, b: b * 0.34 / l) : self; return Color(.sRGB, red: c.r, green: c.g, blue: c.b) }
    /// Light enough to read as a bar on the navy surfaces.
    var bar: Color { let c = luma < 0.3 ? mix(1, 0.38) : self; return Color(.sRGB, red: c.r, green: c.g, blue: c.b) }
}
