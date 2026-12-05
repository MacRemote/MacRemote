import MacRemoteKit
import SwiftUI

/// Four corner marks, for the touch surface.
public struct CornerTicks: View {
    private let length: CGFloat
    private let inset: CGFloat

    public init(length: CGFloat = 11, inset: CGFloat = 8) {
        self.length = length
        self.inset = inset
    }

    public var body: some View {
        Canvas { context, size in
            let l = length
            let i = inset
            var path = Path()
            for (corner, dx, dy) in [
                (CGPoint(x: i, y: i), 1.0, 1.0),
                (CGPoint(x: size.width - i, y: i), -1.0, 1.0),
                (CGPoint(x: i, y: size.height - i), 1.0, -1.0),
                (CGPoint(x: size.width - i, y: size.height - i), -1.0, -1.0),
            ] {
                path.move(to: CGPoint(x: corner.x, y: corner.y + dy * l))
                path.addLine(to: corner)
                path.addLine(to: CGPoint(x: corner.x + dx * l, y: corner.y))
            }
            context.stroke(path, with: .color(Color.mr.accentQuiet), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A faint dot grid, for the touch surface.
public struct DotGrid: View {
    private let spacing: CGFloat

    public init(spacing: CGFloat = 22) {
        self.spacing = spacing
    }

    public var body: some View {
        Canvas { context, size in
            var dots = Path()
            var y = spacing / 2
            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5))
                    x += spacing
                }
                y += spacing
            }
            context.fill(dots, with: .color(Color.mr.accentQuiet.opacity(0.35)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The main action of a screen: a prominent glass button with the accent tint. The label uses the text color
    /// for an accent fill, because the light dark-mode accent makes white text hard to read.
    public func mrProminentButton() -> some View {
        buttonStyle(.glassProminent).foregroundStyle(Color.mr.onAccent)
    }
}

/// A small status dot.
public struct StatusDot: View {
    private let color: Color

    public init(color: Color = Color.mr.accent) {
        self.color = color
    }

    public var body: some View {
        Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true)
    }
}
