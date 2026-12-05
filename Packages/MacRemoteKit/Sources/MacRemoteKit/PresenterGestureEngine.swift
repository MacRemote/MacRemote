import CoreGraphics
import Foundation

/// The limits that tell one gesture from another. Distances are in points, times in seconds.
public struct GestureThresholds: Sendable {
    /// A tap ends within this time.
    public var tapDuration: TimeInterval = 0.25
    /// A tap moves less than this distance.
    public var tapDistance: CGFloat = 10
    /// A swipe starts to move within this time after touch down.
    public var swipeStart: TimeInterval = 0.15
    /// A swipe moves this distance on its main axis.
    public var swipeDistance: CGFloat = 40
    /// A swipe reaches ``swipeDistance`` within this time after touch down.
    public var swipeWindow: TimeInterval = 0.35
    /// A hold stays still for this time.
    public var holdDuration: TimeInterval = 0.3
    /// Movement under this distance is not a slide.
    public var slop: CGFloat = 10
    /// During a hold, a slide starts when the thumb moves this distance within ``slideWindow``. Slower movement is
    /// drift: the thumb rolls while the hand moves the phone.
    public var slideStart: CGFloat = 20
    /// The time in which a slide must move ``slideStart``.
    public var slideWindow: TimeInterval = 0.25
    /// A thumb that moves less than this distance rests.
    public var restDistance: CGFloat = 3
    /// A thumb rests after this time with less than ``restDistance`` of movement.
    public var restDuration: TimeInterval = 0.15
    /// A vertical slide of this distance changes the tool.
    public var toolDistance: CGFloat = 60
    /// The top part of the surface, as a fraction of its height, where a slide up locks the spotlight.
    public var edgeZone: CGFloat = 0.12
    /// A horizontal slide of this distance is one resize step.
    public var resizeStep: CGFloat = 24
    /// A touch with a larger major radius is a palm. iOS reports the radius in steps of about 12 pt (24.2, 36.3,
    /// 48.4, 60.5). A thumb reports up to 48.4 pt; a palm reports more.
    public var palmRadius: CGFloat = 50

    /// The values from the spec, before device tuning.
    public static let standard = GestureThresholds()
}

/// A haptic that the phone plays.
public enum Haptic: Sendable, Equatable {
    case tick
    case toolOn
    case double
    case strong
    case step
    case failure
}

/// A guide that the phone shows over the surface during a hold.
public enum GestureHint: Sendable, Equatable {
    /// The tools and the lock, with the current tool.
    case toolMap(current: PresenterTool, locked: Bool)
    /// The size of a tool.
    case sizeBar(PresenterTool)
}

/// An action that a gesture causes.
public enum GestureOutput: Sendable, Equatable {
    /// Change the slide.
    case slide(SlideDirection)
    /// Show a tool, or hide it with `nil`.
    case tool(PresenterTool?, locked: Bool)
    /// Change the size of a tool.
    case resize(PresenterTool, steps: Int)
    /// Start (`true`) or stop (`false`) moving the pointer with the phone motion.
    case motion(Bool)
    /// Play a haptic.
    case haptic(Haptic)
    /// Show a hint, or hide it with `nil`.
    case hint(GestureHint?)
    /// Air Mouse: click a mouse button.
    case click(MouseButton)
    /// Air Mouse: double click the left button.
    case doubleClick
    /// Air Mouse: press (`down`) or release a mouse button.
    case button(MouseButton, down: Bool)
    /// Air Mouse: scroll by `dy` points. Positive `dy` scrolls the content down.
    case scroll(dy: Double)
}

/// Turns the touches on the presenter surface into presenter actions.
///
/// The engine follows only the first finger. It ignores other fingers until the first finger lifts, and it ignores
/// a palm. It has no clock: the caller gives the touch time with each event and calls ``tick(time:)`` while a
/// finger is down, so that a hold and a rest can start without movement.
public struct PresenterGestureEngine: Sendable {
    private enum Axis {
        case horizontal
        case vertical
    }

    private struct Pending {
        var origin: CGPoint
        var last: CGPoint
        var start: TimeInterval
        /// The time when the movement first passed the slop.
        var movedAt: TimeInterval?
    }

    private struct Hold {
        var origin: CGPoint
        var axis: Axis?
        /// The thumb points of the last ``GestureThresholds/slideWindow``, and the last point before it.
        var recent: [(point: CGPoint, time: TimeInterval)]
        var restAnchor: CGPoint
        var restSince: TimeInterval
        var showsSizeBar = false
    }

    private enum Phase {
        case idle
        case pending(Pending)
        case holding(Hold)
        /// The touch did a swipe or a move that is not a gesture. It has no more effect.
        case spent
    }

    public let thresholds: GestureThresholds
    /// The size of the surface. The top edge zone uses its height.
    public var surfaceSize: CGSize = .zero
    /// The tool that stays on after the thumb lifts, or `nil`.
    public private(set) var lockedTool: PresenterTool?

    private var tracked: Int?
    private var phase: Phase = .idle
    private var currentTool: PresenterTool?
    private var motionOn = false

    public init(thresholds: GestureThresholds = .standard) {
        self.thresholds = thresholds
    }

    /// Forgets the touch in progress, for example when the app goes to the background or the connection drops.
    ///
    /// - Parameter keepingLock: true keeps a locked tool locked. Use false when the Mac hid the tool, for example
    ///   after a new connection.
    public mutating func reset(keepingLock: Bool) {
        tracked = nil
        phase = .idle
        motionOn = false
        if !keepingLock { lockedTool = nil }
        currentTool = lockedTool
    }

    // MARK: Events

    /// True while the engine follows a finger. A palm or a second finger does not count.
    public var isTracking: Bool { tracked != nil }

    public mutating func began(_ touch: Int, at point: CGPoint, radius: CGFloat, time: TimeInterval)
        -> [GestureOutput]
    {
        guard tracked == nil, radius <= thresholds.palmRadius else { return [] }
        tracked = touch
        phase = .pending(Pending(origin: point, last: point, start: time))
        return []
    }

    public mutating func moved(_ touch: Int, at point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        switch phase {
        case .pending(var pending):
            pending.last = point
            return movePending(pending, to: point, time: time)
        case .holding(var hold):
            var outputs = moveHold(&hold, to: point, time: time)
            outputs += rest(&hold, time: time)
            phase = .holding(hold)
            return outputs
        case .idle, .spent:
            return []
        }
    }

    public mutating func ended(_ touch: Int, at point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        let ended = phase
        tracked = nil
        phase = .idle
        switch ended {
        case .pending(let pending):
            let distance = Self.distance(point, pending.origin)
            guard pending.movedAt == nil, time - pending.start <= thresholds.tapDuration,
                distance < thresholds.tapDistance
            else { return [] }
            if lockedTool != nil {
                lockedTool = nil
                currentTool = nil
                return [.tool(nil, locked: false), .haptic(.tick)]
            }
            return [.slide(.next), .haptic(.tick)]
        case .holding:
            return release()
        case .idle, .spent:
            return []
        }
    }

    public mutating func cancelled(_ touch: Int, time: TimeInterval) -> [GestureOutput] {
        guard touch == tracked else { return [] }
        let cancelled = phase
        tracked = nil
        phase = .idle
        if case .holding = cancelled { return release() }
        return []
    }

    public mutating func tick(time: TimeInterval) -> [GestureOutput] {
        switch phase {
        case .pending(let pending):
            return startHoldIfStill(pending, time: time)
        case .holding(var hold):
            let outputs = rest(&hold, time: time)
            phase = .holding(hold)
            return outputs
        case .idle, .spent:
            return []
        }
    }

    // MARK: Before a hold

    private mutating func movePending(_ pending: Pending, to point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        var pending = pending
        let dx = point.x - pending.origin.x
        let dy = point.y - pending.origin.y
        if pending.movedAt == nil {
            guard Self.distance(point, pending.origin) > thresholds.slop else {
                phase = .pending(pending)
                return startHoldIfStill(pending, time: time)
            }
            guard time - pending.start <= thresholds.swipeStart else {
                phase = .spent
                return []
            }
            pending.movedAt = time
        }
        if max(abs(dx), abs(dy)) >= thresholds.swipeDistance {
            phase = .spent
            guard time - pending.start <= thresholds.swipeWindow, abs(dx) > abs(dy) else { return [] }
            // Swipe right goes forward, like the right arrow key. Swipe left goes back.
            return [.slide(dx > 0 ? .next : .previous), .haptic(.tick)]
        }
        phase = time - pending.start > thresholds.swipeWindow ? .spent : .pending(pending)
        return []
    }

    private mutating func startHoldIfStill(_ pending: Pending, time: TimeInterval) -> [GestureOutput] {
        guard pending.movedAt == nil, time - pending.start >= thresholds.holdDuration else { return [] }
        phase = .holding(
            Hold(origin: pending.last, recent: [(pending.last, time)], restAnchor: pending.last, restSince: time))
        if let lockedTool {
            return setMotion(true) + [.hint(.toolMap(current: lockedTool, locked: true))]
        }
        currentTool = .laser
        return [.tool(.laser, locked: false)] + setMotion(true) + [
            .haptic(.toolOn), .hint(.toolMap(current: .laser, locked: false)),
        ]
    }

    // MARK: During a hold

    private mutating func moveHold(_ hold: inout Hold, to point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        if Self.distance(point, hold.restAnchor) > thresholds.restDistance {
            hold.restAnchor = point
            hold.restSince = time
        }
        var outputs: [GestureOutput] = []
        if hold.axis == nil {
            hold.recent.append((point, time))
            // Keep the last point before the window, so that a quick slide after a rest counts from the rest point.
            while hold.recent.count > 2, time - hold.recent[1].time > thresholds.slideWindow {
                hold.recent.removeFirst()
            }
            let start = hold.recent[0].point
            guard Self.distance(point, start) > thresholds.slideStart else { return [] }
            hold.origin = start
            hold.recent = []
            let dx = point.x - start.x
            let dy = point.y - start.y
            // The pointer keeps moving during the slide. The user expects a moving thumb not to stop it.
            hold.axis = abs(dx) >= abs(dy) ? .horizontal : .vertical
        }
        switch hold.axis {
        case .vertical:
            outputs += slideVertically(&hold, to: point)
        case .horizontal:
            outputs += resize(&hold, to: point)
        case nil:
            break
        }
        return outputs
    }

    private mutating func slideVertically(_ hold: inout Hold, to point: CGPoint) -> [GestureOutput] {
        guard lockedTool == nil, let tool = currentTool else { return [] }
        let up = hold.origin.y - point.y
        // A slide up into the top edge zone locks the spotlight from either tool, so a thumb that lands near the
        // top can always lock.
        let inEdgeZone = point.y < surfaceSize.height * thresholds.edgeZone
        if inEdgeZone, up > thresholds.slop {
            lockedTool = .spotlight
            currentTool = .spotlight
            return [
                .tool(.spotlight, locked: true), .haptic(.strong),
                .hint(.toolMap(current: .spotlight, locked: true)),
            ]
        }
        switch tool {
        case .laser where up >= thresholds.toolDistance:
            currentTool = .spotlight
            hold.origin = point
            return [
                .tool(.spotlight, locked: false), .haptic(.double),
                .hint(.toolMap(current: .spotlight, locked: false)),
            ]
        case .spotlight:
            if up >= thresholds.toolDistance {
                lockedTool = .spotlight
                return [
                    .tool(.spotlight, locked: true), .haptic(.strong),
                    .hint(.toolMap(current: .spotlight, locked: true)),
                ]
            }
            if -up >= thresholds.toolDistance {
                currentTool = .laser
                hold.origin = point
                return [
                    .tool(.laser, locked: false), .haptic(.toolOn),
                    .hint(.toolMap(current: .laser, locked: false)),
                ]
            }
            return []
        case .laser:
            // Down from the laser is the draw tool, a later phase.
            return []
        }
    }

    private mutating func resize(_ hold: inout Hold, to point: CGPoint) -> [GestureOutput] {
        guard let tool = lockedTool ?? currentTool else { return [] }
        var outputs: [GestureOutput] = []
        while abs(point.x - hold.origin.x) >= thresholds.resizeStep {
            let steps = point.x > hold.origin.x ? 1 : -1
            hold.origin.x += CGFloat(steps) * thresholds.resizeStep
            if !hold.showsSizeBar {
                hold.showsSizeBar = true
                outputs.append(.hint(.sizeBar(tool)))
            }
            outputs += [.resize(tool, steps: steps), .haptic(.step)]
        }
        return outputs
    }

    /// Ends a slide when the thumb rests. The origin moves to the rest point.
    private mutating func rest(_ hold: inout Hold, time: TimeInterval) -> [GestureOutput] {
        guard hold.axis != nil, time - hold.restSince >= thresholds.restDuration else { return [] }
        hold.axis = nil
        hold.origin = hold.restAnchor
        hold.recent = [(hold.restAnchor, time)]
        var outputs: [GestureOutput] = []
        if hold.showsSizeBar, let tool = lockedTool ?? currentTool {
            hold.showsSizeBar = false
            outputs.append(.hint(.toolMap(current: tool, locked: lockedTool != nil)))
        }
        return outputs
    }

    private mutating func release() -> [GestureOutput] {
        var outputs: [GestureOutput] = []
        if lockedTool == nil {
            currentTool = nil
            outputs.append(.tool(nil, locked: false))
        }
        return outputs + setMotion(false) + [.hint(nil)]
    }

    // MARK: Helpers

    private mutating func setMotion(_ on: Bool) -> [GestureOutput] {
        guard motionOn != on else { return [] }
        motionOn = on
        return [.motion(on)]
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}
