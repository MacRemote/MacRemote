import Testing

@testable import MacRemoteKit

struct ConnectionGateTests {
    private let start = ContinuousClock.now
    private let version = MacRemoteKit.protocolVersion

    @Test func firstHelloPromotes() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        #expect(gate.receivedHello(from: 1, protocolVersion: version) == .promote)
        #expect(gate.active == 1)
    }

    @Test func secondHelloWhileActiveIsRejected() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        gate.opened(2, at: start)
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.receivedHello(from: 2, protocolVersion: version) == .reject)
        #expect(gate.active == 1)
    }

    @Test func wrongProtocolVersionIsRejected() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        #expect(gate.receivedHello(from: 1, protocolVersion: version + 1) == .reject)
        #expect(gate.active == nil)
    }

    @Test func onlyActiveConnectionSendsInput() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        gate.opened(2, at: start)
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        #expect(gate.accepts(messageFrom: 1))
        #expect(!gate.accepts(messageFrom: 2))
    }

    @Test func pendingConnectionDoesNotBlockTheRealPhone() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)  // silent connection, never sends hello
        gate.opened(2, at: start)
        #expect(gate.receivedHello(from: 2, protocolVersion: version) == .promote)
    }

    @Test func closingActiveFreesTheSlot() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        _ = gate.receivedHello(from: 1, protocolVersion: version)
        _ = gate.closed(1)
        gate.opened(2, at: start)
        #expect(gate.receivedHello(from: 2, protocolVersion: version) == .promote)
    }

    @Test func pendingExpiresAfterDeadline() {
        var gate = ConnectionGate<Int>()
        gate.opened(1, at: start)
        #expect(gate.expired(at: start + .seconds(4)).isEmpty)
        #expect(gate.expired(at: start + .seconds(6)) == [1])
    }

    @Test func fiveFailedAttemptsRotateThePasscode() {
        var gate = ConnectionGate<Int>()
        for id in 1...4 {
            gate.opened(id, at: start)
            #expect(gate.closed(id) == false)
        }
        gate.opened(5, at: start)
        #expect(gate.closed(5) == true)
        gate.opened(6, at: start)
        #expect(gate.closed(6) == false)
    }

    @Test func closingTheActiveConnectionIsNotAFailedAttempt() {
        var gate = ConnectionGate<Int>()
        for id in 1...5 {
            gate.opened(id, at: start)
            _ = gate.receivedHello(from: id, protocolVersion: version)
            #expect(gate.closed(id) == false)
        }
    }
}
