import CoreGraphics
import Foundation

/// The limits of the Air Mouse gestures. Distances are in points, times in seconds.
public struct AirMouseThresholds: Sendable {
    /// A tap ends within this time.
    public var tapDuration: TimeInterval = 0.25
    /// A tap moves less than this distance. Movement under it is not a slide.
    public var slop: CGFloat = 10
    /// During a hold, a scroll starts when the thumb moves this distance within ``slideWindow``. Slower movement is
    /// drift: the thumb rolls while the hand moves the phone.
    public var slideStart: CGFloat = 20
    /// The time in which a scroll must move ``slideStart``.
    public var slideWindow: TimeInterval = 0.25
    /// A second tap or a drag starts within this time after a tap ends.
    public var doubleTapWindow: TimeInterval = 0.3
    /// A second tap starts within this distance of the first tap.
    public var doubleTapDistance: CGFloat = 40
    /// A hold stays still for this time.
    public var holdDuration: TimeInterval = 0.3
    /// A scroll moves the content this many points for each point of thumb movement.
    public var scrollGain: Double = 2
    /// A touch with a larger major radius is a palm. iOS reports the radius in steps of about 12 pt (24.2, 36.3,
    /// 48.4, 60.5). A thumb reports up to 48.4 pt; a palm reports more.
    public var palmRadius: CGFloat = 50

    /// The values from the spec, before device tuning.
    public static let standard = AirMouseThresholds()
}

/// Turns the touches on the surface into Air Mouse actions: click, double click, pointer motion, scroll and drag.
///
/// Like ``PresenterGestureEngine``, it follows only the first finger, ignores a palm, and has no clock.
public struct AirMouseGestureEngine: Sendable {
    private struct Pending {
        var origin: CGPoint
        var start: TimeInterval
        /// True when the touch started soon after a tap and near it: a second tap, or a drag.
        var afterTap: Bool
    }

    private struct Hold {
        /// The thumb points of the last ``AirMouseThresholds/slideWindow``, and the last point before it.
        var recent: [(point: CGPoint, time: TimeInterval)]
        /// The thumb's last y while it scrolls, or `nil` while the pointer follows the phone.
        var scrollY: CGFloat?
    }

    private enum Phase {
        case idle
        case pending(Pending)
        /// The pointer follows the phone, or the thumb scrolls.
        case holding(Hold)
        /// The left button is down and the pointer follows the phone.
        case dragging
        /// The touch moved before a hold. It has no more effect.
        case spent
    }

    public let thresholds: AirMouseThresholds
    /// True when the next tap is a right click. A tap clears it.
    public var rightClickArmed = false

    private var tracked: Int?
    private var phase: Phase = .idle
    /// The end of the last single left click, for a double tap or a drag.
    private var lastTap: (point: CGPoint, time: TimeInterval)?

    public init(thresholds: AirMouseThresholds = .standard) {
        self.thresholds = thresholds
    }

    /// Forgets the touch in progress. A drag releases its button.
    public mutating func reset() -> [GestureOutput] {
        let outputs = finish()
        tracked = nil
        phase = .idle
        lastTap = nil
        return outputs
    }

    // MARK: Events

    public mutating func began(_ touch: Int, at point: CGPoint, radius: CGFloat, time: TimeInterval)
        -> [GestureOutput]
    {
        guard tracked == nil, radius <= thresholds.palmRadius else { return [] }
        tracked = touch
        let afterTap = lastTap.map {
            time - $0.time <= thresholds.doubleTapWindow
                && hypot(point.x - $0.point.x, point.y - $0.point.y) < thresholds.doubleTapDistance
        }
        phase = .pending(Pending(origin: point, start: time, afterTap: afterTap ?? false))
        return []
    }

    public mutating func moved(_ touch: Int, at point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        switch phase {
        case .pending(let pending):
            if hypot(point.x - pending.origin.x, point.y - pending.origin.y) > thresholds.slop {
                phase = .spent
                return []
            }
            return startHold(pending, time: time)
        case .holding(var hold):
            if let scrollY = hold.scrollY {
                hold.scrollY = point.y
                phase = .holding(hold)
                // Thumb up (negative screen dy) scrolls the content down.
                return point.y == scrollY ? [] : [.scroll(dy: Double(scrollY - point.y) * thresholds.scrollGain)]
            }
            hold.recent.append((point, time))
            // Keep the last point before the window, so that a quick slide after a rest counts from the rest point.
            while hold.recent.count > 2, time - hold.recent[1].time > thresholds.slideWindow {
                hold.recent.removeFirst()
            }
            let dx = point.x - hold.recent[0].point.x
            let dy = point.y - hold.recent[0].point.y
            guard abs(dy) > thresholds.slideStart, abs(dy) >= abs(dx) else {
                phase = .holding(hold)
                return []
            }
            phase = .holding(Hold(recent: [], scrollY: point.y))
            return [.motion(false)]
        case .idle, .dragging, .spent:
            return []
        }
    }

    public mutating func ended(_ touch: Int, at point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        let ended = phase
        tracked = nil
        guard case .pending(let pending) = ended else {
            let outputs = finish()
            phase = .idle
            return outputs
        }
        phase = .idle
        guard time - pending.start <= thresholds.tapDuration,
            hypot(point.x - pending.origin.x, point.y - pending.origin.y) < thresholds.slop
        else { return [] }
        if rightClickArmed {
            rightClickArmed = false
            lastTap = nil
            return [.click(.right), .haptic(.tick)]
        }
        if pending.afterTap {
            lastTap = nil
            return [.doubleClick, .haptic(.tick)]
        }
        lastTap = (point, time)
        return [.click(.left), .haptic(.tick)]
    }

    public mutating func cancelled(_ touch: Int, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        let outputs = finish()
        tracked = nil
        phase = .idle
        return outputs
    }

    public mutating func tick(time: TimeInterval) -> [GestureOutput] {
        guard case .pending(let pending) = phase else { return [] }
        return startHold(pending, time: time)
    }

    // MARK: Private

    private mutating func startHold(_ pending: Pending, time: TimeInterval) -> [GestureOutput] {
        guard time - pending.start >= thresholds.holdDuration else { return [] }
        lastTap = nil
        if pending.afterTap {
            phase = .dragging
            return [.button(.left, down: true), .motion(true), .haptic(.double)]
        }
        phase = .holding(Hold(recent: [(pending.origin, time)], scrollY: nil))
        return [.motion(true), .haptic(.toolOn)]
    }

    /// The outputs that end a hold or a drag.
    private func finish() -> [GestureOutput] {
        switch phase {
        case .holding(let hold):
            return hold.scrollY == nil ? [.motion(false)] : []
        case .dragging:
            return [.button(.left, down: false), .motion(false)]
        case .idle, .pending, .spent:
            return []
        }
    }
}
