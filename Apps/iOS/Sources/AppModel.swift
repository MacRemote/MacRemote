import Foundation
import MacRemoteKit
import Observation
import UIKit

/// Drives the iPhone app: the screens, pairing, the session, auto-connect and reconnection.
@MainActor @Observable final class AppModel {
    enum Screen: Equatable {
        /// Why the app needs the local network. Only on first launch.
        case intro
        case nearby
        case pairing(macID: String, macName: String)
        /// The control screen. It stays while the app reconnects.
        case session
    }

    /// On the Nearby Macs screen, the app stops trying a Mac that it cannot reach after this many attempts (about
    /// 30 s). On the session screen it keeps trying until the user cancels.
    private static let maxNearbyAttempts = 8

    private enum Key {
        static let hasSeenIntro = "hasSeenIntro"
        static let lastMacID = "lastMacID"
    }

    private(set) var screen: Screen
    private(set) var paired: [PairingRecord]
    /// A message for the Nearby Macs screen, for example after the Mac removed the pairing.
    private(set) var notice: String?
    /// True while the session dropped and the app tries to connect again.
    private(set) var isReconnecting = false
    /// The Mac that the user wants a session with. `nil` means no session.
    private(set) var targetMacID: String?
    /// The control mode of the session screen.
    private(set) var mode: RemoteMode = .presenter
    /// The time of the first slide command of the session, or `nil`. It stays during a reconnect and a mode change.
    private(set) var sessionStart: Date?

    /// True while the session screen shows.
    var isSessionScreen: Bool {
        if case .session = screen { return true }
        return false
    }

    let browser = MacBrowser()
    let client = RemoteClient()
    let pairing = PairingClient()
    let deviceID: String

    private let store: any PairingStore
    private let defaults: UserDefaults
    private var reconnect = ReconnectPolicy()
    private var rejections = SessionRejectionPolicy()
    private var retryTask: Task<Void, Never>?
    /// The number of the next session attempt in the current run of failures, from 0. It decides whether the
    /// attempt uses peer-to-peer Wi-Fi.
    private var attempt = 0
    /// True after the current connection reached the Mac.
    private var reachedMac = false
    private var isActive = true
    /// False after the user disconnects, until the user picks a Mac again.
    private var autoConnect = true

    init(store: any PairingStore = KeychainPairingStore(), defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        deviceID = DeviceIdentity.id(in: defaults)
        paired = store.all()
        screen = defaults.bool(forKey: Key.hasSeenIntro) ? .nearby : .intro
        browser.onChange = { [weak self] in self?.browserChanged() }
        client.onStatusChange = { [weak self] status in self?.clientChanged(status) }
        pairing.onPaired = { [weak self] record in self?.didPair(record) ?? false }
        if screen == .nearby { startBrowse() }
    }

    // MARK: Actions

    func finishIntro() {
        defaults.set(true, forKey: Key.hasSeenIntro)
        screen = .nearby
        startBrowse()
    }

    func isPaired(_ mac: NearbyMac) -> Bool {
        paired.contains { $0.id == mac.id }
    }

    /// The user picked a Mac on the Nearby Macs screen.
    func choose(_ mac: NearbyMac) {
        notice = nil
        autoConnect = true
        if isPaired(mac), !rejections.needsPairing(macID: mac.id) {
            startSession(macID: mac.id)
        } else {
            screen = .pairing(macID: mac.id, macName: mac.name)
            startPairingIfReady()
        }
    }

    func retryPairing() {
        startPairingIfReady()
    }

    func cancelPairing() {
        pairing.cancel()
        screen = .nearby
    }

    /// Starts the session timer at the first slide command.
    func slideSent() {
        if sessionStart == nil { sessionStart = Date() }
    }

    /// Changes the control mode and tells the Mac.
    func setMode(_ mode: RemoteMode) {
        self.mode = mode
        if client.isConnected { client.send(.mode(mode)) }
    }

    /// Ends the session. The app does not connect again by itself until the user picks a Mac.
    func disconnect() {
        autoConnect = false
        stopSession()
        client.disconnect()
        screen = .nearby
        startBrowse()
    }

    func forget(macID: String) {
        store.remove(id: macID)
        paired = store.all()
        if targetMacID == macID { disconnect() }
    }

    /// The user changed the peer-to-peer setting. A new value applies to the browse now, and to the next
    /// session attempt.
    func peerToPeerChanged() {
        if browser.isRunning { startBrowse() }
    }

    func scenePhaseChanged(isActive: Bool) {
        self.isActive = isActive
        if !isActive {
            // No retries in the background.
            retryTask?.cancel()
            retryTask = nil
        } else if targetMacID != nil, !isSessionOpen {
            reconnect.reset()
            attempt = 0
            attemptSession()
        } else {
            // Browse results that arrived while the app was not active can start the auto-connect now.
            browserChanged()
        }
    }

    // MARK: Session

    private func startSession(macID: String) {
        targetMacID = macID
        defaults.set(macID, forKey: Key.lastMacID)
        reconnect.reset()
        attempt = 0
        attemptSession()
    }

    private func stopSession() {
        targetMacID = nil
        mode = .presenter
        sessionStart = nil
        isReconnecting = false
        retryTask?.cancel()
        retryTask = nil
    }

    private func attemptSession() {
        retryTask?.cancel()
        retryTask = nil
        // If the Mac is not visible now, the browser starts the attempt when it appears.
        guard let macID = targetMacID, let record = store.record(id: macID),
            let endpoint = browser.mac(id: macID)?.sessionEndpoint
        else { return }
        let settingOn = peerToPeerOn
        reachedMac = false
        client.connect(
            to: endpoint, macID: macID, deviceID: deviceID, key: record.key,
            peerToPeer: PeerToPeerPolicy.attemptUsesPeerToPeer(settingOn: settingOn, attempt: attempt),
            timeout: PeerToPeerPolicy.attemptTimeout(settingOn: settingOn, attempt: attempt))
    }

    private var peerToPeerOn: Bool {
        defaults.object(forKey: SettingsKey.peerToPeer) as? Bool ?? true
    }

    private func startBrowse() {
        browser.start(peerToPeer: peerToPeerOn)
    }

    private func scheduleRetry() {
        guard isActive, let macID = targetMacID else { return }
        if screen == .nearby, reconnect.attempts >= Self.maxNearbyAttempts {
            giveUp(macID: macID)
            return
        }
        let delay = reconnect.nextDelay()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.attemptSession()
        }
    }

    /// Stops the attempts to a Mac that the iPhone cannot reach. The app does not connect again by itself until the
    /// user picks a Mac.
    private func giveUp(macID: String) {
        let name = paired.first { $0.id == macID }?.name ?? "the Mac"
        autoConnect = false
        stopSession()
        client.disconnect()
        notice = "Cannot reach \(name). Make sure that MacRemote is open on the Mac, then choose it again."
    }

    private func clientChanged(_ status: RemoteClient.Status) {
        switch status {
        case .connected, .inUse:
            // A peer-to-peer browse keeps AWDL on, and AWDL holds the Wi-Fi traffic of the session for about
            // 100 ms twice a second. A retry uses the endpoint that the browser found last.
            browser.stop()
            reachedMac = true
            attempt = 0
            if let macID = client.macID { rejections.connected(macID: macID) }
            // The Mac starts each session in presenter mode.
            if client.isConnected, mode != .presenter { client.send(.mode(mode)) }
            screen = .session
            isReconnecting = false
            notice = nil
            reconnect.reset()
            pairing.cancel()
        case .keyRejected:
            startBrowse()
            // Keep the record: one refusal can have another cause, and a new pairing replaces the record.
            guard let macID = client.macID, rejections.rejected(macID: macID) else {
                if screen == .session { isReconnecting = true }
                scheduleRetry()
                return
            }
            stopSession()
            screen = .nearby
            notice = "This Mac does not accept this iPhone. Choose the Mac to pair again."
        case .failed(let reason):
            startBrowse()
            // Refusals count only in a row: a failure between them, for example a reset from a listener restart,
            // starts the count again.
            if let macID = client.macID { rejections.failed(macID: macID) }
            guard targetMacID != nil else { return }
            // A session that reached the Mac and then dropped starts again without peer-to-peer. An attempt
            // without peer-to-peer that did not reach the Mac is followed at once by an attempt with it.
            if reachedMac {
                attempt = 0
            } else {
                let triesPeerToPeerNext =
                    isActive && !PeerToPeerPolicy.attemptUsesPeerToPeer(settingOn: peerToPeerOn, attempt: attempt)
                    && PeerToPeerPolicy.attemptUsesPeerToPeer(settingOn: peerToPeerOn, attempt: attempt + 1)
                attempt += 1
                if triesPeerToPeerNext {
                    attemptSession()
                    return
                }
            }
            if screen == .session {
                isReconnecting = true
            } else if case .pairing = screen {
                // The pairing screen shows its own state.
            } else {
                notice = reason
            }
            scheduleRetry()
        case .idle, .connecting:
            break
        }
    }

    /// True while a session connection is open or opening, also on standby. A new attempt would replace it.
    private var isSessionOpen: Bool {
        switch client.status {
        case .connecting, .connected, .inUse: true
        case .idle, .failed, .keyRejected: false
        }
    }

    // MARK: Pairing

    private func startPairingIfReady() {
        guard case .pairing(let macID, _) = screen else { return }
        if let endpoint = browser.mac(id: macID)?.pairingEndpoint {
            pairing.start(
                endpoint: endpoint, macID: macID, deviceID: deviceID, deviceName: UIDevice.current.name,
                peerToPeer: peerToPeerOn)
        } else {
            pairing.wait()
        }
    }

    /// Stores a new pairing and starts its session. Returns `false` when the Keychain cannot store it.
    private func didPair(_ record: PairingRecord) -> Bool {
        do {
            try store.save(record)
        } catch {
            return false
        }
        rejections.paired(macID: record.id)
        paired = store.all()
        startSession(macID: record.id)
        return true
    }

    // MARK: Discovery

    private func browserChanged() {
        if case .pairing = screen, pairing.state == .waitingForMac {
            startPairingIfReady()
        }
        // No session attempts in the background: `scenePhaseChanged` tries again when the app is active.
        guard isActive else { return }
        let isBusy = isSessionOpen || retryTask != nil
        if let targetMacID {
            // The target Mac came back: try now instead of waiting for the next retry.
            if !isBusy, browser.mac(id: targetMacID)?.sessionEndpoint != nil, client.status != .idle || isReconnecting {
                attemptSession()
            }
        } else if autoConnect, screen == .nearby, !isBusy {
            let nearbyPaired = browser.macs.filter {
                isPaired($0) && $0.sessionEndpoint != nil && !rejections.needsPairing(macID: $0.id)
            }
            let last = defaults.string(forKey: Key.lastMacID)
            if let mac = nearbyPaired.first(where: { $0.id == last }) ?? nearbyPaired.first {
                startSession(macID: mac.id)
            }
        }
    }
}
