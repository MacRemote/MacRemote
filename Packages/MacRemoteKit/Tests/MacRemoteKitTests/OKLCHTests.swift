import Testing

@testable import MacRemoteKit

extension RGB {
    func isClose(to other: RGB, tolerance: Double = 0.002) -> Bool {
        abs(r - other.r) <= tolerance && abs(g - other.g) <= tolerance
            && abs(b - other.b) <= tolerance && abs(alpha - other.alpha) <= tolerance
    }
}

@Test func whiteAndBlack() {
    #expect(OKLCH(1, 0, 0).srgb.isClose(to: RGB(hex: 0xFFFFFF)))
    #expect(OKLCH(0, 0, 0).srgb.isClose(to: RGB(hex: 0x000000)))
}

@Test func cssPrimaries() {
    // The reference values come from CSS Color 4.
    #expect(OKLCH(0.62796, 0.25768, 29.2339).srgb.isClose(to: RGB(hex: 0xFF0000), tolerance: 0.01))
    #expect(OKLCH(0.86644, 0.29483, 142.4953).srgb.isClose(to: RGB(hex: 0x00FF00), tolerance: 0.01))
    #expect(OKLCH(0.45201, 0.31321, 264.0520).srgb.isClose(to: RGB(hex: 0x0000FF), tolerance: 0.01))
}

@Test func alphaPassesThrough() {
    #expect(OKLCH(0.5, 0.1, 200, alpha: 0.4).srgb.alpha == 0.4)
}

@Test func outOfGamutIsClamped() {
    let rgb = OKLCH(0.9, 0.4, 30).srgb
    for component in [rgb.r, rgb.g, rgb.b] {
        #expect((0...1).contains(component))
    }
}

@Test func hexInitializer() {
    let rgb = RGB(hex: 0xFF3B3B)
    #expect(rgb.isClose(to: RGB(r: 1, g: 59.0 / 255, b: 59.0 / 255)))
}
