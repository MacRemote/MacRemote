/// Counts the pointer movement of each hold on the phone, so that each motion sample carries the total since the
/// hold started. Hold IDs count from 1 in each session: make a new value for each session.
public struct MotionTotals: Sendable {
    private var hold: UInt32 = 0
    private var seq: UInt32 = 0
    private var x = 0.0
    private var y = 0.0

    public init() {}

    /// Starts a new hold with new totals.
    public mutating func beginHold() {
        hold &+= 1
        seq = 0
        x = 0
        y = 0
    }

    /// Adds one movement and returns the sample to send.
    public mutating func add(_ delta: PointerDelta) -> MotionSample {
        seq &+= 1
        x += delta.dx
        y += delta.dy
        return MotionSample(hold: hold, seq: seq, x: x, y: y)
    }
}
