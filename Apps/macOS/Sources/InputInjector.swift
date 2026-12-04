import AppKit
import CoreGraphics
import MacRemoteKit

/// Sends mouse and key events to macOS.
///
/// The injector drops all events when Accessibility access is not granted.
@MainActor final class InputInjector {
    private static let rightArrowKey: CGKeyCode = 124
    private static let leftArrowKey: CGKeyCode = 123
    private static let bKey: CGKeyCode = 11
    private static let maxScroll = 10_000.0

    private let source = CGEventSource(stateID: .hidSystemState)
    /// The part of the movement that is smaller than one point. It is added to the next movement,
    /// so slow and precise movements are not lost to rounding.
    private var remainder = CGPoint.zero
    /// The mouse buttons that MacRemote pressed and did not release yet.
    private(set) var pressedButtons: Set<MouseButton> = []
    /// The part of the scroll that is smaller than one pixel. It is added to the next scroll.
    private var scrollRemainder = 0.0

    /// Moves the pointer from its current location. The pointer stays on a display.
    func movePointer(by delta: PointerDelta) {
        guard AccessibilityAccess.isGranted else { return }
        let wantedX = delta.dx + remainder.x
        let wantedY = delta.dy + remainder.y
        let stepX = wantedX.rounded(.towardZero)
        let stepY = wantedY.rounded(.towardZero)
        remainder = CGPoint(x: wantedX - stepX, y: wantedY - stepY)
        guard stepX != 0 || stepY != 0 else { return }

        let current = currentLocation()
        let target = PointerClamp.clamp(CGPoint(x: current.x + stepX, y: current.y + stepY), to: displayBounds())
        movePointer(to: target)
    }

    /// Moves the pointer to a point in global display coordinates. While a button is down, it is a drag.
    func movePointer(to target: CGPoint) {
        guard AccessibilityAccess.isGranted else { return }
        let (type, button): (CGEventType, CGMouseButton) =
            if pressedButtons.contains(.left) {
                (.leftMouseDragged, .left)
            } else if pressedButtons.contains(.right) {
                (.rightMouseDragged, .right)
            } else {
                (.mouseMoved, .left)
            }
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: button)?
            .post(tap: .cghidEventTap)
    }

    /// Makes the last left click a double click: one down and up pair with click state 2. The first tap of a double
    /// tap already sent the first click (click state 1), like a real mouse.
    func doubleClick() {
        guard AccessibilityAccess.isGranted else { return }
        let location = currentLocation()
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            let event = CGEvent(
                mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: .left)
            event?.setIntegerValueField(.mouseEventClickState, value: 2)
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Presses or releases a mouse button, for a drag. ``releaseAll()`` releases a button that stays down.
    func setButton(_ button: MouseButton, down: Bool) {
        guard AccessibilityAccess.isGranted, pressedButtons.contains(button) != down else { return }
        let (downType, upType, cgButton) = Self.events(for: button)
        CGEvent(
            mouseEventSource: source, mouseType: down ? downType : upType, mouseCursorPosition: currentLocation(),
            mouseButton: cgButton)?
            .post(tap: .cghidEventTap)
        if down { pressedButtons.insert(button) } else { pressedButtons.remove(button) }
    }

    /// Scrolls by `dy` pixels. Positive `dy` scrolls the content down (shows what is further down).
    func scroll(dy: Double) {
        guard AccessibilityAccess.isGranted, dy.isFinite else { return }
        // The value comes from the network. A very large value must not overflow the wheel value.
        let wanted = min(max(dy, -Self.maxScroll), Self.maxScroll) + scrollRemainder
        let step = wanted.rounded(.towardZero)
        scrollRemainder = wanted - step
        guard step != 0 else { return }
        // A positive wheel value moves the content down, toward the top of the document.
        CGEvent(
            scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: Int32(-step), wheel2: 0,
            wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    /// Clicks at the current pointer location.
    func click(_ button: MouseButton) {
        guard AccessibilityAccess.isGranted else { return }
        let location = currentLocation()
        let (down, up, cgButton) = Self.events(for: button)
        for type in [down, up] {
            let event = CGEvent(
                mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: cgButton)
            event?.setIntegerValueField(.mouseEventClickState, value: 1)
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Presses the right arrow key (next) or the left arrow key (previous) in the slide app.
    /// Returns the reason when the key cannot reach the app.
    func pressSlideKey(_ direction: SlideDirection, to target: ResolvedTarget?) async -> String? {
        await pressKey(direction == .next ? Self.rightArrowKey : Self.leftArrowKey, to: target)
    }

    /// Presses the B key in the slide app. Keynote, PowerPoint and Google Slides make the slides black, or show
    /// them again. Returns the reason when the key cannot reach the app.
    func pressBlackScreenKey(to target: ResolvedTarget?) async -> String? {
        await pressKey(Self.bKey, to: target)
    }

    /// Releases each mouse button that MacRemote holds, for example when the connection drops during a drag.
    func releaseAll() {
        let location = currentLocation()
        for button in pressedButtons {
            let (_, up, cgButton) = Self.events(for: button)
            CGEvent(mouseEventSource: source, mouseType: up, mouseCursorPosition: location, mouseButton: cgButton)?
                .post(tap: .cghidEventTap)
        }
        pressedButtons.removeAll()
    }

    /// Sends a key down and up to the target app, without a change of focus. A browser comes to the front first,
    /// because a browser tab ignores keys while the browser is in the background. Without a known target, the key
    /// goes to the front app.
    private func pressKey(_ key: CGKeyCode, to target: ResolvedTarget?) async -> String? {
        guard let target, target.app != nil || target.bundleID != nil else {
            post(key) { $0.post(tap: .cghidEventTap) }
            return nil
        }
        guard let app = target.app, let running = NSRunningApplication(processIdentifier: app.pid),
            !running.isTerminated
        else { return "The slide app is not running." }
        if BrowserList.needsActivation(app.bundleID), !running.isActive {
            // macOS can refuse or delay the activation. Wait up to 0.3 s for the browser to come to the front.
            running.activate()
            for _ in 0..<6 where !running.isActive {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard running.isActive else { return "Could not bring \(app.name) to the front." }
        }
        post(key) { $0.postToPid(app.pid) }
        return nil
    }

    private func post(_ key: CGKeyCode, with send: (CGEvent) -> Void) {
        for isDown in [true, false] {
            if let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown) { send(event) }
        }
    }

    /// The down and up event types and the button of a mouse button.
    private static func events(for button: MouseButton) -> (down: CGEventType, up: CGEventType, button: CGMouseButton) {
        switch button {
        case .left: (.leftMouseDown, .leftMouseUp, .left)
        case .right: (.rightMouseDown, .rightMouseUp, .right)
        }
    }

    private func currentLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func displayBounds() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count)).map(CGDisplayBounds)
    }
}
