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
    /// The position posted before ``lastPosted``. The current location can still show it for a short time.
    private var previousPosted: CGPoint?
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
        // A still hand sends zero movement: no frames while the cursor is at the target.
        if ticker == nil, moved != lastPosted {
            ticker = FrameTicker(view: nil) { [weak self] time in self?.frame(at: time) }
        }
    }

    /// Puts the cursor on the target at once, for example before a click, so that the click lands where the phone
    /// points. Returns the target, or `nil` when the real mouse has the cursor. Post the click at this point: the
    /// current location can still show the gliding position.
    @discardableResult func snapToTarget() -> CGPoint? {
        guard let target, !realMouseMoved() else { return nil }
        moveTo(target)
        return target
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
        previousPosted = nil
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
        previousPosted = lastPosted
        lastPosted = point
    }

    /// True when the real cursor is away from the last two posted positions. A posted move takes some time to show
    /// in the current location, so a fast glide must not look like a real mouse move.
    private func realMouseMoved() -> Bool {
        guard let lastPosted else { return false }
        let real = injector.currentLocation()
        return [lastPosted, previousPosted].compactMap(\.self).allSatisfy {
            hypot(real.x - $0.x, real.y - $0.y) > Self.realMoveDistance
        }
    }
}
