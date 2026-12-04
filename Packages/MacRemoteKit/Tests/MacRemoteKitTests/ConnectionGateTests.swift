import Testing

@testable import MacRemoteKit

struct ConnectionGateTests {
    private let start = ContinuousClock.now
    private let version = MacRemoteKit.protocolVersion

    private func gate(opened ids: [Int]) -> ConnectionGate<Int> {
        var gate = ConnectionGate<Int>()
        for id in ids { gate.opened(id, at: start) }
        return gate
    }

    @Test func firstHelloPromotes() {
        var gate = gate(opened: [1])
        #expect(gate.receivedHello(from: 1, protocolVersion: version) == .promote)
        #expect(gate.active == 1)
        #expect(gate.accepts(messageFrom: 1))
    }

    @Test func secondHelloGoesToStandby() {
        var gate = gate(opened: [1, 2])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.receivedHello(from: 2, protocolVersion: version) == .standby)
        #expect(gate.active == 1)
        #expect(gate.standby == [2])
        #expect(!gate.accepts(messageFrom: 2))
    }

    @Test func activeCloseGivesControlToOldestStandby() {
        var gate = gate(opened: [1, 2, 3])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.receivedHello(from: 3, protocolVersion: version)
        _ = gate.receivedHello(from: 2, protocolVersion: version)
        #expect(gate.standby == [3, 2])
        #expect(gate.closed(1) == 3)
        #expect(gate.active == 3)
        #expect(gate.standby == [2])
        #expect(gate.accepts(messageFrom: 3))
    }

    @Test func activeCloseWithoutStandbyLeavesNoController() {
        var gate = gate(opened: [1])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.closed(1) == nil)
        #expect(gate.active == nil)
    }

    @Test func switchSwapsActiveAndStandby() {
        var gate = gate(opened: [1, 2])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.receivedHello(from: 2, protocolVersion: version)
        #expect(gate.switchTo(2) == 1)
        #expect(gate.active == 2)
        #expect(gate.standby == [1])
        #expect(!gate.accepts(messageFrom: 1))
    }

    @Test func switchToUnknownChangesNothing() {
        var gate = gate(opened: [1, 2])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.switchTo(2) == nil)
        #expect(gate.switchTo(7) == nil)
        #expect(gate.active == 1)
    }

    @Test func standbyCloseRemovesIt() {
        var gate = gate(opened: [1, 2])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.receivedHello(from: 2, protocolVersion: version)
        #expect(gate.closed(2) == nil)
        #expect(gate.standby.isEmpty)
        #expect(gate.active == 1)
    }

    @Test func wrongProtocolVersionIsRejected() {
        var gate = gate(opened: [1])
        #expect(gate.receivedHello(from: 1, protocolVersion: version + 1) == .reject)
        #expect(gate.active == nil)
    }

    @Test func helloWithoutOpenIsRejected() {
        var gate = ConnectionGate<Int>()
        #expect(gate.receivedHello(from: 1, protocolVersion: version) == .reject)
    }

    @Test func repeatedHelloFromActivePromotes() {
        var gate = gate(opened: [1])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.receivedHello(from: 1, protocolVersion: version) == .promote)
    }

    @Test func repeatedHelloFromStandbyStaysStandby() {
        var gate = gate(opened: [1, 2])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.receivedHello(from: 2, protocolVersion: version)
        #expect(gate.receivedHello(from: 2, protocolVersion: version) == .standby)
        #expect(gate.standby == [2])
    }

    @Test func pendingConnectionExpires() {
        var gate = gate(opened: [1])
        #expect(gate.expired(at: start + .seconds(4)).isEmpty)
        #expect(gate.expired(at: start + .seconds(6)) == [1])
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.expired(at: start + .seconds(60)).isEmpty)
    }

    @Test func pendingCloseIsNotAController() {
        var gate = gate(opened: [1])
        #expect(gate.closed(1) == nil)
        #expect(gate.active == nil)
    }
}

struct ConnectionGateReplaceTests {
    private let start = ContinuousClock.now
    private let version = MacRemoteKit.protocolVersion

    @Test func helloReplacingActiveTakesControl() {
        var gate = ConnectionGate<Int>()
        for id in [1, 2, 3] { gate.opened(id, at: start) }
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.receivedHello(from: 2, protocolVersion: version)
        // Connection 3 is the same device as connection 1, after a network drop.
        #expect(gate.receivedHello(from: 3, protocolVersion: version, replacing: 1) == .promote)
        #expect(gate.active == 3)
        #expect(gate.standby == [2])
        // The old connection closes later. It must not change the controller.
        #expect(gate.closed(1) == nil)
        #expect(gate.active == 3)
    }

    @Test func helloReplacingStandbyKeepsItsPlace() {
        var gate = ConnectionGate<Int>()
        for id in [1, 2, 3, 4] { gate.opened(id, at: start) }
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.receivedHello(from: 2, protocolVersion: version)
        _ = gate.receivedHello(from: 3, protocolVersion: version)
        #expect(gate.receivedHello(from: 4, protocolVersion: version, replacing: 2) == .standby)
        #expect(gate.standby == [4, 3])
    }

    @Test func helloReplacingUnknownIsANormalHello() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        #expect(gate.receivedHello(from: 1, protocolVersion: version, replacing: 9) == .promote)
    }
}
