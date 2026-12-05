/// Decides when the iPhone must pair again with a Mac that refuses its key.
///
/// One refusal can have another cause, for example the Mac restarting its listener. Thus the iPhone asks the
/// user to pair again only after two refusals in a row, and it never deletes the pairing record by itself:
/// a new pairing replaces it.
public struct SessionRejectionPolicy: Sendable {
    private static let limit = 2

    private var counts: [String: Int] = [:]
    private var marked: Set<String> = []

    public init() {}

    /// Records a refusal. Returns true when the user must pair again.
    public mutating func rejected(macID: String) -> Bool {
        counts[macID, default: 0] += 1
        if counts[macID, default: 0] >= Self.limit { marked.insert(macID) }
        return marked.contains(macID)
    }

    /// Records an attempt that failed for another reason. The refusals before it are no longer in a row.
    public mutating func failed(macID: String) {
        counts[macID] = nil
    }

    /// Records a session that the Mac accepted.
    public mutating func connected(macID: String) {
        counts[macID] = nil
        marked.remove(macID)
    }

    /// Records a new pairing with the Mac.
    public mutating func paired(macID: String) {
        connected(macID: macID)
    }

    /// True when the user must pair again with the Mac.
    public func needsPairing(macID: String) -> Bool {
        marked.contains(macID)
    }
}
