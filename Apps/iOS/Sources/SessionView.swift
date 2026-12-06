import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The session screen, in one of two modes.
///
/// - Presenter: tap for the next slide, swipe to change slides, hold for the laser, slide up for the spotlight and
///   the lock, slide sideways to resize.
/// - Air Mouse: hold to move the cursor, tap to click, double-tap to double click, slide up or down without a hold
///   to scroll, double-tap and hold to drag.
struct SessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.sensitivity) private var sensitivity = MotionMapper.defaultSensitivity
    @State private var controller: GestureController?
    @State private var showsSettings = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                statusLine
                topRow
            }
            // The rows stay readable at large text sizes, and the touch surface keeps most of the screen.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            surface
                .allowsHitTesting(model.client.isConnected)
                .overlay { SessionNotice(macName: model.sessionMacName) }
            linkLine
        }
        .padding(16)
        .background(Color(.systemBackground).ignoresSafeArea())
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onAppear {
            let controller = GestureController(
                client: model.client, mode: { [model] in model.mode }, modeChanged: { [model] in model.setMode($0) })
            controller.onSlide = { [model] in model.slideSent() }
            controller.start(sensitivity: sensitivity)
            self.controller = controller
        }
        .onDisappear {
            controller?.stop()
            controller = nil
        }
        .onChange(of: sensitivity) { _, value in controller?.setSensitivity(value) }
        .onChange(of: model.client.isConnected) { _, connected in
            let onStandby = if case .inUse = model.client.status { true } else { false }
            controller?.connectionChanged(isConnected: connected, onStandby: onStandby)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller?.becameInactive() }
        }
    }

    // MARK: Parts

    private var statusLine: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    StatusDot(color: model.client.isConnected ? Color.mr.accent : Color.secondary)
                    Text(model.sessionMacName).font(.headline).lineLimit(1)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .glassEffect(.regular, in: .capsule)
                Spacer(minLength: 0)
                if let start = model.sessionStart {
                    TimelineView(.periodic(from: start, by: 1)) { context in
                        Text(Self.elapsed(from: start, to: context.date))
                            .font(.mr(15, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .glassEffect(.regular, in: .capsule)
                }
                Button {
                    showsSettings = true
                } label: {
                    // A plain button hits only its content: the shape makes the whole 44-point circle hit.
                    Image(systemName: "gearshape").font(.body.weight(.medium)).frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Settings")
            }
        }
    }

    /// The action row. The titles show only when all three fit at their full size, for example not at large text
    /// sizes or on a narrow iPhone; else the row shows the icons. VoiceOver still reads the titles.
    private var topRow: some View {
        GlassEffectContainer(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                if !dynamicTypeSize.isAccessibilitySize { actionRow(iconOnly: false) }
                actionRow(iconOnly: true)
            }
        }
    }

    @ViewBuilder private func actionRow(iconOnly: Bool) -> some View {
        // The titles can shrink to 75 % (`actionLabel`); the row counts 85 % of their ideal width, which leaves room
        // for the button padding that does not shrink.
        EqualWidthRow(spacing: 8, idealScale: iconOnly ? 1 : 0.85) {
            actionButton("Recenter", systemImage: "scope", iconOnly: iconOnly) { controller?.send(.recenter) }
            switch model.mode {
            case .presenter:
                actionButton("Black", systemImage: "eye.slash", iconOnly: iconOnly) { controller?.send(.blackScreen) }
                actionButton("Air Mouse", systemImage: "cursorarrow.motionlines", iconOnly: iconOnly) {
                    switchMode(to: .airMouse)
                }
            case .airMouse:
                if controller?.rightClickArmed == true {
                    Button(action: { controller?.toggleRightClick() }) {
                        actionLabel("Right-click", systemImage: "contextualmenu.and.cursorarrow", iconOnly: iconOnly)
                    }
                    .mrProminentButton()
                    // VoiceOver says "Selected" while the next tap is a right-click.
                    .accessibilityAddTraits(.isSelected)
                } else {
                    actionButton("Right-click", systemImage: "contextualmenu.and.cursorarrow", iconOnly: iconOnly) {
                        controller?.toggleRightClick()
                    }
                }
                actionButton("Presenter", systemImage: "play.rectangle", iconOnly: iconOnly) {
                    switchMode(to: .presenter)
                }
            }
        }
    }

    private func actionButton(
        _ title: String, systemImage: String, iconOnly: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { actionLabel(title, systemImage: systemImage, iconOnly: iconOnly) }
            .buttonStyle(.glass)
    }

    private func actionLabel(_ title: String, systemImage: String, iconOnly: Bool) -> some View {
        Label(title, systemImage: systemImage)
            .labelStyle(ActionLabelStyle(iconOnly: iconOnly))
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, minHeight: 32)
    }

    /// The controller changes its engine first, so that a drag releases its button before the Mac changes mode.
    private func switchMode(to mode: RemoteMode) {
        if let controller { controller.setMode(mode) } else { model.setMode(mode) }
    }

    private var surface: some View {
        ZStack {
            Self.surfaceShape.fill(Color.mr.canvas)
            DotGrid()
            // Inset more than the corner radius needs, so the ticks clear the rounded corners.
            CornerTicks(inset: 14)
            if let controller {
                TouchSurface(controller: controller)
            }
            hintLayer
                .allowsHitTesting(false)
            if let banner = controller?.banner {
                VStack {
                    Label(banner, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .glassEffect(.regular.tint(.red), in: .capsule)
                    Spacer()
                }
                .padding(12)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .clipShape(Self.surfaceShape)
        .overlay(
            Self.surfaceShape
                .strokeBorder(controller?.tool != nil ? Color.mr.accent : Color(.separator), lineWidth: 1)
        )
        .animation(.easeOut(duration: 0.15), value: controller?.banner)
    }

    @ViewBuilder private var hintLayer: some View {
        switch controller?.hint {
        case .toolMap(let current, let locked):
            ToolMap(current: current, locked: locked)
        case .sizeBar(let tool):
            SizeBar(tool: tool)
        case nil:
            if let tool = controller?.tool, controller?.isLocked == true {
                Text("\(tool.title) locked · tap to turn off")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.mr.accent)
            } else if model.mode == .airMouse {
                if let activity = controller?.airActivity {
                    Text(activity == .moving ? "Moving · lift to stop" : "Dragging · lift to drop")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.mr.accent)
                } else if controller?.rightClickArmed == true {
                    Text("Tap to right-click").font(.subheadline.weight(.medium)).foregroundStyle(Color.mr.accent)
                } else {
                    Text("Hold to move · tap to click").font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                Text("Tap next · hold laser").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private static let surfaceShape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    /// The link and the mode in the brand font, for example `LINK ● 9 MS · PRESENTER`.
    private var linkLine: some View {
        Text("\(linkText) · \(model.mode == .presenter ? "Presenter" : "Air Mouse")")
            .font(.mr(11, weight: .medium))
            .textCase(.uppercase)
            .tracking(1)
            .foregroundStyle(.secondary)
            // Status text in one line: a second line would take height from the touch surface.
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var linkText: String {
        guard model.client.isConnected else { return "Link ○" }
        guard let roundTrip = controller?.lastRoundTrip else { return "Link ●" }
        return "Link ● \(Int((roundTrip / .milliseconds(1)).rounded())) ms"
    }

    static func elapsed(from start: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        let (hours, minutes, rest) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%02d:%02d", minutes, rest)
    }
}

/// A row of views with the same width. Its ideal width is the widest view times the count (times `idealScale` for
/// views that can shrink), so that `ViewThatFits` rejects the row when the longest title does not fit in its share.
private struct EqualWidthRow: Layout {
    let spacing: CGFloat
    let idealScale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let count = CGFloat(subviews.count)
        let ideal = (sizes.map(\.width).max() ?? 0) * idealScale * count + spacing * max(0, count - 1)
        return CGSize(width: proposal.width ?? ideal, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = CGFloat(subviews.count)
        let width = (bounds.width - spacing * max(0, count - 1)) / max(1, count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(index) * (width + spacing), y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height))
        }
    }
}

private struct ActionLabelStyle: LabelStyle {
    let iconOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            Label(configuration).labelStyle(.titleAndIcon)
        }
    }
}

extension PresenterTool {
    var title: String {
        switch self {
        case .laser: "Laser"
        case .spotlight: "Spotlight"
        }
    }
}

/// The tools on the vertical axis of a hold: the lock at the top, the spotlight above, the laser at the center.
private struct ToolMap: View {
    let current: PresenterTool
    let locked: Bool

    var body: some View {
        VStack(spacing: 18) {
            row(icon: locked ? "lock.fill" : "lock.open", text: "Lock", active: locked)
            row(icon: "circle.dashed", text: "Spotlight", active: current == .spotlight)
            row(icon: "smallcircle.filled.circle", text: "Laser", active: current == .laser)
            Text("Slide sideways to resize").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func row(icon: String, text: String, active: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(text).font(.subheadline.weight(.medium))
        }
        .foregroundStyle(active ? AnyShapeStyle(Color.mr.accent) : AnyShapeStyle(.secondary))
    }
}

/// The resize guide: smaller to the left, bigger to the right.
private struct SizeBar: View {
    let tool: PresenterTool

    var body: some View {
        VStack(spacing: 10) {
            Text("\(tool.title) size").font(.subheadline.weight(.medium)).foregroundStyle(Color.mr.accent)
            HStack(spacing: 10) {
                Image(systemName: "minus")
                Capsule().fill(Color.mr.accent.opacity(0.5)).frame(width: 160, height: 4)
                Image(systemName: "plus")
            }
            .foregroundStyle(Color.mr.accent)
        }
    }
}
