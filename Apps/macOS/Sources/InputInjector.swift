import CoreGraphics
import MacRemoteKit

/// Sends mouse and key events to macOS.
///
/// The injector drops all events when Accessibility access is not granted.
@MainActor final class InputInjector {
    private static let rightArrowKey: CGKeyCode = 124
    private static let leftArrowKey: CGKeyCode = 123
    private static let bKey: CGKeyCode = 11

    private let source = CGEventSource(stateID: .hidSystemState)
    /// The part of the movement that is smaller than one point. It is added to the next movement,
    /// so slow and precise movements are not lost to rounding.
    private var remainder = CGPoint.zero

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
        CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: target, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    /// Clicks at the current pointer location.
    func click(_ button: MouseButton) {
        guard AccessibilityAccess.isGranted else { return }
        let location = currentLocation()
        switch button {
        case .left:
            for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: .left)?
                    .post(tap: .cghidEventTap)
            }
        }
    }

    /// Presses the right arrow key (next) or the left arrow key (previous).
    func pressSlideKey(_ direction: SlideDirection) {
        guard AccessibilityAccess.isGranted else { return }
        pressKey(direction == .next ? Self.rightArrowKey : Self.leftArrowKey)
    }

    /// Presses the B key. Keynote, PowerPoint and Google Slides make the slides black, or show them again.
    func pressBlackScreenKey() {
        guard AccessibilityAccess.isGranted else { return }
        pressKey(Self.bKey)
    }

    /// The bounds of the main display, in global display coordinates.
    func mainDisplayBounds() -> CGRect {
        CGDisplayBounds(CGMainDisplayID())
    }

    private func pressKey(_ key: CGKeyCode) {
        for isDown in [true, false] {
            CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)?.post(tap: .cghidEventTap)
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
