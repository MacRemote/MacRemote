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
