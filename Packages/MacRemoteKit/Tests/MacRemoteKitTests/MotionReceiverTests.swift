import Testing

@testable import MacRemoteKit

private func sample(_ hold: UInt32, _ seq: UInt32, _ x: Double, _ y: Double) -> MotionSample {
    MotionSample(hold: hold, seq: seq, x: x, y: y)
}

struct MotionReceiverTests {
    @Test func receiverAppliesDifference() {
        var receiver = MotionReceiver()
        #expect(receiver.receive(sample(1, 1, 4, 1)) == PointerDelta(dx: 4, dy: 1))
        #expect(receiver.receive(sample(1, 2, 6, 3)) == PointerDelta(dx: 2, dy: 2))
    }

    @Test func lostPacketCostsNothing() {
        var receiver = MotionReceiver()
        _ = receiver.receive(sample(1, 1, 4, 1))
        #expect(receiver.receive(sample(1, 3, 9, 9)) == PointerDelta(dx: 5, dy: 8))
    }

    @Test func duplicateIsIgnored() {
        var receiver = MotionReceiver()
        _ = receiver.receive(sample(1, 1, 4, 1))
        #expect(receiver.receive(sample(1, 1, 4, 1)) == nil)
    }

    /// After a stall, packets can arrive out of order. The pointer ends at the newest total and never moves back.
    @Test func outOfOrderBurstEndsAtNewest() {
        var receiver = MotionReceiver()
        var applied = PointerDelta(dx: 0, dy: 0)
        for packet in [sample(1, 3, 9, 9), sample(1, 2, 6, 3), sample(1, 1, 4, 1)] {
            if let delta = receiver.receive(packet) {
                applied = PointerDelta(dx: applied.dx + delta.dx, dy: applied.dy + delta.dy)
            }
        }
        #expect(applied == PointerDelta(dx: 9, dy: 9))
    }

    @Test func newHoldStartsFromZero() {
        var receiver = MotionReceiver()
        _ = receiver.receive(sample(1, 1, 9, 9))
        #expect(receiver.receive(sample(2, 2, 3, 4)) == PointerDelta(dx: 3, dy: 4))
    }

    @Test func olderHoldIsIgnored() {
        var receiver = MotionReceiver()
        _ = receiver.receive(sample(2, 1, 1, 1))
        #expect(receiver.receive(sample(1, 5, 9, 9)) == nil)
    }

    @Test func newSessionStartsFresh() {
        var receiver = MotionReceiver()
        _ = receiver.receive(sample(3, 8, 9, 9))
        receiver = MotionReceiver()
        #expect(receiver.receive(sample(1, 1, 4, 1)) == PointerDelta(dx: 4, dy: 1))
    }
}
