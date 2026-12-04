import MacRemoteKit
import SwiftUI
import Testing

@testable import MacRemoteDesign

@Test func colorSchemeForPreference() {
    #expect(AppearancePreference.dark.colorScheme == .dark)
    #expect(AppearancePreference.light.colorScheme == .light)
    #expect(AppearancePreference.auto.colorScheme == nil)
}

#if os(macOS)
    import AppKit

    private func resolved(_ color: Color, in name: NSAppearance.Name) -> RGB {
        var result = RGB(r: -1, g: -1, b: -1)
        NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            let ns = NSColor(color).usingColorSpace(.sRGB)!
            result = RGB(
                r: Double(ns.redComponent), g: Double(ns.greenComponent),
                b: Double(ns.blueComponent), alpha: Double(ns.alphaComponent))
        }
        return result
    }

    private func close(_ a: RGB, _ b: RGB) -> Bool {
        abs(a.r - b.r) < 0.01 && abs(a.g - b.g) < 0.01 && abs(a.b - b.b) < 0.01
            && abs(a.alpha - b.alpha) < 0.01
    }

    @Test func tokensFollowTheAppearance() {
        #expect(close(resolved(Color.mr.background, in: .darkAqua), ThemeColors.dark.background))
        #expect(close(resolved(Color.mr.background, in: .aqua), ThemeColors.light.background))
        #expect(close(resolved(Color.mr.accent, in: .darkAqua), ThemeColors.dark.accent))
        #expect(close(resolved(Color.mr.accent, in: .aqua), ThemeColors.light.accent))
        #expect(close(resolved(Color.mr.line2, in: .aqua), ThemeColors.light.line2))
    }

    @Test @MainActor func nsAppearanceForPreference() {
        #expect(AppearancePreference.dark.nsAppearance?.name == .darkAqua)
        #expect(AppearancePreference.light.nsAppearance?.name == .aqua)
        #expect(AppearancePreference.auto.nsAppearance == nil)
    }
#endif

@Test(arguments: [ThemeColors.dark, ThemeColors.light])
func sectionLabelTextIsReadable(theme: ThemeColors) {
    // Section labels are 10-point text, so they need the 4.5:1 contrast of small text.
    #expect(contrastRatio(theme[keyPath: MRSectionLabel.textToken], theme.background) >= 4.5)
}
