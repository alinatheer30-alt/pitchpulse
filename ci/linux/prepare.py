"""Assembles the non-UI code + tests into a Swift package so they compile and run on Linux."""
import pathlib, re, shutil
root = pathlib.Path(__file__).resolve().parents[2]; out = root / "linuxpkg"
shutil.rmtree(out, ignore_errors=True)
src = out / "Sources/PitchPulse"; tst = out / "Tests/PitchPulseTests"
src.mkdir(parents=True); tst.mkdir(parents=True)
for n in "Models ESPN APIClient LeagueCatalog Preferences Broadcasts MatchAnalysis PlayerRatings WidgetSchedule ChannelGuide".split():
    s = (root / f"ios/Shared/{n}.swift").read_text()
    s = s.replace("import Foundation\n", "import Foundation\n#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif\n", 1)
    s = re.sub(r"FileManager\.default\.containerURL\(forSecurityApplicationGroupIdentifier: AppGroup\.id\)\s*\?\? ", "", s)
    (src / f"{n}.swift").write_text(s)
theme = (root / "ios/Shared/Theme.swift").read_text()
fmt = theme[theme.index("enum Fmt {"):]
fmt = re.sub(r"RelativeDateTimeFormatter\(\)\.localizedString\(for: date, relativeTo: \.now\)", '""', fmt)
(src / "Shims.swift").write_text("import Foundation\n" + fmt + '''
final class TeamColors: @unchecked Sendable {
    static let shared = TeamColors()
    func record(_ id: Int, _ a: String?, _ b: String?) {}
    func persist() {}
}
enum ListFormatter { static func localizedString(byJoining s: [String]) -> String { s.joined(separator: ", ") } }
''')
for f in (root / "ios/PitchPulseTests").glob("*.swift"): shutil.copy(f, tst)
(out / "Package.swift").write_text('''// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "PitchPulse", targets: [.target(name: "PitchPulse"), .testTarget(name: "PitchPulseTests", dependencies: ["PitchPulse"])])
''')
