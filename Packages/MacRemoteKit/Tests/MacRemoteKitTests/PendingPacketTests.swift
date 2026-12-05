import Foundation
import Testing

@testable import MacRemoteKit

struct PendingPacketTests {
    private let a = Data([1])
    private let b = Data([2])

    @Test func sentPacketIsNotKept() {
        var pending = PendingPacket()
        pending.send(a) { _ in true }
        var sent: [Data] = []
        pending.retry {
            sent.append($0)
            return true
        }
        #expect(sent.isEmpty)
    }

    /// The last packet of a hold must arrive: before, a full queue dropped it and the pointer stopped short when
    /// Bluetooth was the only link.
    @Test func refusedPacketGoesWhenTheQueueHasRoom() {
        var pending = PendingPacket()
        pending.send(a) { _ in false }
        var sent: [Data] = []
        pending.retry {
            sent.append($0)
            return true
        }
        pending.retry {
            sent.append($0)
            return true
        }
        #expect(sent == [a])
    }

    /// Each packet carries the totals of its hold, so only the newest refused packet matters.
    @Test func newerRefusedPacketReplacesTheKeptOne() {
        var pending = PendingPacket()
        pending.send(a) { _ in false }
        pending.send(b) { _ in false }
        var sent: [Data] = []
        pending.retry {
            sent.append($0)
            return true
        }
        #expect(sent == [b])
    }

    @Test func newerSentPacketDropsTheKeptOne() {
        var pending = PendingPacket()
        pending.send(a) { _ in false }
        pending.send(b) { _ in true }
        var sent: [Data] = []
        pending.retry {
            sent.append($0)
            return true
        }
        #expect(sent.isEmpty)
    }

    @Test func refusedRetryKeepsThePacket() {
        var pending = PendingPacket()
        pending.send(a) { _ in false }
        pending.retry { _ in false }
        var sent: [Data] = []
        pending.retry {
            sent.append($0)
            return true
        }
        #expect(sent == [a])
    }

    @Test func clearDropsTheKeptPacket() {
        var pending = PendingPacket()
        pending.send(a) { _ in false }
        pending.clear()
        var sent: [Data] = []
        pending.retry {
            sent.append($0)
            return true
        }
        #expect(sent.isEmpty)
    }
}
