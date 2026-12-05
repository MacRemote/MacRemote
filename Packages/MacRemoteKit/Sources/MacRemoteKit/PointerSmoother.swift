import CoreGraphics
import Foundation

/// Turns the pointer targets from the motion messages into a position for each display frame.
///
/// - Glide: a target that arrives more than ``Settings/gap`` after the last one (after a Wi-Fi stall) does not
///   make the pointer jump. The pointer moves to it over ``Settings/glide``. A newer target during the glide moves
///   the end of the glide.
/// - Filters: with ``Settings/filters`` on, a ``OneEuroFilter`` per axis removes hand tremor.
///
/// It has no clock: the caller gives the times.
public struct PointerSmoother: Sendable {
    public struct Settings: Sendable {
        public var gap: TimeInterval
        public var glide: TimeInterval
        public var filters: Bool

        public init(gap: TimeInterval = 0.03, glide: TimeInterval = 0.05, filters: Bool) {
            self.gap = gap
            self.glide = glide
            self.filters = filters
        }
    }

    public let settings: Settings
    private var target: CGPoint?
    private var lastTargetTime: TimeInterval?
    private var glide: (from: CGPoint, start: TimeInterval)?
    private var filterX = OneEuroFilter()
    private var filterY = OneEuroFilter()

    public init(settings: Settings) {
        self.settings = settings
    }

    /// The pointer target that the last message gives.
    public mutating func setTarget(_ point: CGPoint, at time: TimeInterval) {
        defer {
            target = point
            lastTargetTime = time
        }
        guard let lastTargetTime, target != nil else { return }
        if isGliding(at: time) { return }
        if time - lastTargetTime > settings.gap {
            glide = (unfiltered(at: time), time)
        }
    }

    /// The position to draw at `time`.
    public mutating func position(at time: TimeInterval) -> CGPoint {
        let point = unfiltered(at: time)
        guard settings.filters else { return point }
        return CGPoint(x: filterX.filter(point.x, at: time), y: filterY.filter(point.y, at: time))
    }

    /// Puts the pointer at `point` at once, with no glide and no filter history. For example before a click,
    /// after a recenter, or when the real mouse moved.
    public mutating func snap(to point: CGPoint, at time: TimeInterval) {
        target = point
        lastTargetTime = time
        glide = nil
        filterX.reset()
        filterY.reset()
    }

    private func isGliding(at time: TimeInterval) -> Bool {
        guard let glide else { return false }
        // The tolerance lets a frame at the glide end show the target, in spite of rounding in the times.
        return time - glide.start < settings.glide - 1e-9
    }

    private func unfiltered(at time: TimeInterval) -> CGPoint {
        guard let target else { return .zero }
        guard let glide, isGliding(at: time) else { return target }
        let progress = max(0, time - glide.start) / settings.glide
        return CGPoint(
            x: glide.from.x + (target.x - glide.from.x) * progress,
            y: glide.from.y + (target.y - glide.from.y) * progress)
    }
}
