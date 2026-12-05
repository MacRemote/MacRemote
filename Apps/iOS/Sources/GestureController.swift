import Foundation
import MacRemoteKit
import Observation

/// Runs the gestures of the session screen: it feeds touches to the gesture engine of the current mode (presenter
/// or Air Mouse) and carries out its outputs.
///
/// Outputs become messages to the Mac, pointer motion, haptics and hints. Commands wait for their result from
/// the Mac. A failure or a missing result plays the failure haptic and shows a banner.
@MainActor @Observable final class GestureController {
    private static let bannerDuration: Duration = .seconds(4)
    private static let expiryInterval: Duration = .milliseconds(250)

    /// The hint over the surface, or `nil`.
    private(set) var hint: GestureHint?
    /// The tool on the Mac, or `nil`.
    private(set) var tool: PresenterTool?
    /// True when the tool stays on after the thumb lifts.
    private(set) var isLocked = false
    /// The failure text, or `nil`.
    private(set) var banner: String?
    /// The round trip of the last command that succeeded.
    private(set) var lastRoundTrip: Duration?
    /// The control mode. It selects the gesture engine. The app model keeps it: the controller only reads it.
    var mode: RemoteMode { modeSource() }
    /// Air Mouse: true when the next tap is a right click.
    private(set) var rightClickArmed = false
    /// Air Mouse: what the current hold does, or `nil`.
    private(set) var airActivity: AirMouseActivity?

    @ObservationIgnored private let client: RemoteClient
    @ObservationIgnored private let modeSource: () -> RemoteMode
    /// Stores a new mode and tells the Mac. Called by ``setMode(_:)`` after the engines changed.
    @ObservationIgnored private let modeChanged: (RemoteMode) -> Void
    @ObservationIgnored private var engine = PresenterGestureEngine()
    @ObservationIgnored private var airEngine = AirMouseGestureEngine()
    @ObservationIgnored private var tracker = CommandTracker()
    @ObservationIgnored private let haptics = Haptics()
    @ObservationIgnored private var streamer: MotionStreamer?
    @ObservationIgnored private var expiryTask: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    /// Called after each slide command, so that the session timer can start.
    @ObservationIgnored var onSlide: (() -> Void)?

    init(client: RemoteClient, mode: @escaping () -> RemoteMode, modeChanged: @escaping (RemoteMode) -> Void) {
        self.client = client
        modeSource = mode
        self.modeChanged = modeChanged
    }

    /// Starts motion updates, result handling and the expiry timer. Call it when the screen appears.
    func start(sensitivity: Double) {
        let streamer = MotionStreamer { [weak self] delta in
            self?.client.sendMotion(delta)
        }
        streamer.mapper.sensitivity = sensitivity
        streamer.start()
        self.streamer = streamer
        haptics.prepare()
        client.onResult = { [weak self] id, failure in self?.received(id: id, failure: failure) }
        expiryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.expiryInterval)
                guard let self else { return }
                self.expireCommands()
            }
        }
    }

    /// Stops everything that ``start(sensitivity:)`` started. Call it when the screen goes away.
    func stop() {
        hideToolUnlessLocked()
        resetGestures()
        streamer?.stop()
        streamer = nil
        client.onResult = nil
        expiryTask?.cancel()
        expiryTask = nil
        bannerTask?.cancel()
    }

    func setSensitivity(_ sensitivity: Double) {
        streamer?.mapper.sensitivity = sensitivity
    }

    // MARK: Touches

    func setSurfaceSize(_ size: CGSize) {
        engine.surfaceSize = size
    }

    func began(_ touch: Int, at point: CGPoint, radius: CGFloat, time: TimeInterval) {
        switch mode {
        case .presenter: handle(engine.began(touch, at: point, radius: radius, time: time))
        case .airMouse: handle(airEngine.began(touch, at: point, radius: radius, time: time))
        }
    }

    func moved(_ touch: Int, at point: CGPoint, time: TimeInterval) {
        switch mode {
        case .presenter: handle(engine.moved(touch, at: point, time: time))
        case .airMouse: handle(airEngine.moved(touch, at: point, time: time))
        }
    }

    func ended(_ touch: Int, at point: CGPoint, time: TimeInterval) {
        switch mode {
        case .presenter: handle(engine.ended(touch, at: point, time: time))
        case .airMouse: handle(airEngine.ended(touch, at: point, time: time))
        }
    }

    func cancelled(_ touch: Int, time: TimeInterval) {
        switch mode {
        case .presenter: handle(engine.cancelled(touch, time: time))
        case .airMouse: handle(airEngine.cancelled(touch, time: time))
        }
    }

    /// True while the gesture engine needs ticks: it follows a finger, or a scroll coasts. A palm or a second
    /// finger alone needs none.
    var needsTicks: Bool {
        switch mode {
        case .presenter: engine.isTracking
        case .airMouse: airEngine.isTracking || airEngine.needsTicks
        }
    }

    func tick(time: TimeInterval) {
        switch mode {
        case .presenter: handle(engine.tick(time: time))
        case .airMouse: handle(airEngine.tick(time: time))
        }
    }

    // MARK: Modes

    /// Changes the gesture engine, then the mode. The engine changes before the mode message goes to the Mac, so
    /// that a drag releases its button in the old mode. The Mac hides the presenter tool in Air Mouse mode.
    func setMode(_ mode: RemoteMode) {
        guard mode != self.mode else { return }
        resetGestures()
        if self.mode == .presenter {
            engine.reset(keepingLock: false)
            tool = nil
            isLocked = false
        }
        airEngine.rightClickArmed = false
        rightClickArmed = false
        modeChanged(mode)
    }

    /// Air Mouse: makes the next tap a right click, or cancels that.
    func toggleRightClick() {
        airEngine.rightClickArmed.toggle()
        rightClickArmed = airEngine.rightClickArmed
    }

    // MARK: Commands

    /// Sends a command and waits for its result.
    func send(_ command: RemoteCommand) {
        guard client.isConnected else {
            fail("The Mac is not connected.")
            return
        }
        let id = tracker.issue(at: .now)
        client.send(.command(id: id, command))
        if case .slide = command { onSlide?() }
    }

    // MARK: Session events

    /// The app left the foreground. A tool that is not locked must not stay on the Mac.
    func becameInactive() {
        hideToolUnlessLocked()
        resetGestures()
    }

    /// The connection changed. After a drop, the Mac hides the tool, so the gestures start again from nothing.
    /// `onStandby` is true when the connection stays but another iPhone controls the Mac.
    func connectionChanged(isConnected: Bool, onStandby: Bool = false) {
        guard !isConnected else { return }
        tool = nil
        isLocked = false
        resetGestures()
        // One failure for all commands in flight: they did not reach the Mac, or their results are lost.
        let reason = onStandby ? CommandTracker.controlLost : CommandTracker.connectionLost
        if let first = tracker.failAll(reason: reason).first { apply(first) }
    }

    // MARK: Private

    private func handle(_ outputs: [GestureOutput]) {
        guard !outputs.isEmpty else { return }
        defer {
            if rightClickArmed != airEngine.rightClickArmed { rightClickArmed = airEngine.rightClickArmed }
            if airActivity != airEngine.activity { airActivity = airEngine.activity }
        }
        for output in outputs {
            switch output {
            case .slide(let direction):
                send(.slide(direction))
            case .tool(let tool, let locked):
                self.tool = tool
                isLocked = locked
                client.send(.tool(tool, locked: locked))
            case .resize(let tool, let steps):
                client.send(.resize(tool, steps: steps))
            case .motion(let on):
                if on {
                    client.holdStarted()
                    streamer?.begin()
                } else {
                    streamer?.end()
                }
            case .haptic(let haptic):
                haptics.play(haptic)
            case .hint(let hint):
                self.hint = hint
            case .click(let button):
                send(.click(button))
            case .doubleClick:
                send(.doubleClick)
            case .button(let button, let down):
                client.send(.button(button, down: down))
            case .scroll(let dy):
                client.send(.scroll(dy: dy))
            }
        }
    }

    private func hideToolUnlessLocked() {
        guard tool != nil, !isLocked else { return }
        tool = nil
        client.send(.tool(nil, locked: false))
    }

    /// Forgets the touch in progress. A tool that is locked now stays locked. A drag releases its button.
    private func resetGestures() {
        streamer?.end()
        hint = nil
        engine.reset(keepingLock: isLocked && tool != nil)
        handle(airEngine.reset())
    }

    private func received(id: UInt32, failure: String?) {
        guard let outcome = tracker.resolve(id: id, failure: failure, at: .now) else { return }
        apply(outcome)
    }

    private func expireCommands() {
        for outcome in tracker.expire(at: .now) { apply(outcome) }
    }

    private func apply(_ outcome: CommandOutcome) {
        switch outcome {
        case .succeeded(let roundTrip):
            lastRoundTrip = roundTrip
        case .failed(let reason):
            fail(reason)
        }
    }

    private func fail(_ reason: String) {
        haptics.play(.failure)
        banner = reason
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: Self.bannerDuration)
            guard !Task.isCancelled else { return }
            self?.banner = nil
        }
    }
}
