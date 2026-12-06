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
        #expect(close(resolved(Color.mr.canvas, in: .darkAqua), ThemeColors.dark.canvas))
        #expect(close(resolved(Color.mr.canvas, in: .aqua), ThemeColors.light.canvas))
        #expect(close(resolved(Color.mr.accent, in: .darkAqua), ThemeColors.dark.accent))
        #expect(close(resolved(Color.mr.accent, in: .aqua), ThemeColors.light.accent))
        #expect(close(resolved(Color.mr.onAccent, in: .darkAqua), ThemeColors.dark.onAccent))
    }

    /// The marks read the theme of the environment's color scheme, so an offscreen render with a set scheme (the
    /// icon tool) gets the right colors. These are the same values as the `Color.mr` tokens in that appearance.
    @Test func markColorsMatchTheTokens() {
        for (scheme, name) in [(ColorScheme.dark, NSAppearance.Name.darkAqua), (.light, .aqua)] {
            let theme = ThemeColors.forScheme(scheme)
            #expect(close(resolved(Color.mr.accent, in: name), theme.accent))
            #expect(close(resolved(Color.mr.accentQuiet, in: name), theme.accentQuiet))
        }
    }

    @Test @MainActor func nsAppearanceForPreference() {
        #expect(AppearancePreference.dark.nsAppearance?.name == .darkAqua)
        #expect(AppearancePreference.light.nsAppearance?.name == .aqua)
        #expect(AppearancePreference.auto.nsAppearance == nil)
    }
#endif
