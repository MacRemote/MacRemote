import CoreGraphics
import Testing

@testable import MacRemoteKit

struct PointerClampTests {
    private let displayA = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let displayB = CGRect(x: 1440, y: 0, width: 1920, height: 1080)

    @Test func insidePointUnchanged() {
        #expect(PointerClamp.clamp(CGPoint(x: 100, y: 100), to: [displayA]) == CGPoint(x: 100, y: 100))
    }

    @Test func clampsPastRightEdge() {
        #expect(PointerClamp.clamp(CGPoint(x: 2000, y: 100), to: [displayA]) == CGPoint(x: 1439, y: 100))
    }

    @Test func clampsNegative() {
        #expect(PointerClamp.clamp(CGPoint(x: -50, y: -50), to: [displayA]) == CGPoint(x: 0, y: 0))
    }

    @Test func movesAcrossToSecondDisplay() {
        #expect(PointerClamp.clamp(CGPoint(x: 1500, y: 1000), to: [displayA, displayB]) == CGPoint(x: 1500, y: 1000))
    }

    @Test func gapBelowShorterDisplayClampsToNearest() {
        #expect(PointerClamp.clamp(CGPoint(x: 1000, y: 1000), to: [displayA, displayB]) == CGPoint(x: 1000, y: 899))
    }
}
