import CoreGraphics
import Testing

@testable import MacRemoteKit

private let main = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), isBuiltin: true)
private let projector = DisplayInfo(id: 2, frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080))
private let keynote = AppInfo(pid: 10, name: "Keynote", bundleID: "com.apple.iWork.Keynote")
private let zoom = AppInfo(pid: 20, name: "zoom.us", bundleID: "us.zoom.xos")
private let chrome = AppInfo(pid: 30, name: "Google Chrome", bundleID: "com.google.Chrome")

private func window(_ app: AppInfo, _ bounds: CGRect, layer: Int = 0) -> WindowInfo {
    WindowInfo(pid: app.pid, ownerName: app.name, bundleID: app.bundleID, bounds: bounds, layer: layer)
}

struct DisplayChooserTests {
    @Test func fullScreenWindowIsThePresentation() {
        let found = DisplayChooser.presentation(
            displays: [main],
            windows: [window(zoom, CGRect(x: 40, y: 40, width: 800, height: 600)), window(keynote, main.frame)])
        #expect(found == Presentation(displayID: 1, app: keynote))
    }

    @Test func noFullScreenWindowIsNil() {
        let found = DisplayChooser.presentation(
            displays: [main, projector], windows: [window(zoom, CGRect(x: 0, y: 25, width: 1512, height: 957))])
        #expect(found == nil)
    }

    @Test func fullScreenOnTheSecondDisplay() {
        let found = DisplayChooser.presentation(
            displays: [main, projector], windows: [window(keynote, projector.frame.insetBy(dx: 0.5, dy: 0.5))])
        #expect(found?.displayID == 2)
    }

    @Test func otherLayersAreIgnored() {
        let found = DisplayChooser.presentation(displays: [main], windows: [window(zoom, main.frame, layer: 25)])
        #expect(found == nil)
    }

    @Test func presenterViewLosesToTheProjector() {
        // Keynote with the presenter view: one window on the laptop (front), one on the projector.
        let found = DisplayChooser.presentation(
            displays: [main, projector], windows: [window(keynote, main.frame), window(keynote, projector.frame)])
        #expect(found?.displayID == 2)
    }

    @Test func presentationAppIsPreferred() {
        let found = DisplayChooser.presentation(
            displays: [main, projector],
            windows: [window(zoom, main.frame), window(chrome, main.frame), window(keynote, projector.frame)])
        #expect(found?.app == keynote)
        let browserFirst = DisplayChooser.presentation(
            displays: [main], windows: [window(zoom, main.frame), window(chrome, main.frame)])
        #expect(browserFirst?.app == chrome)
    }
}

struct OverlaySelectionTests {
    private func resolve(
        display: DisplayChoice = .auto, target: TargetChoice = .auto, presentation: Presentation? = nil,
        front: AppInfo? = zoom, running: [AppInfo] = [keynote, zoom, chrome]
    ) -> ResolvedTarget {
        OverlaySelection.resolve(
            display: display, target: target, displays: [main, projector], presentation: presentation,
            cursorDisplayID: 1, frontApp: front,
            runningApp: { id in running.first { $0.bundleID == id } })
    }

    @Test func autoFollowsThePresentation() {
        let resolved = resolve(presentation: Presentation(displayID: 2, app: keynote))
        #expect(resolved == ResolvedTarget(displayID: 2, app: keynote, bundleID: keynote.bundleID))
    }

    @Test func autoWithoutPresentationUsesCursorAndFrontApp() {
        let resolved = resolve()
        #expect(resolved == ResolvedTarget(displayID: 1, app: zoom, bundleID: zoom.bundleID))
    }

    @Test func autoWithoutAnyAppHasNoTarget() {
        let resolved = resolve(front: nil)
        #expect(resolved == ResolvedTarget(displayID: 1, app: nil, bundleID: nil))
    }

    @Test func fixedDisplayWins() {
        let resolved = resolve(display: .display(2), presentation: Presentation(displayID: 1, app: keynote))
        #expect(resolved.displayID == 2)
    }

    @Test func goneDisplayFallsBackToAuto() {
        let resolved = resolve(display: .display(9), presentation: Presentation(displayID: 2, app: keynote))
        #expect(resolved.displayID == 2)
    }

    @Test func fixedTargetWins() {
        let resolved = resolve(
            target: .app(bundleID: "com.google.Chrome"), presentation: Presentation(displayID: 2, app: keynote))
        #expect(resolved.app == chrome)
    }

    @Test func fixedTargetNotRunningHasNoProcess() {
        let resolved = resolve(target: .app(bundleID: "com.microsoft.Powerpoint"))
        #expect(resolved.app == nil)
        #expect(resolved.bundleID == "com.microsoft.Powerpoint")
    }
}

struct OverlayGeometryTests {
    private let size = CGSize(width: 1920, height: 1080)

    @Test func laserRadiusBounds() {
        #expect(abs(OverlayGeometry.laserRadius(level: 0, displaySize: size) - 1080 * 0.006) < 0.001)
        #expect(abs(OverlayGeometry.laserRadius(level: 9, displaySize: size) - 1080 * 0.024) < 0.001)
        #expect(
            OverlayGeometry.laserRadius(level: 20, displaySize: size)
                == OverlayGeometry.laserRadius(level: 9, displaySize: size))
    }

    @Test func spotlightRadiusBounds() {
        #expect(abs(OverlayGeometry.spotlightRadius(level: 0, displaySize: size) - 1080 * 0.06) < 0.001)
        #expect(abs(OverlayGeometry.spotlightRadius(level: 9, displaySize: size) - 1080 * 0.24) < 0.001)
    }

    @Test func presets() {
        #expect(OverlayGeometry.presets.map(\.level) == [2, 4, 7])
        #expect(OverlayGeometry.presetName(level: 4) == "Medium")
        #expect(OverlayGeometry.presetName(level: 5) == "Custom")
    }

    @Test func browsersNeedActivation() {
        #expect(BrowserList.needsActivation("com.apple.Safari"))
        #expect(!BrowserList.needsActivation("com.apple.iWork.Keynote"))
        #expect(!BrowserList.needsActivation(nil))
    }
}
