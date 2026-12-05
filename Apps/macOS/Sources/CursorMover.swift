import AppKit
import MacRemoteKit
import QuartzCore

/// Moves the real cursor in Air Mouse mode once per display frame.
///
/// It keeps the cursor target from the motion messages. After a Wi-Fi stall, the cursor glides to the target
/// (``PointerSmoother``, with no tremor filter, so that slow, precise moves do not lag). A move of the real mouse
/// or trackpad ends the glide, and the target starts again from the real cursor.
@MainActor final class CursorMover {
    /// A real cursor this far from the last posted position means that the real mouse moved.
    private static let realMoveDistance: CGFloat = 2

    private let injector: InputInjector
    private var smoother = PointerSmoother(settings: PointerSmoother.Settings(filters: false))
    private var target: CGPoint?
    private var lastPosted: CGPoint?
    private var ticker: FrameTicker?

    init(injector: InputInjector) {
        self.injector = injector
    }

    /// Moves the target by one motion message.
    func move(by delta: PointerDelta) {
        let now = CACurrentMediaTime()
        let base: CGPoint
        if let target, !realMouseMoved() {
            base = target
        } else {
            base = injector.currentLocation()
            smoother.snap(to: base, at: now)
            lastPosted = base
        }
        let moved = PointerClamp.clamp(
            CGPoint(x: base.x + delta.dx, y: base.y + delta.dy), to: injector.displayBounds())
        target = moved
        smoother.setTarget(moved, at: now)
        if ticker == nil {
            ticker = FrameTicker(view: nil) { [weak self] time in self?.frame(at: time) }
        }
    }

    /// Puts the cursor on the target at once, for example before a click, so that the click lands where the phone
    /// points.
    func snapToTarget() {
        guard let target, !realMouseMoved() else { return }
        moveTo(target)
    }

    /// Puts the cursor at `point` at once.
    func moveTo(_ point: CGPoint) {
        target = point
        smoother.snap(to: point, at: CACurrentMediaTime())
        post(point)
    }

    /// Forgets the target and stops the frame updates.
    func stop() {
        ticker?.invalidate()
        ticker = nil
        target = nil
        lastPosted = nil
    }

    private func frame(at time: TimeInterval) {
        guard let target else { return }
        if realMouseMoved() {
            stop()
            return
        }
        let position = smoother.position(at: time)
        if position != lastPosted { post(position) }
        if position == target {
            // The cursor is at the target: no frames until the next message.
            ticker?.invalidate()
            ticker = nil
        }
    }

    private func post(_ point: CGPoint) {
        injector.movePointer(to: point)
        lastPosted = point
    }

    private func realMouseMoved() -> Bool {
        guard let lastPosted else { return false }
        let real = injector.currentLocation()
        return hypot(real.x - lastPosted.x, real.y - lastPosted.y) > Self.realMoveDistance
    }
}
