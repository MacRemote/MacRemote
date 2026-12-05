import AppKit
import MacRemoteKit
import Observation

/// Keeps one overlay panel per display and draws the presenter tool on the overlay display.
@MainActor final class OverlayController {
    private let server: RemoteServer
    private var panels: [OverlayPanel] = []
    private var observers: [NSObjectProtocol] = []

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
        let displayID = server.tracker.resolved?.displayID
        let look: OverlayLook? = state.tool.flatMap { tool in
            guard let displayID else { return nil }
            let frame = CGDisplayBounds(displayID)
            let level = state.sizeLevel(tool)
            let radius =
                switch tool {
                case .laser: OverlayGeometry.laserRadius(level: level, displaySize: frame.size)
                case .spotlight: OverlayGeometry.spotlightRadius(level: level, displaySize: frame.size)
                }
            return OverlayLook(
                tool: tool,
                point: CGPoint(x: state.pointer.x - frame.minX, y: state.pointer.y - frame.minY),
                radius: radius, laserColor: OverlayLookSettings.laserColor.color,
                dimLevel: OverlayLookSettings.dimLevel)
        }
        for panel in panels {
            panel.render(panel.displayID == displayID ? look : nil)
        }
    }
}
