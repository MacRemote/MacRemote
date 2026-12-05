import Testing

@testable import MacRemoteKit

struct MotionFallbackTests {
    @Test func noFallbackBeforeTwoSeconds() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        #expect(!fallback.usesFallback(at: 1.9, bluetoothReady: false))
    }

    /// No UDP packet reached the Mac within 2 s of the first hold: motion goes over the TLS session.
    @Test func fallsBackAfterTwoSeconds() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        #expect(fallback.usesFallback(at: 2.0, bluetoothReady: false))
    }

    @Test func readyNeverFallsBack() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        fallback.ready()
        #expect(!fallback.usesFallback(at: 10, bluetoothReady: false))
        var late = MotionFallback()
        late.holdStarted(at: 0)
        #expect(late.usesFallback(at: 3, bluetoothReady: false))
        late.ready()
        #expect(!late.usesFallback(at: 4, bluetoothReady: false))
    }

    @Test func onlyFirstHoldStartsTheClock() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        fallback.holdStarted(at: 1.5)
        #expect(fallback.usesFallback(at: 2.1, bluetoothReady: false))
    }

    @Test func noHoldNoFallback() {
        #expect(!MotionFallback().usesFallback(at: 100, bluetoothReady: false))
    }

    /// A subscribed Bluetooth link carries motion: no fallback over TLS.
    @Test func bluetoothReadyNeverFallsBack() {
        var fallback = MotionFallback()
        fallback.holdStarted(at: 0)
        #expect(!fallback.usesFallback(at: 3, bluetoothReady: true))
        #expect(fallback.usesFallback(at: 3, bluetoothReady: false))
    }
}
