import Foundation
import MacRemoteKit
import Network
import Observation
import os

/// Advertises the session service and lets one paired iPhone control the Mac at a time.
///
/// Each paired iPhone connects with its own key. Other paired iPhones wait on standby, and the user can switch
/// control to one of them.
@MainActor @Observable final class RemoteServer {
    enum Status: Equatable {
        case starting
        case waiting
        case connected(deviceName: String)
        case failed(String)
    }

    /// A paired iPhone that is connected but waits for control.
    struct StandbyDevice: Equatable, Identifiable {
        let id: String
        let name: String
    }

    private static let maxDeviceNameLength = 64
    private static let sizeLevelsKey = "presenterSizeLevels"
    static let accessibilityOffReason = "Accessibility access is off on the Mac."

    let macID: String
    let macName: String
    private(set) var status: Status = .starting
    private(set) var pairedDevices: [PairingRecord] = []
    private(set) var standbyDevices: [StandbyDevice] = []
    /// The control mode of the active session.
    private(set) var mode: RemoteMode = .presenter
    /// The links that carried the last hold of the active session (``MotionLinkStatus``).
    private(set) var motionLinks: Set<MotionLinkStatus.Link> = []
    /// The presenter tool state of the active session. The overlay draws it.
    private(set) var presenterState = PresenterState(sizeLevels: RemoteServer.loadSizeLevels())

    private let injector: InputInjector
    /// Moves the cursor in Air Mouse mode once per display frame.
    private let cursor: CursorMover
    /// The overlay display and the slide target.
    let tracker: PresentationTracker
    private let store: any PairingStore
    private var listener: NWListener?
    /// Whether the current listener uses peer-to-peer Wi-Fi.
    private var listenerPeerToPeer = PeerToPeerSetting.isOn
    private let log = Logger(subsystem: "me.shengtuo.macremote", category: "network")
    private var gate = ConnectionGate<ObjectIdentifier>()
    private var channels: [ObjectIdentifier: RemoteChannel] = [:]
    /// The paired device ID and name of each connection, from its hello.
    private var devices: [ObjectIdentifier: (id: String, name: String)] = [:]
    /// Runs the commands of the controller one at a time.
    private let commands = SerialTaskQueue()
    private var expiryTask: Task<Void, Never>?
    private var motionLink: MotionLink?
    private var motionSession: MotionSession?
    private var motionReceiver = MotionReceiver()
    private var motionReadySent = false
    /// Whether the Mac confirmed the current Bluetooth subscription to the phone.
    private var bluetoothReadySent = false
    private var bluetoothCentral: BluetoothMotionCentral?
    private var linkStatus = MotionLinkStatus()
    /// Allowed pairings that the iPhone did not confirm yet. The listener accepts their keys too.
    private var pendingPairings = PendingPairings()

    init(
        injector: InputInjector, tracker: PresentationTracker, store: any PairingStore, macID: String,
        macName: String
    ) {
        self.injector = injector
        cursor = CursorMover(injector: injector)
        self.tracker = tracker
        defer {
            // The pointer stays on the overlay display: a new display starts with the pointer at its center.
            tracker.onDisplayChange = { [weak self] in
                guard let self, gate.active != nil else { return }
                presenterState.recenter(in: self.tracker.overlayFrame)
            }
        }
        self.store = store
        self.macID = macID
        self.macName = macName
    }

    func start() {
        guard loadPairedDevices() else { return }
        startListener()
        expiryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.closeExpiredConnections()
                self?.removeExpiredPairings()
            }
        }
    }

    /// The user allowed a pairing. The Mac accepts its key now, and stores it after the iPhone's confirmation or
    /// first session (``PendingPairings``).
    func allowPairing(_ record: PairingRecord) {
        pendingPairings.allowed(record, at: ProcessInfo.processInfo.systemUptime)
        restartListener()
    }

    /// Stores a confirmed pairing and accepts its key from now on. Returns `false` when the Keychain cannot store it:
    /// then the Mac no longer accepts the key.
    func addPairing(_ record: PairingRecord) -> Bool {
        _ = pendingPairings.keep(id: record.id)
        do {
            try store.save(record)
        } catch {
            restartListener()
            return false
        }
        reloadKeys()
        return true
    }

    /// The iPhone sent a wrong confirmation for an allowed pairing. The Mac no longer accepts its key.
    func refusePairing(deviceID: String) {
        guard pendingPairings.keep(id: deviceID) != nil else { return }
        restartListener()
    }

    /// Deletes a pairing and closes the connections of that device.
    func removePairing(deviceID: String) {
        store.remove(id: deviceID)
        for (id, device) in devices where device.id == deviceID {
            channels[id]?.cancel()
        }
        reloadKeys()
    }

    /// Gives control to a standby device.
    func switchTo(deviceID: String) {
        guard let id = devices.first(where: { $0.value.id == deviceID && gate.standby.contains($0.key) })?.key,
            let old = gate.switchTo(id)
        else { return }
        channels[old]?.send(.released(toDeviceName: devices[id]?.name ?? "another iPhone"))
        promoted(id)
    }

    /// Turns peer-to-peer Wi-Fi on or off for this Mac.
    func setPeerToPeer(_ on: Bool) {
        PeerToPeerSetting.isOn = on
        updateListenerPeerToPeer()
    }

    /// Runs `work` on the main actor, in the order of the calls.
    private nonisolated static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(work) }
    }

    /// Reads the paired devices. On a Keychain error the server keeps its current keys and reports the error,
    /// so a read failure does not lock out every paired iPhone.
    private func loadPairedDevices() -> Bool {
        do {
            pairedDevices = try store.loadAll()
            return true
        } catch {
            status = .failed("Cannot read the paired devices from the Keychain (error \(error.status)).")
            return false
        }
    }

    private func reloadKeys() {
        guard loadPairedDevices() else { return }
        // A new listener takes the new keys. Open connections stay.
        restartListener()
    }

    private func restartListener() {
        listener?.cancel()
        listener = nil
        startListener()
    }

    /// Restarts the listener when the peer-to-peer policy changes. While a session over the Wi-Fi network is
    /// active, the listener does not use peer-to-peer, so the radio stays on the network channel.
    private func updateListenerPeerToPeer() {
        let activeIsPeerToPeer = gate.active.flatMap { channels[$0]?.usesPeerToPeer }
        let wanted = PeerToPeerPolicy.listenerUsesPeerToPeer(
            settingOn: PeerToPeerSetting.isOn, activeSessionIsPeerToPeer: activeIsPeerToPeer)
        guard wanted != listenerPeerToPeer else { return }
        listenerPeerToPeer = wanted
        log.info(
            "Listener peer-to-peer: \(wanted), active session peer-to-peer: \(String(describing: activeIsPeerToPeer))")
        restartListener()
    }

    private func startListener() {
        let keys = Dictionary(
            (pairedDevices + pendingPairings.records).map { ($0.id, $0.key) },
            uniquingKeysWith: { _, pending in pending })
        do {
            let listener = try NWListener(
                using: RemoteService.serverParameters(keys: keys, peerToPeer: listenerPeerToPeer))
            listener.service = NWListener.Service(
                type: RemoteService.bonjourType, txtRecord: RemoteService.txtRecord(macID: macID))
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                Self.onMain {
                    guard let self, let listener, listener === self.listener else { return }
                    self.listenerChanged(state)
                }
            }
            listener.newConnectionHandler = { [weak self, weak listener] connection in
                Self.onMain {
                    // A connection from a replaced listener uses old keys. Close it.
                    guard let self, let listener, listener === self.listener else {
                        connection.cancel()
                        return
                    }
                    self.accept(connection)
                }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            if gate.active == nil { status = .waiting }
        case .failed(let error), .waiting(let error):
            status = .failed(error.localizedDescription)
        default:
            break
        }
    }

    private func accept(_ connection: NWConnection) {
        let channel = RemoteChannel(connection: connection)
        let id = ObjectIdentifier(channel)
        channels[id] = channel
        gate.opened(id, at: .now)
        channel.start(
            onState: { [weak self] state in
                Self.onMain { self?.channelChanged(id, to: state) }
            },
            onMessage: { [weak self] message in
                Self.onMain { self?.handle(message, from: id) }
            }
        )
    }

    private func channelChanged(_ id: ObjectIdentifier, to state: RemoteChannel.State) {
        switch state {
        case .failed, .rejected, .cancelled:
            guard channels.removeValue(forKey: id) != nil else { return }
            let wasActive = gate.active == id
            let next = gate.closed(id)
            devices.removeValue(forKey: id)
            if let next {
                promoted(next)
            } else if wasActive {
                // The session ended: the overlay tool must not stay on screen, no button stays down, and no
                // command of the session runs later.
                commands.cancelAll()
                presenterState.reset()
                injector.releaseAll()
                cursor.stop()
                tracker.stop()
                stopMotion()
                status = .waiting
                updateListenerPeerToPeer()
            }
            updateStandby()
        case .connecting, .ready:
            break
        }
    }

    private func handle(_ message: RemoteMessage, from id: ObjectIdentifier) {
        if case .hello(let version, let deviceID, let deviceName, let proof) = message {
            // The proof shows that the iPhone has the pairing key of `deviceID`: the TLS key alone only shows that
            // it has some paired key.
            let key = (pendingPairings.records + pairedDevices).first { $0.id == deviceID }?.key
            guard let key, let secret = channels[id]?.sessionSecret,
                RemoteService.isValidHelloProof(proof, key: key, sessionSecret: secret)
            else {
                channels[id]?.cancel()
                return
            }
            // The TLS key already proves that the device is paired. The ID must be a paired ID too.
            if let record = pendingPairings.keep(id: deviceID) {
                // The first session of a pairing whose confirmation did not arrive.
                _ = addPairing(record)
            }
            guard pairedDevices.contains(where: { $0.id == deviceID }) else {
                channels[id]?.cancel()
                return
            }
            // A connection keeps the device ID of its first hello.
            if let known = devices[id], known.id != deviceID {
                channels[id]?.cancel()
                return
            }
            devices[id] = (deviceID, String(deviceName.prefix(Self.maxDeviceNameLength)))
            // An older connection of the same device (for example before a network drop) gives its place to this one.
            let older = devices.first { $0.key != id && $0.value.id == deviceID }?.key
            let decision = gate.receivedHello(from: id, protocolVersion: version, replacing: older)
            if let older, decision != .reject {
                devices.removeValue(forKey: older)
                channels.removeValue(forKey: older)?.cancel()
            }
            switch decision {
            case .promote:
                promoted(id)
            case .standby:
                channels[id]?.send(.inUse(byDeviceName: activeName ?? "another iPhone"))
                updateStandby()
            case .reject:
                channels[id]?.cancel()
            }
            return
        }
        guard gate.accepts(messageFrom: id) else { return }
        switch message {
        case .hello, .ping, .welcome, .inUse, .released, .result:
            break
        case .button(let button, let down):
            // A release always applies, so that no button stays down after a mode change. The cursor goes to the
            // target first, so that the button acts where the phone points.
            if mode == .airMouse || !down {
                injector.setButton(button, down: down, at: cursor.snapToTarget())
            }
        case .scroll(let dy):
            if mode == .airMouse { injector.scroll(dy: dy) }
        case .mode(let mode):
            self.mode = mode
            switch mode {
            case .airMouse:
                // The overlay tool belongs to presenter mode.
                presenterState.reset()
            case .presenter:
                injector.releaseAll()
                cursor.stop()
            }
        case .motion(let packet):
            if let sample = motionSession?.open(packet) { receivedMotion(sample, via: .tcp, from: id) }
        case .motionSetup, .motionReady, .bluetoothReady:
            break
        case .command(let commandID, let command):
            // One at a time, in order: a slide key that waits for a browser is not overtaken by the next one.
            commands.enqueue { [weak self] in
                guard let self, self.gate.active == id else { return }
                let failure = await self.run(command)
                guard !Task.isCancelled else { return }
                self.channels[id]?.send(.result(id: commandID, failure: failure))
            }
        case .tool(let tool, let locked):
            presenterState.apply(tool: tool, locked: locked)
        case .resize(let tool, let steps):
            presenterState.resize(tool, steps: steps)
            saveSizeLevels()
        }
    }

    /// Runs a command. Returns the reason when it cannot run.
    private func run(_ command: RemoteCommand) async -> String? {
        if command.needsAccessibility(in: mode), !AccessibilityAccess.isGranted { return Self.accessibilityOffReason }
        switch command {
        case .slide(let direction):
            tracker.refresh()
            return await injector.pressSlideKey(direction, to: tracker.resolved)
        case .blackScreen:
            tracker.refresh()
            return await injector.pressBlackScreenKey(to: tracker.resolved)
        case .click(let button):
            injector.click(button, at: cursor.snapToTarget())
        case .doubleClick:
            injector.doubleClick(at: cursor.snapToTarget())
        case .recenter:
            let frame = tracker.overlayFrame
            switch mode {
            case .presenter: presenterState.recenter(in: frame)
            case .airMouse: cursor.moveTo(CGPoint(x: frame.midX, y: frame.midY))
            }
        }
        return nil
    }

    /// Sets the size level of a tool, for example from a preset in the menu panel.
    func setSizeLevel(_ tool: PresenterTool, to level: Int) {
        presenterState.setSizeLevel(tool, to: level)
        saveSizeLevels()
    }

    private static func loadSizeLevels() -> [PresenterTool: Int] {
        let stored = UserDefaults.standard.dictionary(forKey: sizeLevelsKey) as? [String: Int] ?? [:]
        var levels: [PresenterTool: Int] = [:]
        for (name, level) in stored {
            if let tool = PresenterTool(rawValue: name) { levels[tool] = level }
        }
        return levels
    }

    private func saveSizeLevels() {
        let levels = Dictionary(
            uniqueKeysWithValues: PresenterTool.allCases.map {
                ($0.rawValue, presenterState.sizeLevel($0))
            })
        UserDefaults.standard.set(levels, forKey: Self.sizeLevelsKey)
    }

    /// Starts a new controller: presenter mode, no tool, the pointer at the center.
    private func resetSession() {
        commands.cancelAll()
        mode = .presenter
        presenterState.reset()
        injector.releaseAll()
        cursor.stop()
        tracker.start()
        presenterState.recenter(in: tracker.overlayFrame)
    }

    private var activeName: String? {
        gate.active.flatMap { devices[$0]?.name }
    }

    private func promoted(_ id: ObjectIdentifier) {
        resetSession()
        channels[id]?.send(.welcome(macName: macName))
        status = .connected(deviceName: devices[id]?.name ?? "iPhone")
        updateStandby()
        updateListenerPeerToPeer()
        startMotion(for: id)
    }

    // MARK: Motion

    /// Opens the UDP and Bluetooth motion links of a new active session and sends its setup to the phone.
    private func startMotion(for id: ObjectIdentifier) {
        stopMotion()
        guard let deviceID = devices[id]?.id, let key = pairedDevices.first(where: { $0.id == deviceID })?.key
        else { return }
        let (session, salt) = MotionSession.random(pairingKey: key)
        motionSession = session
        // The motion link follows the peer-to-peer rule of the session listener.
        let link = MotionLink(session: session, peerToPeer: listenerPeerToPeer) { [weak self] sample in
            self?.receivedMotion(sample, via: .udp, from: id)
        }
        // Port 0 tells the phone that UDP is not available: it sends motion over the TLS session.
        link.start { [weak self] port in
            guard let self, gate.active == id else { return }
            channels[id]?.send(.motionSetup(port: port ?? 0, token: session.token, salt: salt))
        }
        motionLink = link
        bluetoothCentral = BluetoothMotionCentral(
            name: session.bluetoothName,
            onSubscribed: { [weak self] in self?.bluetoothReadySent = false },
            onPacket: { [weak self] packet in
                guard let self, let sample = motionSession?.open(packet) else { return }
                receivedMotion(sample, via: .bluetooth, from: id)
            })
    }

    private func stopMotion() {
        motionLink?.stop()
        motionLink = nil
        motionSession = nil
        motionReceiver = MotionReceiver()
        motionReadySent = false
        bluetoothReadySent = false
        bluetoothCentral?.stop()
        bluetoothCentral = nil
        linkStatus = MotionLinkStatus()
        motionLinks = []
    }

    /// Applies a motion packet of the active session. The same packet can come over more than one link: the
    /// receiver applies the first copy and ignores the others.
    private func receivedMotion(_ sample: MotionSample, via link: MotionLinkStatus.Link, from id: ObjectIdentifier) {
        guard gate.active == id else { return }
        if link == .udp, !motionReadySent {
            motionReadySent = true
            channels[id]?.send(.motionReady)
        }
        if link == .bluetooth, !bluetoothReadySent {
            bluetoothReadySent = true
            channels[id]?.send(.bluetoothReady)
        }
        linkStatus.received(via: link, hold: sample.hold, at: ProcessInfo.processInfo.systemUptime)
        let links = linkStatus.links
        if links != motionLinks { motionLinks = links }
        guard let delta = motionReceiver.receive(sample) else { return }
        switch mode {
        case .presenter:
            presenterState.movePointer(dx: delta.dx, dy: delta.dy, in: tracker.overlayFrame)
        case .airMouse:
            cursor.move(by: delta)
        }
    }

    private func updateStandby() {
        standbyDevices = gate.standby.compactMap { id in
            devices[id].map { StandbyDevice(id: $0.id, name: $0.name) }
        }
    }

    private func removeExpiredPairings() {
        if !pendingPairings.removeExpired(at: ProcessInfo.processInfo.systemUptime).isEmpty { restartListener() }
    }

    private func closeExpiredConnections() {
        for id in gate.expired(at: .now) {
            channels[id]?.cancel()
        }
    }
}
