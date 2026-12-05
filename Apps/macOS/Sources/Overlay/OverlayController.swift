import AppKit
import MacRemoteKit
import Observation
import QuartzCore

/// Keeps one overlay panel per display and draws the presenter tool on the overlay display.
///
/// The tool is drawn once per display frame, at the position of a ``PointerSmoother``: it glides after a Wi-Fi
/// stall and removes hand tremor.
@MainActor final class OverlayController {
    private let server: RemoteServer
    private var panels: [OverlayPanel] = []
    private var observers: [NSObjectProtocol] = []
    private var smoother = PointerSmoother(settings: PointerSmoother.Settings(filters: true))
    /// The look of the shown tool, without its point, and its display.
    private var shown: (look: OverlayLook, displayID: CGDirectDisplayID)?
    private var lastMoves = 0
    private var lastJumps = 0
    private var ticker: FrameTicker?

    init(server: RemoteServer) {
        self.server = server
    }

    func start() {
        buildPanels()
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.buildPanels()
                    self?.server.tracker.refresh()
                }
            })
        observers.append(
            center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
        observe()
    }

    /// Calls ``update()`` now and again after each change of the state it reads.
    private func observe() {
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func buildPanels() {
        stopFrames()
        shown = nil
        for panel in panels { panel.close() }
        panels = NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return nil }
            return OverlayPanel(screen: screen, displayID: number.uint32Value)
        }
        update()
    }

    private func update() {
        let state = server.presenterState
        guard let tool = state.tool, let displayID = server.tracker.resolved?.displayID else {
            stopFrames()
            shown = nil
            for panel in panels { panel.render(nil) }
            return
        }
        let frame = CGDisplayBounds(displayID)
        let level = state.sizeLevel(tool)
        let radius =
            switch tool {
            case .laser: OverlayGeometry.laserRadius(level: level, displaySize: frame.size)
            case .spotlight: OverlayGeometry.spotlightRadius(level: level, displaySize: frame.size)
            }
        let look = OverlayLook(
            tool: tool, point: .zero, radius: radius, laserColor: OverlayLookSettings.laserColor.color,
            dimLevel: OverlayLookSettings.dimLevel)
        let now = CACurrentMediaTime()
        // A tool that appears, a new display or a recenter shows the pointer at once. A move glides and filters.
        if shown?.displayID != displayID {
            // The frame updates follow the display of the overlay.
            stopFrames()
        }
        let jumped = shown == nil || shown?.displayID != displayID || state.jumps != lastJumps
        if jumped {
            smoother.snap(to: state.pointer, at: now)
        } else if state.moves != lastMoves {
            // Each motion message counts, also one with no movement, so that a still hand is not a gap.
            smoother.setTarget(state.pointer, at: now)
        }
        lastMoves = state.moves
        lastJumps = state.jumps
        shown = (look, displayID)
        if jumped { draw(at: now) }
        if ticker == nil {
            let view = panels.first { $0.displayID == displayID }?.contentView
            ticker = FrameTicker(view: view) { [weak self] time in self?.draw(at: time) }
        }
    }

    private func draw(at time: TimeInterval) {
        guard let shown else { return }
        var look = shown.look
        let displayID = shown.displayID
        let point = smoother.position(at: time)
        let frame = CGDisplayBounds(displayID)
        look.point = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        for panel in panels {
            panel.render(panel.displayID == displayID ? look : nil)
        }
    }

    private func stopFrames() {
        ticker?.invalidate()
        ticker = nil
    }
}
