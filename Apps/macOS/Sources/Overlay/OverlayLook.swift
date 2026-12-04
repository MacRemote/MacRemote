import AppKit
import MacRemoteKit

/// The pointer look settings of the menu panel, kept in user defaults.
enum OverlayLookSettings {
    static let laserColorKey = "laserColor"
    static let dimLevelKey = "dimLevel"
    static let dimLevels: [Double] = [0.5, 0.7, 0.85]
    static let defaultDimLevel = 0.7

    enum LaserColor: String, CaseIterable, Identifiable {
        case red
        case green
        case blue

        var id: Self { self }

        var title: String { rawValue.capitalized }

        var color: NSColor {
            switch self {
            case .red: NSColor(srgbRed: 1, green: 0x3B / 255, blue: 0x3B / 255, alpha: 1)
            case .green: NSColor(srgbRed: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255, alpha: 1)
            case .blue: NSColor(srgbRed: 0x0A / 255, green: 0x84 / 255, blue: 1, alpha: 1)
            }
        }
    }

    static var laserColor: LaserColor {
        UserDefaults.standard.string(forKey: laserColorKey).flatMap(LaserColor.init(rawValue:)) ?? .red
    }

    static var dimLevel: Double {
        UserDefaults.standard.object(forKey: dimLevelKey) as? Double ?? defaultDimLevel
    }
}

/// What one overlay panel draws.
struct OverlayLook: Equatable {
    var tool: PresenterTool
    /// The pointer, in the panel's coordinates with the origin at the top left.
    var point: CGPoint
    var radius: CGFloat
    var laserColor: NSColor
    var dimLevel: Double
}
