import CoreGraphics
import Foundation

/// The limits of the Air Mouse gestures. Distances are in points, times in seconds.
public struct AirMouseThresholds: Sendable {
    /// A tap ends within this time.
    public var tapDuration: TimeInterval = 0.25
    /// A tap moves less than this distance. Before a hold, a longer vertical movement is a scroll when it is fast
    /// enough (``scrollMinSpeed``).
    public var slop: CGFloat = 10
    /// Before a hold, a movement past the slop is a scroll (or a sideways slide) only at this average speed from
    /// touch down, in points per second. A slower drift, for example 11 pt while the thumb waits for the hold, can
    /// still become a hold.
    public var scrollMinSpeed: Double = 100
    /// A second tap or a drag starts within this time after a tap ends.
    public var doubleTapWindow: TimeInterval = 0.3
    /// A second tap starts within this distance of the first tap.
    public var doubleTapDistance: CGFloat = 40
    /// A hold stays still for this time.
    public var holdDuration: TimeInterval = 0.3
    /// A scroll moves the content this many points for each point of thumb movement.
    public var scrollGain: Double = 2
    /// A scroll coasts after the thumb lifts at this speed or faster, in thumb points per second.
    public var coastMinSpeed: Double = 300
    /// A coast stops below this speed, in thumb points per second.
    public var coastStopSpeed: Double = 20
    /// The speed of a coast is multiplied by this value each millisecond (the normal deceleration rate of iOS
    /// scroll views).
    public var coastDecay: Double = 0.998
    /// The thumb speed at lift comes from the movement in this last time.
    public var coastVelocityWindow: TimeInterval = 0.08
    /// A touch with a larger major radius is a palm. iOS reports the radius in steps of about 12 pt (24.2, 36.3,
    /// 48.4, 60.5). A thumb reports up to 48.4 pt; a palm reports more.
    public var palmRadius: CGFloat = 50

    /// The values from the spec, before device tuning.
    public static let standard = AirMouseThresholds()
}

/// What an Air Mouse hold does now, for the session screen.
public enum AirMouseActivity: Equatable, Sendable {
    /// The pointer follows the phone.
    case moving
    /// The left button is down and the pointer follows the phone.
    case dragging
}

/// Turns the touches on the surface into Air Mouse actions: click, double click, pointer motion, scroll and drag.
///
/// A hold moves the pointer, and thumb movement during the hold does nothing. A quick vertical slide without a
/// hold scrolls. Like ``PresenterGestureEngine``, it follows only the first finger, ignores a palm, and has no
/// clock.
public struct AirMouseGestureEngine: Sendable {
    private struct Pending {
        var origin: CGPoint
        var start: TimeInterval
        /// True when the touch started soon after a tap and near it: a second tap, or a drag.
        var afterTap: Bool
        /// True when the touch stopped a coast. Like on the iPhone, its tap does not click.
        var stoppedCoast = false
    }

    private struct Scroll {
        /// The thumb's last y.
        var lastY: CGFloat
        /// The thumb positions of the last ``AirMouseThresholds/coastVelocityWindow``.
        var samples: [(y: CGFloat, time: TimeInterval)]
    }

    private struct Coast {
        /// The thumb speed in points per second. Positive: thumb up, content down.
        var speed: Double
        var time: TimeInterval
    }

    private enum Phase {
        case idle
        case pending(Pending)
        /// The pointer follows the phone.
        case holding
        /// The thumb scrolls.
        case scrolling(Scroll)
        /// The thumb lifted after a fast scroll. The content keeps scrolling and slows down.
        case coasting(Coast)
        /// The left button is down and the pointer follows the phone.
        case dragging
        /// The touch moved sideways before a hold. It has no more effect.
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

    /// True while the engine follows a finger. A palm or a second finger does not count.
    public var isTracking: Bool { tracked != nil }

    /// What the current hold does, or `nil` when no hold is active.
    public var activity: AirMouseActivity? {
        switch phase {
        case .holding: .moving
        case .dragging: .dragging
        case .idle, .pending, .scrolling, .coasting, .spent: nil
        }
    }

    /// True while the engine needs ``tick(time:)`` calls: a touch can become a hold, or the content coasts.
    public var needsTicks: Bool {
        switch phase {
        case .pending, .coasting: true
        case .idle, .holding, .scrolling, .dragging, .spent: false
        }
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
        if case .coasting = phase {
            phase = .pending(Pending(origin: point, start: time, afterTap: false, stoppedCoast: true))
            return []
        }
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
            let dx = point.x - pending.origin.x
            let dy = point.y - pending.origin.y
            let distance = hypot(dx, dy)
            guard distance > thresholds.slop else { return startHold(pending, time: time) }
            let elapsed = max(time - pending.start, 0.001)
            guard Double(distance) / elapsed >= thresholds.scrollMinSpeed else {
                return startHold(pending, time: time)
            }
            guard abs(dy) >= abs(dx) else {
                phase = .spent
                return []
            }
            var scroll = Scroll(lastY: pending.origin.y, samples: [(pending.origin.y, pending.start)])
            let outputs = move(&scroll, to: point.y, time: time)
            phase = .scrolling(scroll)
            return outputs
        case .scrolling(var scroll):
            let outputs = move(&scroll, to: point.y, time: time)
            phase = .scrolling(scroll)
            return outputs
        case .idle, .holding, .coasting, .dragging, .spent:
            // During a hold, the thumb moves while the hand moves the phone. The pointer keeps following the phone.
            return []
        }
    }

    public mutating func ended(_ touch: Int, at point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        let ended = phase
        tracked = nil
        if case .scrolling(var scroll) = ended {
            let outputs = move(&scroll, to: point.y, time: time)
            phase = coast(after: scroll, time: time)
            return outputs
        }
        guard case .pending(let pending) = ended else {
            let outputs = finish()
            phase = .idle
            return outputs
        }
        phase = .idle
        guard time - pending.start <= thresholds.tapDuration,
            hypot(point.x - pending.origin.x, point.y - pending.origin.y) < thresholds.slop
        else { return [] }
        if pending.stoppedCoast {
            lastTap = nil
            return []
        }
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
        switch phase {
        case .pending(let pending):
            return startHold(pending, time: time)
        case .coasting(let coast):
            return advance(coast, to: time)
        case .idle, .holding, .scrolling, .dragging, .spent:
            return []
        }
    }

    // MARK: Private

    private mutating func startHold(_ pending: Pending, time: TimeInterval) -> [GestureOutput] {
        guard time - pending.start >= thresholds.holdDuration else { return [] }
        lastTap = nil
        if pending.afterTap {
            phase = .dragging
            return [.button(.left, down: true), .motion(true), .haptic(.double)]
        }
        phase = .holding
        return [.motion(true), .haptic(.toolOn)]
    }

    private func move(_ scroll: inout Scroll, to y: CGFloat, time: TimeInterval) -> [GestureOutput] {
        let lastY = scroll.lastY
        scroll.lastY = y
        scroll.samples.append((y, time))
        scroll.samples.removeAll { time - $0.time > thresholds.coastVelocityWindow }
        // Thumb up (negative screen dy) scrolls the content down.
        return y == lastY ? [] : [.scroll(dy: Double(lastY - y) * thresholds.scrollGain)]
    }

    /// The phase after the thumb lifts from a scroll: a coast when the thumb moved fast enough just before.
    private func coast(after scroll: Scroll, time: TimeInterval) -> Phase {
        guard let first = scroll.samples.first, let last = scroll.samples.last, last.time > first.time else {
            return .idle
        }
        let speed = Double(first.y - last.y) / (last.time - first.time)
        return abs(speed) >= thresholds.coastMinSpeed ? .coasting(Coast(speed: speed, time: time)) : .idle
    }

    private mutating func advance(_ coast: Coast, to time: TimeInterval) -> [GestureOutput] {
        let elapsed = time - coast.time
        guard elapsed > 0 else { return [] }
        // The speed falls by `coastDecay` each millisecond. The distance is the integral of the speed.
        let perSecond = log(thresholds.coastDecay) * 1000
        let factor = exp(perSecond * elapsed)
        let distance = coast.speed * (factor - 1) / perSecond
        let speed = coast.speed * factor
        phase = abs(speed) < thresholds.coastStopSpeed ? .idle : .coasting(Coast(speed: speed, time: time))
        return [.scroll(dy: distance * thresholds.scrollGain)]
    }

    /// The outputs that end a hold or a drag.
    private func finish() -> [GestureOutput] {
        switch phase {
        case .holding:
            return [.motion(false)]
        case .dragging:
            return [.button(.left, down: false), .motion(false)]
        case .idle, .pending, .scrolling, .coasting, .spent:
            return []
        }
    }
}
