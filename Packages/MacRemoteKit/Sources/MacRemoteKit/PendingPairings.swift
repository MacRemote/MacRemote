import Foundation

/// The pairings that the user allowed on the Mac, before they are stored.
///
/// The Mac accepts the key of an allowed pairing at once, but stores it only when the iPhone confirms it or opens a
/// session with it (``keep(id:)``). Thus a lost confirmation does not break the pairing, and an iPhone that could
/// not store the key leaves nothing on the Mac after ``lifetime``.
public struct PendingPairings: Sendable {
    /// The time that the Mac accepts an allowed key without a confirmation or a session.
    public static let lifetime: TimeInterval = 60

    private var entries: [String: (record: PairingRecord, allowedAt: TimeInterval)] = [:]

    public init() {}

    /// The records to accept now, in addition to the stored ones.
    public var records: [PairingRecord] {
        entries.values.map(\.record).sorted { $0.id < $1.id }
    }

    public mutating func allowed(_ record: PairingRecord, at time: TimeInterval) {
        entries[record.id] = (record, time)
    }

    /// The iPhone confirmed the pairing or opened a session with it. Returns the record to store, or `nil` when the
    /// pairing is not pending.
    public mutating func keep(id: String) -> PairingRecord? {
        entries.removeValue(forKey: id)?.record
    }

    /// Removes the pairings that are older than ``lifetime``. Returns their IDs.
    public mutating func removeExpired(at time: TimeInterval) -> [String] {
        let expired = entries.filter { time - $0.value.allowedAt > Self.lifetime }.keys.sorted()
        for id in expired { entries[id] = nil }
        return expired
    }
}
