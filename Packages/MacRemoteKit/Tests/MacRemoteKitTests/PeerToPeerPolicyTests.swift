import Testing

@testable import MacRemoteKit

struct PeerToPeerPolicyTests {
    @Test func noSessionUsesPeerToPeer() {
        #expect(PeerToPeerPolicy.listenerUsesPeerToPeer(settingOn: true, activeSessionIsPeerToPeer: nil))
    }

    @Test func infrastructureSessionDropsPeerToPeer() {
        #expect(!PeerToPeerPolicy.listenerUsesPeerToPeer(settingOn: true, activeSessionIsPeerToPeer: false))
    }

    /// On Wi-Fi that isolates clients, the session runs over peer-to-peer. The listeners must keep it.
    @Test func peerToPeerSessionKeepsPeerToPeer() {
        #expect(PeerToPeerPolicy.listenerUsesPeerToPeer(settingOn: true, activeSessionIsPeerToPeer: true))
    }

    @Test func settingOffNeverUsesPeerToPeer() {
        for active in [nil, false, true] as [Bool?] {
            #expect(!PeerToPeerPolicy.listenerUsesPeerToPeer(settingOn: false, activeSessionIsPeerToPeer: active))
        }
        #expect(!PeerToPeerPolicy.attemptUsesPeerToPeer(settingOn: false, attempt: 1))
    }

    @Test func attemptsAlternate() {
        let attempts = (0..<4).map { PeerToPeerPolicy.attemptUsesPeerToPeer(settingOn: true, attempt: $0) }
        #expect(attempts == [false, true, false, true])
    }

    @Test func infrastructureAttemptIsShort() {
        #expect(PeerToPeerPolicy.attemptTimeout(settingOn: true, attempt: 0) == .seconds(3))
        #expect(PeerToPeerPolicy.attemptTimeout(settingOn: true, attempt: 1) == .seconds(10))
        #expect(PeerToPeerPolicy.attemptTimeout(settingOn: false, attempt: 0) == .seconds(10))
    }
}
