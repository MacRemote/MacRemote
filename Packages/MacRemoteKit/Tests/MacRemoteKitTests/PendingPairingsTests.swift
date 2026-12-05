import CryptoKit
import Foundation
import Testing

@testable import MacRemoteKit

struct PendingPairingsTests {
    private func record(_ id: String) -> PairingRecord {
        PairingRecord(
            id: id, name: "iPhone", key: SymmetricKey(size: .bits256), pairedAt: Date(timeIntervalSince1970: 0))
    }

    /// After Allow, the Mac accepts the new key before the iPhone confirms it, so that a lost confirmation does
    /// not stop the iPhone's first session.
    @Test func allowedKeyIsAcceptedBeforeTheConfirmation() {
        var pending = PendingPairings()
        pending.allowed(record("a"), at: 0)
        #expect(pending.records.map(\.id) == ["a"])
    }

    /// The confirmation or the first session makes the pairing permanent: the caller stores the returned record.
    @Test func confirmationOrSessionKeepsThePairing() {
        var pending = PendingPairings()
        pending.allowed(record("a"), at: 0)
        #expect(pending.keep(id: "a")?.id == "a")
        #expect(pending.keep(id: "a") == nil)
        #expect(pending.records.isEmpty)
    }

    /// An iPhone that never confirms and never connects leaves nothing on the Mac.
    @Test func unusedPairingExpires() {
        var pending = PendingPairings()
        pending.allowed(record("a"), at: 0)
        pending.allowed(record("b"), at: 30)
        #expect(pending.removeExpired(at: PendingPairings.lifetime - 1).isEmpty)
        #expect(pending.removeExpired(at: PendingPairings.lifetime + 1) == ["a"])
        #expect(pending.records.map(\.id) == ["b"])
    }
}
