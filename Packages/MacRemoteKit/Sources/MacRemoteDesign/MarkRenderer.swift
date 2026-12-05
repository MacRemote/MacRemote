import MacRemoteKit
import SwiftUI

/// How a mark is colored.
public enum MarkStyle: Sendable {
    /// Frame strokes in the accent's quiet step, detail strokes and dots in the accent.
    case color
    /// Everything in one color, with thicker lines. For the menu bar icon and the tinted app icon.
    case monochrome(Color)
}

extension MarkStyle {
    var isColor: Bool {
        if case .color = self { return true }
        return false
    }
}

/// Line sizes of a mark, in drawing units.
struct MarkLines {
    var line: CGFloat
    /// The distance from the center of a double stroke to each of its two lines.
    var offset: CGFloat
    var dot: CGFloat
}

extension ThemeColors {
    /// The theme for a color scheme.
    public static func forScheme(_ scheme: ColorScheme) -> ThemeColors {
        scheme == .dark ? .dark : .light
    }
}

enum MarkRenderer {
    /// Draws strokes. The colors come from the environment's color scheme, so a renderer that sets the scheme
    /// (for example the icon tool) gets the matching colors.
    static func draw(
        _ strokes: [MarkStroke], in context: inout GraphicsContext, style: MarkStyle, lines: MarkLines
    ) {
        let theme = ThemeColors.forScheme(context.environment.colorScheme)
        let frameColor: Color
        let detailColor: Color
        switch style {
        case .color:
            frameColor = Color(theme.accentQuiet)
            detailColor = Color(theme.accent)
        case .monochrome(let color):
            frameColor = color
            detailColor = color
        }
        for stroke in strokes {
            switch stroke {
            case .double(let path):
                // Two parallel lines: a wide stroke minus a narrower stroke on the same path.
                context.drawLayer { layer in
                    layer.stroke(
                        path, with: .color(frameColor),
                        style: StrokeStyle(lineWidth: 2 * lines.offset + lines.line, lineCap: .butt, lineJoin: .round))
                    layer.blendMode = .destinationOut
                    layer.stroke(
                        path, with: .color(.black),
                        style: StrokeStyle(lineWidth: 2 * lines.offset - lines.line, lineCap: .butt, lineJoin: .round))
                }
            case .single(let path, let start, let end):
                context.stroke(
                    path, with: .color(detailColor),
                    style: StrokeStyle(lineWidth: lines.line, lineCap: .round, lineJoin: .round))
                for point in [start, end] {
                    context.fill(dot(at: point, radius: lines.dot), with: .color(detailColor))
                }
            }
        }
    }

    static func dot(at point: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
    }

    /// Scales the context so that `content` (in drawing units) fits `size`, centered, with the aspect ratio kept.
    static func fit(_ content: CGRect, in size: CGSize, context: inout GraphicsContext) {
        let scale = min(size.width / content.width, size.height / content.height)
        context.translateBy(
            x: (size.width - content.width * scale) / 2, y: (size.height - content.height * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -content.minX, y: -content.minY)
    }
}

/// The MACREMOTE wordmark. It keeps its aspect ratio inside the frame that you give it.
public struct Wordmark: View {
    private let style: MarkStyle

    public init(style: MarkStyle = .color) {
        self.style = style
    }

    /// The width divided by the height, padding included.
    public static let aspectRatio =
        (MarkGeometry.wordmarkWidth + 2 * MarkGeometry.padding)
        / (MarkGeometry.letterHeight + 2 * MarkGeometry.padding)

    public var body: some View {
        Canvas { context, size in
            let pad = MarkGeometry.padding
            let content = CGRect(
                x: -pad, y: -pad, width: MarkGeometry.wordmarkWidth + 2 * pad,
                height: MarkGeometry.letterHeight + 2 * pad)
            MarkRenderer.fit(content, in: size, context: &context)
            let lines: MarkLines =
                switch style {
                case .color: MarkLines(line: 2.8, offset: 3.5, dot: 4.2)
                case .monochrome: MarkLines(line: 5.5, offset: 6.5, dot: 6)
                }
            for (index, character) in MarkGeometry.wordmarkText.enumerated() {
                var letterContext = context
                letterContext.translateBy(
                    x: CGFloat(index) * (MarkGeometry.letterWidth + MarkGeometry.letterGap), y: 0)
                MarkRenderer.draw(
                    MarkGeometry.letter(character), in: &letterContext, style: style, lines: lines)
            }
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .accessibilityLabel("MacRemote")
    }
}

/// The Laser ring mark: an open ring, a center dot, and a line out through the gap.
public struct LaserRingMark: View {
    /// The laser red of the glowing dot, in Display P3. It is more saturated than an sRGB red.
    static let laserRed = Color(.displayP3, red: 1, green: 0.13, blue: 0.1)
    /// The glow radius, as a multiple of the dot radius. The glow ends before the line through the gap starts.
    static let glowScale: CGFloat = 2.6

    private let style: MarkStyle
    private let filled: Bool
    private let glowingDot: Bool

    /// - Parameters:
    ///   - filled: `false` draws the center dot as an outline (for the menu bar while waiting).
    ///   - glowingDot: `true` draws the center dot as a red laser dot with a glow (for the app icon). It applies
    ///     only to the color style with a filled dot.
    public init(style: MarkStyle = .color, filled: Bool = true, glowingDot: Bool = false) {
        self.style = style
        self.filled = filled
        self.glowingDot = glowingDot
    }

    public var body: some View {
        Canvas { context, size in
            let pad = MarkGeometry.padding
            MarkRenderer.fit(
                CGRect(x: -pad, y: -pad, width: 72 + 2 * pad, height: 72 + 2 * pad), in: size, context: &context)
            let lines: MarkLines
            let centerRadius: CGFloat
            let centerColor: Color
            switch style {
            case .color:
                lines = MarkLines(line: 2.6, offset: 3.8, dot: 4)
                centerRadius = 7.5
                centerColor = Color(ThemeColors.forScheme(context.environment.colorScheme).accent)
            case .monochrome(let color):
                lines = MarkLines(line: 5.5, offset: 6.5, dot: 6)
                centerRadius = 9.5
                centerColor = color
            }
            let center = MarkGeometry.laserRingCenter
            let laser = glowingDot && filled && style.isColor
            if laser {
                // The glow goes under the strokes, so that the strokes stay sharp.
                let glowRadius = centerRadius * Self.glowScale
                context.fill(
                    MarkRenderer.dot(at: center, radius: glowRadius),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: Self.laserRed.opacity(0.75), location: 0),
                            .init(color: Self.laserRed.opacity(0.35), location: 0.4),
                            .init(color: Self.laserRed.opacity(0), location: 1),
                        ]), center: center, startRadius: 0, endRadius: glowRadius))
            }
            MarkRenderer.draw(MarkGeometry.laserRing(), in: &context, style: style, lines: lines)
            let dot = MarkRenderer.dot(at: center, radius: centerRadius)
            if laser {
                // A hot center that fades to the laser red at the edge.
                context.fill(
                    dot,
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: Color(.displayP3, red: 1, green: 0.85, blue: 0.82), location: 0),
                            .init(color: Self.laserRed, location: 0.75),
                        ]), center: center, startRadius: 0, endRadius: centerRadius))
            } else if filled {
                context.fill(dot, with: .color(centerColor))
            } else {
                // A thin, slightly larger ring, so that the hole stays visible at menu bar size.
                let width = lines.line * 0.6
                let ring = MarkRenderer.dot(at: MarkGeometry.laserRingCenter, radius: centerRadius + 1.5 - width / 2)
                context.stroke(ring, with: .color(centerColor), lineWidth: width)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("MacRemote")
    }
}
