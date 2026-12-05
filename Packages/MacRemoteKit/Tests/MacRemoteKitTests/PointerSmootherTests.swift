import CoreGraphics
import Testing

@testable import MacRemoteKit

struct PointerSmootherTests {
    private let plain = PointerSmoother.Settings(filters: false)

    @Test func noGapFollowsTarget() {
        var smoother = PointerSmoother(settings: plain)
        for i in 0..<20 {
            let t = Double(i) * 0.01
            let target = CGPoint(x: Double(i) * 5, y: 0)
            smoother.setTarget(target, at: t)
            #expect(smoother.position(at: t) == target)
        }
    }

    /// A message more than 30 ms after the last one: the pointer glides to it over 50 ms.
    @Test func gapGlides() {
        var smoother = PointerSmoother(settings: plain)
        smoother.setTarget(.zero, at: 0)
        smoother.setTarget(CGPoint(x: 100, y: 0), at: 0.1)
        #expect(abs(smoother.position(at: 0.125).x - 50) < 0.5)
        #expect(smoother.position(at: 0.15).x == 100)
    }

    @Test func newTargetDuringGlideMovesTheEnd() {
        var smoother = PointerSmoother(settings: plain)
        smoother.setTarget(.zero, at: 0)
        smoother.setTarget(CGPoint(x: 100, y: 0), at: 0.1)
        smoother.setTarget(CGPoint(x: 200, y: 0), at: 0.11)
        #expect(smoother.position(at: 0.15).x == 200)
    }

    /// Before a click, the cursor goes to the target at once.
    @Test func snapEndsGlide() {
        var smoother = PointerSmoother(settings: plain)
        smoother.setTarget(.zero, at: 0)
        smoother.setTarget(CGPoint(x: 100, y: 0), at: 0.1)
        smoother.snap(to: CGPoint(x: 300, y: 0), at: 0.12)
        #expect(smoother.position(at: 0.12) == CGPoint(x: 300, y: 0))
        #expect(smoother.position(at: 0.13) == CGPoint(x: 300, y: 0))
    }

    @Test func filtersOnSmoothsTremor() {
        var smoother = PointerSmoother(settings: PointerSmoother.Settings(filters: true))
        var xs: [Double] = []
        for i in 0..<100 {
            let t = Double(i) * 0.01
            smoother.setTarget(CGPoint(x: 500 + (i.isMultiple(of: 2) ? 1 : -1), y: 500), at: t)
            xs.append(smoother.position(at: t).x)
        }
        let tail = xs.suffix(30)
        #expect(tail.max()! - tail.min()! < 0.5)
    }
}
