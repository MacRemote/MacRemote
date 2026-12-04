import Foundation

/// The rotation rate of the iPhone in radians per second, in the device frame.
public struct RotationRate: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }
}

/// A relative pointer movement in screen points. Positive `dy` moves down.
public struct PointerDelta: Equatable, Sendable {
    public var dx: Double
    public var dy: Double

    public init(dx: Double, dy: Double) {
        self.dx = dx
        self.dy = dy
    }
}

/// Changes iPhone rotation into pointer movement.
///
/// The user holds the iPhone with the screen up and the top toward the Mac.
/// Turning left or right (rotation about z) moves the pointer horizontally.
/// Tilting up or down (rotation about x) moves the pointer vertically. Roll (y) has no effect.
public struct MotionMapper: Sendable {
    /// The pointer speed, from 0 (slow) to 1 (fast).
    public var sensitivity: Double
    /// Rotation rates below this value, in radians per second, have no effect.
    public var deadZone: Double

    /// The sensitivity for a new mapper. Device tests showed that 0.5 is too slow.
    public static let defaultSensitivity = 0.6

    public init(sensitivity: Double = defaultSensitivity, deadZone: Double = 0.02) {
        self.sensitivity = sensitivity
        self.deadZone = deadZone
    }

    /// The longest sample interval that counts, in seconds. A longer gap (for example, after the app was
    /// in the background) must not make the pointer jump.
    public static let maxInterval: TimeInterval = 0.05

    /// The pointer movement in points for each radian of rotation.
    public var gain: Double { 600 + 2400 * sensitivity }

    /// Returns the pointer movement for one motion sample.
    public func delta(for rate: RotationRate, interval: TimeInterval) -> PointerDelta {
        let interval = min(interval, Self.maxInterval)
        return PointerDelta(
            dx: -filtered(rate.z) * gain * interval,
            dy: -filtered(rate.x) * gain * interval
        )
    }

    private func filtered(_ value: Double) -> Double {
        abs(value) < deadZone ? 0 : value
    }
}
