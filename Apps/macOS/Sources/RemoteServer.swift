import Foundation
import MacRemoteKit
import Network
import Observation

/// Advertises the MacRemote service and lets one iPhone control the Mac at a time.
@MainActor @Observable final class RemoteServer {
    enum Status: Equatable {
        case starting
        case waiting
        case connected(deviceName: String)
        case failed(String)
    }

    private static let maxDeviceNameLength = 64

    private(set) var status: Status = .starting
    /// The passcode that the iPhone user must type. It changes on each launch,
    /// and after too many failed attempts.
    private(set) var passcode = RemoteService.makePasscode()

    private let injector: InputInjector
    private var listener: NWListener?
    private var gate = ConnectionGate<ObjectIdentifier>()
    private var channels: [ObjectIdentifier: RemoteChannel] = [:]
    private var expiryTask: Task<Void, Never>?

    init(injector: InputInjector) {
        self.injector = injector
    }

    func start() {
        startListener()
        expiryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.closeExpiredConnections()
            }
        }
    }

    /// Runs `work` on the main actor, in the order of the calls.
    private nonisolated static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(work) }
    }

    private func startListener() {
        do {
            let listener = try NWListener(using: RemoteService.parameters(passcode: passcode))
            listener.service = NWListener.Service(type: RemoteService.bonjourType)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                Self.onMain {
                    guard let self, let listener, listener === self.listener else { return }
                    self.listenerChanged(state)
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                Self.onMain { self?.accept(connection) }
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
        case .failed, .cancelled:
            guard channels.removeValue(forKey: id) != nil else { return }
            let wasActive = gate.active == id
            if gate.closed(id) {
                rotatePasscode()
            }
            if wasActive { status = .waiting }
        case .connecting, .ready:
            break
        }
    }

    private func handle(_ message: RemoteMessage, from id: ObjectIdentifier) {
        if case .hello(let version, let deviceName) = message {
            switch gate.receivedHello(from: id, protocolVersion: version) {
            case .promote:
                status = .connected(deviceName: String(deviceName.prefix(Self.maxDeviceNameLength)))
            case .reject:
                channels[id]?.cancel()
            }
            return
        }
        guard gate.accepts(messageFrom: id) else { return }
        switch message {
        case .hello, .ping:
            break
        case .pointerDelta(let dx, let dy):
            injector.movePointer(by: PointerDelta(dx: dx, dy: dy))
        case .click(let button):
            injector.click(button)
        case .slide(let direction):
            injector.pressSlideKey(direction)
        }
    }

    private func closeExpiredConnections() {
        for id in gate.expired(at: .now) {
            channels[id]?.cancel()
        }
    }

    /// Makes a new passcode after too many failed attempts, and restarts the listener with it.
    private func rotatePasscode() {
        passcode = RemoteService.makePasscode()
        listener?.cancel()
        listener = nil
        for (id, channel) in channels where id != gate.active {
            channel.cancel()
        }
        startListener()
    }
}
