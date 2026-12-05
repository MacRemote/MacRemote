import Foundation

/// A message between the iPhone and the Mac.
public enum RemoteMessage: ChannelMessage {
    public static var heartbeat: RemoteMessage? { .ping }

    /// iPhone to Mac: the first message of a session. The Mac ignores all other messages until it receives
    /// this one. `proof` (``RemoteService/helloProof(key:sessionSecret:)``) shows that the iPhone has the pairing
    /// key of `deviceID`, so that a paired iPhone cannot claim the ID of another one.
    case hello(protocolVersion: Int, deviceID: String, deviceName: String, proof: Data)
    /// Mac to iPhone: the iPhone now controls the Mac.
    case welcome(macName: String)
    /// Mac to iPhone: another iPhone controls the Mac. This iPhone waits on standby.
    case inUse(byDeviceName: String)
    /// Mac to iPhone: the Mac gave control to the iPhone with this name. This iPhone waits on standby.
    case released(toDeviceName: String)
    /// iPhone to Mac: the control mode of the session. A new session starts in presenter mode.
    case mode(RemoteMode)
    /// Mac to iPhone, right after ``welcome(macName:)``: where and how to send motion packets. The iPhone sends
    /// them over UDP to the Mac's address of this session, at `port`. `token` and `salt` make the
    /// ``MotionSession`` of this session.
    case motionSetup(port: UInt16, token: Data, salt: Data)
    /// Mac to iPhone: the first valid motion packet arrived over UDP.
    case motionReady
    /// Mac to iPhone: a valid motion packet arrived over Bluetooth after the Mac subscribed. Only then does the
    /// iPhone trust the Bluetooth link: any nearby device can subscribe.
    case bluetoothReady
    /// iPhone to Mac: a sealed motion packet (``MotionSession``) on the TLS session. Only a last resort, when no
    /// UDP packet reaches the Mac. In presenter mode it moves the overlay pointer, in Air Mouse mode the cursor.
    case motion(Data)
    /// iPhone to Mac: a command. The Mac answers with ``result(id:failure:)`` and the same `id`.
    case command(id: UInt32, RemoteCommand)
    /// iPhone to Mac: the presenter tool to show, or `nil` to hide it.
    case tool(PresenterTool?, locked: Bool)
    /// iPhone to Mac: changes the size level of a tool by `steps` (negative is smaller).
    case resize(PresenterTool, steps: Int)
    /// iPhone to Mac: presses (`down`) or releases a mouse button, for a drag in Air Mouse mode. No result.
    case button(MouseButton, down: Bool)
    /// iPhone to Mac: scrolls by `dy` points. Positive `dy` scrolls the content down. No result.
    case scroll(dy: Double)
    /// Mac to iPhone: the result of a command. `failure` is `nil` when the command ran.
    case result(id: UInt32, failure: String?)
    /// A heartbeat. ``RemoteChannel`` sends and consumes it; it never reaches the app.
    case ping
}

/// The control mode of a session.
public enum RemoteMode: String, Codable, Sendable {
    case presenter
    case airMouse
}

/// A command that the Mac confirms.
public enum RemoteCommand: Codable, Equatable, Sendable {
    /// A slide change.
    case slide(SlideDirection)
    /// Makes the slides black, or shows them again.
    case blackScreen
    /// A mouse click at the current pointer location.
    case click(MouseButton)
    /// A double click with the left button at the current pointer location.
    case doubleClick
    /// Moves the pointer to the center of the overlay display.
    case recenter

    /// Whether the Mac needs Accessibility access to run the command: it posts input events. Recenter in presenter
    /// mode only moves the overlay pointer.
    public func needsAccessibility(in mode: RemoteMode) -> Bool {
        if case .recenter = self { return mode == .airMouse }
        return true
    }
}

/// A presenter tool on the overlay.
public enum PresenterTool: String, Codable, Sendable, CaseIterable {
    case laser
    case spotlight
}

/// A mouse button.
public enum MouseButton: String, Codable, Sendable {
    case left
    case right
}

/// A slide change direction.
public enum SlideDirection: String, Codable, Sendable {
    case next
    case previous
}
