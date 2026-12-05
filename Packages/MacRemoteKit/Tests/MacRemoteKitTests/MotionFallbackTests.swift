import Testing

@testable import MacRemoteKit

struct MotionFallbackTests {
    @Test func noFallbackBeforeTwoSeconds() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        #expect(!fallback.usesFallback(at: 1.9))
    }

    /// No UDP packet reached the Mac within 2 s of the first hold: motion goes over the TLS session.
    @Test func fallsBackAfterTwoSeconds() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        #expect(fallback.usesFallback(at: 2.0))
    }

    @Test func readyNeverFallsBack() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        fallback.ready()
        #expect(!fallback.usesFallback(at: 10))
        var late = MotionFallback()
        late.holdStarted(at: 0)
        #expect(late.usesFallback(at: 3))
        late.ready()
        #expect(!late.usesFallback(at: 4))
    }

    @Test func onlyFirstHoldStartsTheClock() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        fallback.holdStarted(at: 1.5)
        #expect(fallback.usesFallback(at: 2.1))
    }

    @Test func noHoldNoFallback() {
        #expect(!MotionFallback().usesFallback(at: 100))
    }
}
