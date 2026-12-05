/// Decides when a device uses peer-to-peer Wi-Fi (AWDL).
///
/// Peer-to-peer Wi-Fi lets two devices connect when the Wi-Fi network isolates its clients. But while a device
/// browses, advertises or connects with peer-to-peer, the Wi-Fi radio leaves the network channel for short
/// times, and messages stall. Thus the devices use peer-to-peer only when they must.
public enum PeerToPeerPolicy {
    /// The timeout of an attempt that does not use peer-to-peer, while the setting is on. After it, the next
    /// attempt uses peer-to-peer.
    public static let infrastructureAttemptTimeout: Duration = .seconds(3)
    /// The timeout of all other attempts.
    public static let attemptTimeout: Duration = .seconds(10)
    /// The title of the setting on both devices.
    public static let settingTitle = "Peer-to-peer Wi-Fi"
    /// The help text of the setting on both devices.
    public static let settingHelp =
        "Turn off if your Wi-Fi lets devices reach each other. This can make the pointer smoother."

    /// Tells if the Mac's listeners use peer-to-peer.
    ///
    /// - Parameters:
    ///   - settingOn: The value of the "Peer-to-peer Wi-Fi" setting.
    ///   - activeSessionIsPeerToPeer: Whether the active session uses peer-to-peer, or `nil` when no session
    ///     is active.
    public static func listenerUsesPeerToPeer(settingOn: Bool, activeSessionIsPeerToPeer: Bool?) -> Bool {
        // A session over peer-to-peer keeps it: its motion listener needs peer-to-peer too.
        settingOn && (activeSessionIsPeerToPeer ?? true)
    }

    /// Tells if session attempt number `attempt` (from 0) uses peer-to-peer. With the setting on, the attempts
    /// alternate: first without peer-to-peer, then with it.
    public static func attemptUsesPeerToPeer(settingOn: Bool, attempt: Int) -> Bool {
        settingOn && !attempt.isMultiple(of: 2)
    }

    /// The timeout of session attempt number `attempt` (from 0).
    public static func attemptTimeout(settingOn: Bool, attempt: Int) -> Duration {
        settingOn && attempt.isMultiple(of: 2) ? infrastructureAttemptTimeout : attemptTimeout
    }
}
