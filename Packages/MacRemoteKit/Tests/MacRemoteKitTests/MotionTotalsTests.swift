import Testing

@testable import MacRemoteKit

struct MotionTotalsTests {
    @Test func totalsCount() {
        var totals = MotionTotals()
        totals.beginHold()
        _ = totals.add(PointerDelta(dx: 1, dy: 2))
        #expect(totals.add(PointerDelta(dx: 3, dy: -1)) == MotionSample(hold: 1, seq: 2, x: 4, y: 1))
        totals.beginHold()
        #expect(totals.add(PointerDelta(dx: 5, dy: 5)) == MotionSample(hold: 2, seq: 1, x: 5, y: 5))
    }
}
