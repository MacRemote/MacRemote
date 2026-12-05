import Foundation
import Testing

@testable import MacRemoteKit

struct OneEuroFilterTests {
    private let step = 1.0 / 120

    @Test func firstSampleIsExact() {
        var filter = OneEuroFilter()
        #expect(filter.filter(42, at: 0) == 42)
    }

    @Test func filterPassesConstant() {
        var filter = OneEuroFilter()
        var output = 0.0
        for i in 0..<100 { output = filter.filter(5, at: Double(i) * step) }
        #expect(abs(output - 5) < 1e-9)
    }

    /// Hand tremor: ±1 pt at 120 Hz. The output stays almost still.
    @Test func filterDampsSlowJitter() {
        var filter = OneEuroFilter()
        var outputs: [Double] = []
        for i in 0..<120 {
            outputs.append(filter.filter(100 + (i.isMultiple(of: 2) ? 1 : -1), at: Double(i) * step))
        }
        let tail = outputs.suffix(30)
        #expect(tail.max()! - tail.min()! < 0.5)
    }

    /// A fast move at 2000 pt/s for 0.2 s: the output lags by less than 25 ms of the movement (50 pt).
    @Test func filterFollowsFastMove() {
        var filter = OneEuroFilter()
        var output = 0.0
        var input = 0.0
        for i in 0..<24 {
            input = 2000 * Double(i) * step
            output = filter.filter(input, at: Double(i) * step)
        }
        #expect(input - output < 50)
    }

    @Test func resetStartsAgain() {
        var filter = OneEuroFilter()
        _ = filter.filter(0, at: 0)
        _ = filter.filter(1, at: 0.01)
        filter.reset()
        #expect(filter.filter(300, at: 0.02) == 300)
    }
}
