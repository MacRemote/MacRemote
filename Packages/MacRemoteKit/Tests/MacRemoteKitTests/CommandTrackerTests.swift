import Testing

@testable import MacRemoteKit

struct CommandTrackerTests {
    private let start = ContinuousClock.now

    @Test func resultInTimeSucceeds() {
        var tracker = CommandTracker()
        let id = tracker.issue(at: start)
        let outcome = tracker.resolve(id: id, failure: nil, at: start + .milliseconds(40))
        #expect(outcome == .succeeded(roundTrip: .milliseconds(40)))
    }

    @Test func failureReasonPassesThrough() {
        var tracker = CommandTracker()
        let id = tracker.issue(at: start)
        let outcome = tracker.resolve(id: id, failure: "Accessibility access is off on the Mac.", at: start)
        #expect(outcome == .failed("Accessibility access is off on the Mac."))
    }

    @Test func expireAfterTimeoutFailsOnce() {
        var tracker = CommandTracker()
        _ = tracker.issue(at: start)
        let early = tracker.expire(at: start + .milliseconds(900))
        let late = tracker.expire(at: start + .milliseconds(1001))
        let again = tracker.expire(at: start + .seconds(2))
        #expect(early.isEmpty)
        #expect(late == [.failed("The Mac did not answer.")])
        #expect(again.isEmpty)
    }

    /// A result after the timeout fails, also before the next expire check runs.
    @Test func resultAfterTheTimeoutFails() {
        var tracker = CommandTracker()
        let id = tracker.issue(at: start)
        let outcome = tracker.resolve(id: id, failure: nil, at: start + .milliseconds(1100))
        #expect(outcome == .failed("The Mac did not answer."))
        #expect(tracker.expire(at: start + .seconds(2)).isEmpty)
    }

    /// Commands in flight when the connection drops fail at once, so the user feels it.
    @Test func connectionLossFailsCommandsInFlight() {
        var tracker = CommandTracker()
        _ = tracker.issue(at: start)
        _ = tracker.issue(at: start)
        #expect(tracker.failAll() == [.failed(CommandTracker.connectionLost), .failed(CommandTracker.connectionLost)])
        #expect(tracker.failAll().isEmpty)
        #expect(tracker.expire(at: start + .seconds(2)).isEmpty)
    }

    /// When another iPhone takes control, the connection stays: the reason says that.
    @Test func controlLossGivesItsOwnReason() {
        var tracker = CommandTracker()
        _ = tracker.issue(at: start)
        #expect(
            tracker.failAll(reason: CommandTracker.controlLost) == [.failed("Another iPhone now controls the Mac.")])
    }

    @Test func lateResultAfterExpireIsIgnored() {
        var tracker = CommandTracker()
        let id = tracker.issue(at: start)
        _ = tracker.expire(at: start + .seconds(2))
        let outcome = tracker.resolve(id: id, failure: nil, at: start + .seconds(2))
        #expect(outcome == nil)
    }

    @Test func unknownIDIsIgnored() {
        var tracker = CommandTracker()
        let outcome = tracker.resolve(id: 99, failure: nil, at: start)
        #expect(outcome == nil)
    }

    @Test func secondResultIsIgnored() {
        var tracker = CommandTracker()
        let id = tracker.issue(at: start)
        _ = tracker.resolve(id: id, failure: nil, at: start)
        let outcome = tracker.resolve(id: id, failure: nil, at: start)
        #expect(outcome == nil)
    }

    @Test func idsIncreaseAndSkipZero() {
        var tracker = CommandTracker(nextID: UInt32.max)
        let first = tracker.issue(at: start)
        let second = tracker.issue(at: start)
        let third = tracker.issue(at: start)
        #expect(first == UInt32.max)
        #expect(second == 1)
        #expect(third == 2)
    }
}
