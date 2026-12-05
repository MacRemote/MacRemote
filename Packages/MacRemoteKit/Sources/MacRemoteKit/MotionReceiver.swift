/// Turns the motion samples of a session into pointer movements on the Mac.
///
/// It keeps the last applied total of the current hold, and moves the pointer by the difference to a newer
/// sample. Thus a lost sample costs nothing, and a late, old or duplicate sample (for example the copy from a
/// second link) does nothing. Make a new value for each session.
public struct MotionReceiver: Sendable {
    private var hold: UInt32 = 0
    private var seq: UInt32 = 0
    private var x = 0.0
    private var y = 0.0

    public init() {}

    /// Returns the movement to apply, or `nil` when the sample is not newer than the last applied one.
    public mutating func receive(_ sample: MotionSample) -> PointerDelta? {
        guard sample.hold >= hold else { return nil }
        if sample.hold > hold {
            hold = sample.hold
            seq = 0
            x = 0
            y = 0
        }
        guard sample.seq > seq else { return nil }
        let delta = PointerDelta(dx: sample.x - x, dy: sample.y - y)
        seq = sample.seq
        x = sample.x
        y = sample.y
        return delta
    }
}
