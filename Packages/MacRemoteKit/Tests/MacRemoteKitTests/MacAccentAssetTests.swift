import Foundation
import Testing

@testable import MacRemoteKit

/// The Mac app has no `.tint`: its controls follow the system accent, and the app accent asset gives the teal when
/// the user's accent is Multicolor. System prominent buttons put white text on it, so it uses the light-mode
/// accent in both appearances (the dark-mode accent is too light for white text).
@Test func macAccentAssetIsTheLightTeal() throws {
    let url = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "../../../../Apps/macOS/Resources/Assets.xcassets/AccentColor.colorset/Contents.json")
        .standardizedFileURL
    let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let colors = try #require(json["colors"] as? [[String: Any]])
    #expect(!colors.isEmpty)
    let accent = ThemeColors.light.accent
    for entry in colors {
        let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
        let value = { (key: String) in Double(components[key] ?? "") ?? -1 }
        #expect(abs(value("red") - accent.r) < 0.01)
        #expect(abs(value("green") - accent.g) < 0.01)
        #expect(abs(value("blue") - accent.b) < 0.01)
        #expect(contrastRatio(RGB(hex: 0xFFFFFF), accent) >= 4.5)
    }
}
