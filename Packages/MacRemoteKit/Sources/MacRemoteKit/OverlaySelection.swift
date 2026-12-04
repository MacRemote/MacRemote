import CoreGraphics

/// A display, in global display coordinates (origin at the top left of the main display).
public struct DisplayInfo: Sendable, Equatable {
    public let id: UInt32
    public let frame: CGRect
    /// True for the laptop's own display. A presentation on another display (a projector) comes first.
    public let isBuiltin: Bool

    public init(id: UInt32, frame: CGRect, isBuiltin: Bool = false) {
        self.id = id
        self.frame = frame
        self.isBuiltin = isBuiltin
    }
}

/// A running app.
public struct AppInfo: Sendable, Equatable {
    public let pid: Int32
    public let name: String
    public let bundleID: String?

    public init(pid: Int32, name: String, bundleID: String?) {
        self.pid = pid
        self.name = name
        self.bundleID = bundleID
    }
}

/// An on-screen window, from the window list.
public struct WindowInfo: Sendable {
    public let pid: Int32
    public let ownerName: String
    public let bundleID: String?
    public let bounds: CGRect
    public let layer: Int

    public init(pid: Int32, ownerName: String, bundleID: String?, bounds: CGRect, layer: Int) {
        self.pid = pid
        self.ownerName = ownerName
        self.bundleID = bundleID
        self.bounds = bounds
        self.layer = layer
    }
}

/// A full-screen presentation: the app and the display that shows it.
public struct Presentation: Sendable, Equatable {
    public let displayID: UInt32
    public let app: AppInfo

    public init(displayID: UInt32, app: AppInfo) {
        self.displayID = displayID
        self.app = app
    }
}

/// Finds the full-screen presentation in the window list.
public enum DisplayChooser {
    private static let tolerance: CGFloat = 1
    private static let presentationApps: Set<String> = ["com.apple.iWork.Keynote", "com.microsoft.Powerpoint"]

    /// Returns the presentation: a normal window (layer 0) that fills a display. Keynote and PowerPoint come
    /// first, then browsers, then other apps. In each group, a window on an external display comes before a window
    /// on the built-in display (the presenter view of Keynote and PowerPoint is on the laptop), then the
    /// window-list order (front to back).
    public static func presentation(displays: [DisplayInfo], windows: [WindowInfo]) -> Presentation? {
        let candidates = windows.compactMap { window -> (rank: Int, builtin: Int, presentation: Presentation)? in
            guard window.layer == 0,
                let display = displays.first(where: { fills(window.bounds, $0.frame) })
            else { return nil }
            let app = AppInfo(pid: window.pid, name: window.ownerName, bundleID: window.bundleID)
            return (rank(window.bundleID), display.isBuiltin ? 1 : 0, Presentation(displayID: display.id, app: app))
        }
        return candidates.enumerated()
            .min {
                ($0.element.rank, $0.element.builtin, $0.offset) < ($1.element.rank, $1.element.builtin, $1.offset)
            }?
            .element.presentation
    }

    private static func rank(_ bundleID: String?) -> Int {
        if let bundleID, presentationApps.contains(bundleID) { return 0 }
        return BrowserList.needsActivation(bundleID) ? 1 : 2
    }

    private static func fills(_ bounds: CGRect, _ frame: CGRect) -> Bool {
        abs(bounds.minX - frame.minX) <= tolerance && abs(bounds.minY - frame.minY) <= tolerance
            && abs(bounds.width - frame.width) <= tolerance && abs(bounds.height - frame.height) <= tolerance
    }
}

/// The user's choice of overlay display.
public enum DisplayChoice: Codable, Equatable, Sendable, Hashable {
    case auto
    case display(UInt32)
}

/// The user's choice of the app that gets the slide keys.
public enum TargetChoice: Codable, Equatable, Sendable, Hashable {
    case auto
    case app(bundleID: String)
}

/// The overlay display and the slide key target after the choices are applied.
public struct ResolvedTarget: Equatable, Sendable {
    public let displayID: UInt32
    /// The app that gets the slide keys, or `nil` when it is not running or no app is known.
    public let app: AppInfo?
    /// The bundle ID of the chosen app, also when it is not running.
    public let bundleID: String?

    public init(displayID: UInt32, app: AppInfo?, bundleID: String?) {
        self.displayID = displayID
        self.app = app
        self.bundleID = bundleID
    }
}

/// Applies the user's choices to the current displays and apps.
public enum OverlaySelection {
    /// - Parameters:
    ///   - cursorDisplayID: the display under the cursor. Auto uses it when no presentation shows.
    ///   - frontApp: the front app. Auto uses it when no presentation shows.
    ///   - runningApp: finds a running app by bundle ID.
    public static func resolve(
        display: DisplayChoice, target: TargetChoice, displays: [DisplayInfo], presentation: Presentation?,
        cursorDisplayID: UInt32, frontApp: AppInfo?, runningApp: (String) -> AppInfo?
    ) -> ResolvedTarget {
        let displayID: UInt32
        if case .display(let id) = display, displays.contains(where: { $0.id == id }) {
            displayID = id
        } else {
            displayID = presentation?.displayID ?? cursorDisplayID
        }
        switch target {
        case .app(let bundleID):
            return ResolvedTarget(displayID: displayID, app: runningApp(bundleID), bundleID: bundleID)
        case .auto:
            let app = presentation?.app ?? frontApp
            return ResolvedTarget(displayID: displayID, app: app, bundleID: app?.bundleID)
        }
    }
}

/// The sizes of the overlay tools.
public enum OverlayGeometry {
    /// The size presets of the menu panel.
    public static let presets: [(name: String, level: Int)] = [("Small", 2), ("Medium", 4), ("Large", 7)]

    /// The laser dot radius: 0.6 % to 2.4 % of the shorter display side.
    public static func laserRadius(level: Int, displaySize: CGSize) -> CGFloat {
        radius(level: level, displaySize: displaySize, from: 0.006, to: 0.024)
    }

    /// The spotlight radius: 6 % to 24 % of the shorter display side.
    public static func spotlightRadius(level: Int, displaySize: CGSize) -> CGFloat {
        radius(level: level, displaySize: displaySize, from: 0.06, to: 0.24)
    }

    /// The preset name of a level, or "Custom".
    public static func presetName(level: Int) -> String {
        presets.first { $0.level == level }?.name ?? "Custom"
    }

    private static func radius(level: Int, displaySize: CGSize, from low: CGFloat, to high: CGFloat) -> CGFloat {
        let range = PresenterState.levelRange
        let clamped = min(max(level, range.lowerBound), range.upperBound)
        let fraction = CGFloat(clamped - range.lowerBound) / CGFloat(range.upperBound - range.lowerBound)
        return min(displaySize.width, displaySize.height) * (low + (high - low) * fraction)
    }
}

/// The browsers that ignore keys until they are the front app.
public enum BrowserList {
    public static let bundleIDs: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox",
        "com.microsoft.edgemac", "com.brave.Browser",
    ]

    public static func needsActivation(_ bundleID: String?) -> Bool {
        bundleID.map(bundleIDs.contains) ?? false
    }
}
