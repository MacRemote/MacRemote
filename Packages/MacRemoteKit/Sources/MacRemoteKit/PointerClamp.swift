import CoreGraphics

/// Keeps the pointer on a display.
public enum PointerClamp {
    /// Returns `point` if it is on a display. Otherwise, returns the nearest point on the nearest display.
    ///
    /// Coordinates are global, with the origin at the top left (the `CGEvent` coordinate space).
    public static func clamp(_ point: CGPoint, to displays: [CGRect]) -> CGPoint {
        var best = point
        var bestDistance = CGFloat.infinity
        for display in displays where !display.isEmpty {
            let candidate = CGPoint(
                x: min(max(point.x, display.minX), display.maxX - 1),
                y: min(max(point.y, display.minY), display.maxY - 1)
            )
            let distance = hypot(candidate.x - point.x, candidate.y - point.y)
            if distance == 0 { return point }
            if distance < bestDistance {
                best = candidate
                bestDistance = distance
            }
        }
        return best
    }
}
