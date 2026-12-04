/// A message between the iPhone and the Mac.
public enum RemoteMessage: ChannelMessage {
    public static var heartbeat: RemoteMessage? { .ping }

    /// The first message of a session. The Mac ignores all other messages until it receives this one.
    case hello(protocolVersion: Int, deviceName: String)
    /// A relative pointer movement in screen points. Positive `dy` moves down.
    case pointerDelta(dx: Double, dy: Double)
    /// A mouse click at the current pointer location.
    case click(MouseButton)
    /// A slide change.
    case slide(SlideDirection)
    /// A heartbeat. ``RemoteChannel`` sends and consumes it; it never reaches the app.
    case ping
}

/// A mouse button.
public enum MouseButton: String, Codable, Sendable {
    case left
}

/// A slide change direction.
public enum SlideDirection: String, Codable, Sendable {
    case next
    case previous
}
