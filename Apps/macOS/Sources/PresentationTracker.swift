import AppKit
import MacRemoteKit
import Observation

/// Finds the full-screen presentation and applies the user's choice of overlay display and slide target.
///
/// It reads the window list once a second while a phone controls the Mac. The window owner and bounds need no
/// Screen Recording permission.
@MainActor @Observable final class PresentationTracker {
    struct NamedDisplay: Identifiable, Equatable {
        let id: UInt32
        let name: String
        let frame: CGRect
        let isBuiltin: Bool
    }

    struct RunningApp: Identifiable, Hashable {
        var id: String { bundleID }
        let bundleID: String
        let name: String
    }

    private static let displayKey = "overlayDisplay"
    private static let targetKey = "slideTarget"
    private static let interval: Duration = .seconds(1)

    /// The overlay display and the slide target now.
    private(set) var resolved: ResolvedTarget?
    /// The full-screen presentation now, or `nil`.
    private(set) var presentation: Presentation?
    private(set) var displays: [NamedDisplay] = []
    /// The regular apps that run now, for the slide target menu.
    private(set) var runningApps: [RunningApp] = []

    var displayChoice: DisplayChoice {
        didSet {
            Self.save(displayChoice, key: Self.displayKey)
            refresh()
        }
    }

    var targetChoice: TargetChoice {
        didSet {
            Self.save(targetChoice, key: Self.targetKey)
            refresh()
        }
    }

    @ObservationIgnored private var timer: Task<Void, Never>?
    /// The last front app that is not MacRemote. The menu panel makes MacRemote the front app for a moment.
    @ObservationIgnored private var lastFrontApp: AppInfo?
    /// Called when the overlay display changes, for example when a slideshow starts on the projector.
    @ObservationIgnored var onDisplayChange: (() -> Void)?

    init() {
        displayChoice = Self.load(key: Self.displayKey) ?? .auto
        targetChoice = Self.load(key: Self.targetKey) ?? .auto
    }

    /// Starts the refresh timer.
    func start() {
        refresh()
        guard timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.interval)
                self?.refresh()
            }
        }
    }

    /// Stops the refresh timer.
    func stop() {
        timer?.cancel()
        timer = nil
    }

    /// The frame of a display in global display coordinates, or `nil` when the display is gone.
    func frame(of displayID: UInt32) -> CGRect? {
        displays.first { $0.id == displayID }?.frame
    }

    /// The frame of the overlay display, or the main display frame.
    var overlayFrame: CGRect {
        resolved.flatMap { frame(of: $0.displayID) } ?? CGDisplayBounds(CGMainDisplayID())
    }

    /// Reads the displays, windows and apps, and resolves the overlay display and the slide target.
    func refresh() {
        let displays = Self.readDisplays()
        if displays != self.displays { self.displays = displays }
        let infos = displays.map { DisplayInfo(id: $0.id, frame: $0.frame, isBuiltin: $0.isBuiltin) }
        let presentation = DisplayChooser.presentation(displays: infos, windows: Self.readWindows())
        if presentation != self.presentation { self.presentation = presentation }
        let apps = Self.readRunningApps()
        if apps != runningApps { runningApps = apps }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPID {
            lastFrontApp = AppInfo(
                pid: front.processIdentifier, name: front.localizedName ?? "App", bundleID: front.bundleIdentifier)
        }
        let cursor = CGEvent(source: nil)?.location ?? .zero
        let cursorDisplay = infos.first { $0.frame.contains(cursor) }?.id ?? CGMainDisplayID()
        let resolved = OverlaySelection.resolve(
            display: displayChoice, target: targetChoice, displays: infos, presentation: presentation,
            cursorDisplayID: cursorDisplay, frontApp: lastFrontApp,
            runningApp: { bundleID in
                NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                    .first { !$0.isTerminated }
                    .map { AppInfo(pid: $0.processIdentifier, name: $0.localizedName ?? bundleID, bundleID: bundleID) }
            })
        guard resolved != self.resolved else { return }
        let displayChanged = resolved.displayID != self.resolved?.displayID
        self.resolved = resolved
        if displayChanged { onDisplayChange?() }
    }

    // MARK: Reading the system

    private static func readDisplays() -> [NamedDisplay] {
        let names = Dictionary(
            NSScreen.screens.compactMap { screen -> (UInt32, String)? in
                guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                else { return nil }
                return (number.uint32Value, screen.localizedName)
            },
            uniquingKeysWith: { first, _ in first })
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { id in
            NamedDisplay(
                id: id, name: names[id] ?? "Display \(id)", frame: CGDisplayBounds(id),
                isBuiltin: CGDisplayIsBuiltin(id) != 0)
        }
    }

    private static func readWindows() -> [WindowInfo] {
        guard
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return [] }
        var bundleIDs: [Int32: String?] = [:]
        return list.compactMap { entry in
            guard let pid = entry[kCGWindowOwnerPID as String] as? Int32,
                let layer = entry[kCGWindowLayer as String] as? Int,
                let boundsDictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDictionary as CFDictionary)
            else { return nil }
            if bundleIDs[pid] == nil {
                bundleIDs[pid] = .some(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier)
            }
            let owner = entry[kCGWindowOwnerName as String] as? String ?? "App"
            return WindowInfo(pid: pid, ownerName: owner, bundleID: bundleIDs[pid] ?? nil, bounds: bounds, layer: layer)
        }
    }

    private static func readRunningApps() -> [RunningApp] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> RunningApp? in
            guard app.activationPolicy == .regular, app.processIdentifier != ownPID,
                let bundleID = app.bundleIdentifier
            else { return nil }
            return RunningApp(bundleID: bundleID, name: app.localizedName ?? bundleID)
        }
        return Array(Set(apps)).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Storage

    private static func save(_ value: some Encodable, key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<Value: Decodable>(key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}
