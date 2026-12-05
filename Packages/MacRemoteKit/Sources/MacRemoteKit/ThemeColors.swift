/// The color tokens of one theme. The values come from the facet tokens with the Teal accent (hue 205).
public struct ThemeColors: Sendable, Equatable {
    public var background: RGB
    /// The touch surface of the first look. The `mr-icons` tool still uses it.
    public var background2: RGB
    /// Buttons, cards and the icon tile.
    public var surface: RGB
    public var text: RGB
    public var text2: RGB
    public var text3: RGB
    public var line: RGB
    public var line2: RGB
    public var accent: RGB
    /// The quiet step of the accent, for frame strokes and corner ticks.
    public var accentQuiet: RGB
    /// Text on an accent fill.
    public var onAccent: RGB
    public var danger: RGB
    /// The laser color. It is the same in both themes.
    public var laser: RGB
    /// The fill of the touch surface: the accent hue with a low chroma, under the system glass controls.
    public var canvas: RGB

    public static let laserColor = RGB(hex: 0xFF3B3B)

    public static let dark: ThemeColors = {
        let text = OKLCH(0.95, 0.01, 260).srgb
        let white = RGB(r: 1, g: 1, b: 1)
        return ThemeColors(
            background: OKLCH(0.2, 0.012, 260).srgb,
            background2: OKLCH(0.23, 0.012, 260).srgb,
            surface: OKLCH(0.26, 0.012, 260).srgb,
            text: text,
            text2: text.withAlpha(0.72),
            text3: text.withAlpha(0.51),
            line: white.withAlpha(0.08),
            line2: white.withAlpha(0.14),
            accent: OKLCH(0.76, 0.06, 205).srgb,
            accentQuiet: OKLCH(0.6, 0.065, 205).srgb,
            onAccent: OKLCH(0.15, 0.012, 260).srgb,
            danger: OKLCH(0.76, 0.06, 15).srgb,
            laser: laserColor,
            canvas: OKLCH(0.24, 0.02, 205).srgb)
    }()

    public static let light: ThemeColors = {
        let text = OKLCH(0.2, 0.015, 260).srgb
        let black = RGB(r: 0, g: 0, b: 0)
        return ThemeColors(
            background: OKLCH(0.975, 0.004, 260).srgb,
            background2: OKLCH(0.955, 0.006, 260).srgb,
            surface: OKLCH(0.995, 0.002, 260).srgb,
            text: text,
            text2: text.withAlpha(0.72),
            text3: text.withAlpha(0.65),
            line: black.withAlpha(0.08),
            line2: black.withAlpha(0.14),
            accent: OKLCH(0.52, 0.07, 205).srgb,
            accentQuiet: OKLCH(0.64, 0.06, 205).srgb,
            onAccent: RGB(r: 1, g: 1, b: 1),
            danger: OKLCH(0.52, 0.07, 15).srgb,
            laser: laserColor,
            canvas: OKLCH(0.96, 0.012, 205).srgb)
    }()
}
