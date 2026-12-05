import MacRemoteKit
import SwiftUI

/// The button style of both apps: uppercase label text on a rounded fill.
public struct MRButtonStyle: ButtonStyle {
    public enum Kind: Sendable {
        /// Accent fill. For the main action of a screen.
        case primary
        /// Surface fill with a hairline. For other actions.
        case ghost
        /// Surface fill with a hairline, danger text. For actions that end something.
        case danger
    }

    private let kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    public init(_ kind: Kind) {
        self.kind = kind
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .mrLabelStyle()
            .foregroundStyle(foreground)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(background, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if kind != .primary {
                    RoundedRectangle(cornerRadius: 9).strokeBorder(Color.mr.line2, lineWidth: 1)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }

    private var foreground: Color {
        switch kind {
        case .primary: Color.mr.onAccent
        case .ghost: Color.mr.text2
        case .danger: Color.mr.danger
        }
    }

    private var background: Color {
        kind == .primary ? Color.mr.accent : Color.mr.surface
    }
}

extension View {
    /// A card: surface fill, a hairline border and rounded corners.
    public func mrCard(cornerRadius: CGFloat = 12) -> some View {
        background(Color.mr.surface, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.mr.line2, lineWidth: 1))
    }
}

/// A section label, for example `// PAIR WITH`. The text uses the accent, not the quiet step, because the quiet step
/// is too faint for small text on the light background.
public struct MRSectionLabel: View {
    /// The token of the label text.
    static let textToken: KeyPath<ThemeColors, RGB> = \.accent

    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text("// \(text)")
            .mrLabelStyle()
            .foregroundStyle(Color.mr.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }
}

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

/// A short status text in the label style, for example `LINK ● 9 MS`.
public struct StatusStrip: View {
    private let items: [String]

    public init(_ items: [String]) {
        self.items = items
    }

    public var body: some View {
        HStack {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 { Spacer() }
                Text(item)
            }
        }
        .mrLabelStyle()
        .foregroundStyle(Color.mr.text3)
    }
}
