import Testing

@testable import MacRemoteKit

@Test(arguments: [ThemeColors.dark, ThemeColors.light])
func themeContrast(theme: ThemeColors) {
    #expect(contrastRatio(theme.text, theme.background) >= 7)
    #expect(contrastRatio(theme.text, theme.surface) >= 7)
    #expect(contrastRatio(theme.accent, theme.background) >= 4.5)
}

/// Prominent teal buttons put `onAccent` text on the accent.
@Test(arguments: [ThemeColors.dark, ThemeColors.light])
func onAccentIsReadableOnAccent(theme: ThemeColors) {
    #expect(contrastRatio(theme.onAccent, theme.accent) >= 4.5)
}

/// The apps use the system backgrounds, and the accent is the tint on them.
@Test func accentIsReadableOnSystemBackgrounds() {
    for background in [RGB(hex: 0x000000), RGB(hex: 0x1C1C1E)] {
        #expect(contrastRatio(ThemeColors.dark.accent, background) >= 4.5)
    }
    for background in [RGB(hex: 0xFFFFFF), RGB(hex: 0xF2F2F7)] {
        #expect(contrastRatio(ThemeColors.light.accent, background) >= 4.5)
    }
}

/// Active hints on the touch surface use the accent on the canvas.
@Test(arguments: [ThemeColors.dark, ThemeColors.light])
func accentIsReadableOnCanvas(theme: ThemeColors) {
    #expect(contrastRatio(theme.accent, theme.canvas) >= 4.5)
}

@Test func contrastExtremes() {
    let white = RGB(hex: 0xFFFFFF)
    let black = RGB(hex: 0x000000)
    #expect(abs(contrastRatio(white, black) - 21) < 0.01)
    #expect(abs(contrastRatio(black, white) - 21) < 0.01)
    #expect(contrastRatio(white, white) == 1)
}

@Test func translucentTokensUseTextAndLineColors() {
    #expect(ThemeColors.dark.text2.alpha == 0.72)
    #expect(ThemeColors.dark.text3.alpha == 0.51)
    #expect(ThemeColors.light.text3.alpha == 0.65)
    #expect(ThemeColors.dark.line.isClose(to: RGB(r: 1, g: 1, b: 1, alpha: 0.08)))
    #expect(ThemeColors.light.line2.isClose(to: RGB(r: 0, g: 0, b: 0, alpha: 0.14)))
}

@Test func laserIsTheSameInBothThemes() {
    #expect(ThemeColors.dark.laser == ThemeColors.light.laser)
    #expect(ThemeColors.dark.laser == RGB(hex: 0xFF3B3B))
}
