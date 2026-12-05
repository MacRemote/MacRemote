import Foundation

/// The "Peer-to-peer Wi-Fi" setting of the Mac. Off: the Mac never uses peer-to-peer Wi-Fi.
enum PeerToPeerSetting {
    static let key = "peerToPeer"

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
