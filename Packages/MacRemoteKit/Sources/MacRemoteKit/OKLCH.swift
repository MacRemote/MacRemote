import Foundation

/// A color as gamma-encoded sRGB components, each in 0...1.
public struct RGB: Sendable, Equatable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var alpha: Double

    public init(r: Double, g: Double, b: Double, alpha: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.alpha = alpha
    }

    /// Makes a color from a hexadecimal value, for example `0xFF3B3B`.
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(
            r: Double((hex >> 16) & 0xFF) / 255,
            g: Double((hex >> 8) & 0xFF) / 255,
            b: Double(hex & 0xFF) / 255,
            alpha: alpha)
    }

    /// The same color with a different alpha.
    public func withAlpha(_ alpha: Double) -> RGB {
        RGB(r: r, g: g, b: b, alpha: alpha)
    }

    /// The WCAG relative luminance. Alpha is ignored.
    public var relativeLuminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}

/// A color in the OKLCH space, as CSS writes it: `oklch(l c h)`.
public struct OKLCH: Sendable, Equatable {
    public var l: Double
    public var c: Double
    /// The hue in degrees.
    public var h: Double
    public var alpha: Double

    public init(_ l: Double, _ c: Double, _ h: Double, alpha: Double = 1) {
        self.l = l
        self.c = c
        self.h = h
        self.alpha = alpha
    }

    /// The color in sRGB. Components outside the sRGB gamut are clamped to 0...1.
    public var srgb: RGB {
        // OKLCH to OKLab.
        let radians = h * .pi / 180
        let a = c * cos(radians)
        let b = c * sin(radians)

        // OKLab to linear sRGB (Björn Ottosson's matrices).
        let lPrime = l + 0.396_337_777_4 * a + 0.215_803_757_3 * b
        let mPrime = l - 0.105_561_345_8 * a - 0.063_854_172_8 * b
        let sPrime = l - 0.089_484_177_5 * a - 1.291_485_548_0 * b
        let lms = (lPrime * lPrime * lPrime, mPrime * mPrime * mPrime, sPrime * sPrime * sPrime)
        let red = 4.076_741_662_1 * lms.0 - 3.307_711_591_3 * lms.1 + 0.230_969_929_2 * lms.2
        let green = -1.268_438_004_6 * lms.0 + 2.609_757_401_1 * lms.1 - 0.341_319_396_5 * lms.2
        let blue = -0.004_196_086_3 * lms.0 - 0.703_418_614_7 * lms.1 + 1.707_614_701_0 * lms.2

        func encode(_ value: Double) -> Double {
            let encoded = value <= 0.003_130_8 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055
            return min(max(encoded, 0), 1)
        }
        return RGB(r: encode(red), g: encode(green), b: encode(blue), alpha: alpha)
    }
}

/// The WCAG contrast ratio of two colors, from 1 to 21. The order of the colors does not matter.
public func contrastRatio(_ first: RGB, _ second: RGB) -> Double {
    let lighter = max(first.relativeLuminance, second.relativeLuminance)
    let darker = min(first.relativeLuminance, second.relativeLuminance)
    return (lighter + 0.05) / (darker + 0.05)
}
