import SwiftUI

/// One stroke of a mark.
public enum MarkStroke: Sendable {
    /// A frame stroke: two parallel lines, open at the ends.
    case double(Path)
    /// A detail stroke: one line with a dot at each end.
    case single(Path, start: CGPoint, end: CGPoint)

    public var path: Path {
        switch self {
        case .double(let path), .single(let path, _, _): path
        }
    }

    public var isDouble: Bool {
        if case .double = self { return true }
        return false
    }
}

/// The geometry of the wordmark and the Laser ring, in drawing units. The values come from the final mockup.
public enum MarkGeometry {
    public static let letterWidth: CGFloat = 64
    public static let letterHeight: CGFloat = 72
    public static let letterGap: CGFloat = 18
    public static let wordmarkText = "MACREMOTE"
    /// The space around the marks for the line thickness, in drawing units.
    public static let padding: CGFloat = 8

    public static var wordmarkWidth: CGFloat {
        let count = CGFloat(wordmarkText.count)
        return count * letterWidth + (count - 1) * letterGap
    }

    /// The strokes of one letter, with the origin at the top left of the letter.
    public static func letter(_ character: Character) -> [MarkStroke] {
        let w = letterWidth
        let h = w / 2
        switch character {
        case "M":
            return [
                frame(.init(x: 0, y: 72), .init(x: 0, y: 0)),
                frame(.init(x: w, y: 72), .init(x: w, y: 0)),
                detail([.init(x: w * 0.27, y: 10), .init(x: h, y: 34), .init(x: w * 0.73, y: 10)]),
            ]
        case "A":
            let top: CGFloat = 6
            let left: CGFloat = 2
            let peak = h - 5
            let barY: CGFloat = 46
            let barX = left + (peak - left) * (72 - barY) / (72 - top)
            return [
                frame(.init(x: left, y: 72), .init(x: peak, y: top)),
                frame(.init(x: w - peak, y: top), .init(x: w - left, y: 72)),
                detail([.init(x: barX + 9, y: barY), .init(x: w - barX - 9, y: barY)]),
            ]
        case "C":
            var path = Path()
            path.move(to: .init(x: w - 2, y: 2))
            path.addLine(to: .init(x: 18, y: 2))
            path.addQuadCurve(to: .init(x: 2, y: 18), control: .init(x: 2, y: 2))
            path.addLine(to: .init(x: 2, y: 54))
            path.addQuadCurve(to: .init(x: 18, y: 70), control: .init(x: 2, y: 70))
            path.addLine(to: .init(x: w - 2, y: 70))
            return [.double(path)]
        case "R":
            var bowl = Path()
            bowl.move(to: .init(x: 14, y: 0))
            bowl.addLine(to: .init(x: w - 16, y: 0))
            bowl.addQuadCurve(to: .init(x: w, y: 16), control: .init(x: w, y: 0))
            bowl.addLine(to: .init(x: w, y: 20))
            bowl.addQuadCurve(to: .init(x: w - 16, y: 36), control: .init(x: w, y: 36))
            bowl.addLine(to: .init(x: 14, y: 36))
            return [
                frame(.init(x: 0, y: 72), .init(x: 0, y: 0)),
                .single(bowl, start: .init(x: 14, y: 0), end: .init(x: 14, y: 36)),
                frame(.init(x: w - 18, y: 48), .init(x: w - 2, y: 72)),
            ]
        case "E":
            return [
                frame(.init(x: 0, y: 0), .init(x: 0, y: 72)),
                detail([.init(x: 14, y: 0), .init(x: w, y: 0)]),
                detail([.init(x: 14, y: 36), .init(x: w - 8, y: 36)]),
                detail([.init(x: 14, y: 72), .init(x: w, y: 72)]),
            ]
        case "O":
            var path = Path()
            path.move(to: .init(x: h + 4, y: 0))
            path.addLine(to: .init(x: w - 16, y: 0))
            path.addQuadCurve(to: .init(x: w, y: 16), control: .init(x: w, y: 0))
            path.addLine(to: .init(x: w, y: 56))
            path.addQuadCurve(to: .init(x: w - 16, y: 72), control: .init(x: w, y: 72))
            path.addLine(to: .init(x: 16, y: 72))
            path.addQuadCurve(to: .init(x: 0, y: 56), control: .init(x: 0, y: 72))
            path.addLine(to: .init(x: 0, y: 16))
            path.addQuadCurve(to: .init(x: 16, y: 0), control: .init(x: 0, y: 0))
            return [.double(path)]
        case "T":
            return [
                detail([.init(x: 0, y: 0), .init(x: w, y: 0)]),
                frame(.init(x: h, y: 14), .init(x: h, y: 72)),
            ]
        default:
            return []
        }
    }

    /// The center of the Laser ring.
    public static let laserRingCenter = CGPoint(x: 36, y: 36)

    /// The strokes of the Laser ring on a 72-unit box: the open ring first, then the line out through the gap.
    /// The center dot is not a stroke. Draw it at `laserRingCenter`.
    public static func laserRing() -> [MarkStroke] {
        // The ring is open from -70° to -20° (y points down), as the mockup's arc
        // from (62.3, 26.4) to (45.6, 9.7) with radius 28.
        var ring = Path()
        ring.addArc(
            center: laserRingCenter, radius: 28,
            startAngle: .degrees(-20), endAngle: .degrees(290), clockwise: false)
        let start = CGPoint(x: 50, y: 22)
        let end = CGPoint(x: 64, y: 8)
        return [.double(ring), detail([start, end])]
    }

    private static func frame(_ start: CGPoint, _ end: CGPoint) -> MarkStroke {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        return .double(path)
    }

    private static func detail(_ points: [CGPoint]) -> MarkStroke {
        var path = Path()
        path.addLines(points)
        return .single(path, start: points[0], end: points[points.count - 1])
    }
}
