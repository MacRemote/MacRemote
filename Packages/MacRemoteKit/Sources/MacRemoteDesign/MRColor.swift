import MacRemoteKit
import SwiftUI

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

/// The theme colors as SwiftUI colors. Each color resolves its dark or light value from the current appearance,
/// so views follow an appearance change with no extra code.
public struct MRPalette: Sendable {
    public let background: Color
    public let background2: Color
    public let surface: Color
    public let text: Color
    public let text2: Color
    public let text3: Color
    public let line: Color
    public let line2: Color
    public let accent: Color
    public let accentQuiet: Color
    public let onAccent: Color
    public let danger: Color
    public let laser: Color
    /// The fill of the touch surface.
    public let canvas: Color

    init(dark: ThemeColors, light: ThemeColors) {
        func token(_ path: KeyPath<ThemeColors, RGB>) -> Color {
            Color.dynamic(dark: dark[keyPath: path], light: light[keyPath: path])
        }
        background = token(\.background)
        background2 = token(\.background2)
        surface = token(\.surface)
        text = token(\.text)
        text2 = token(\.text2)
        text3 = token(\.text3)
        line = token(\.line)
        line2 = token(\.line2)
        accent = token(\.accent)
        accentQuiet = token(\.accentQuiet)
        onAccent = token(\.onAccent)
        danger = token(\.danger)
        laser = token(\.laser)
        canvas = token(\.canvas)
    }
}

extension Color {
    /// The MacRemote theme colors.
    public static let mr = MRPalette(dark: .dark, light: .light)

    /// A color with a fixed value, for drawings that do not follow the appearance.
    public init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: rgb.alpha)
    }

    static func dynamic(dark: RGB, light: RGB) -> Color {
        #if canImport(UIKit)
            Color(
                uiColor: UIColor { traits in
                    UIColor(traits.userInterfaceStyle == .dark ? dark : light)
                })
        #else
            Color(
                nsColor: NSColor(name: nil) { appearance in
                    let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    return NSColor(isDark ? dark : light)
                })
        #endif
    }
}

#if canImport(UIKit)
    extension UIColor {
        convenience init(_ rgb: RGB) {
            self.init(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: rgb.alpha)
        }
    }
#else
    extension NSColor {
        convenience init(_ rgb: RGB) {
            self.init(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: rgb.alpha)
        }
    }
#endif
