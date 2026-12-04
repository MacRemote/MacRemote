import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The presenter screen: tap for the next slide, swipe to change slides, hold for the laser, slide up for the
/// spotlight and the lock, slide sideways to resize.
struct PresenterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.sensitivity) private var sensitivity = MotionMapper.defaultSensitivity
    @State private var controller: PresenterController?
    @State private var showsSettings = false

    var body: some View {
        VStack(spacing: 14) {
            statusLine
            topRow
            surface
                .allowsHitTesting(model.client.isConnected)
                .overlay { SessionNotice(macName: model.sessionMacName) }
            StatusStrip([linkText, "Presenter"])
        }
        .padding(16)
        .background(Color.mr.background.ignoresSafeArea())
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onAppear {
            let controller = PresenterController(client: model.client)
            controller.start(sensitivity: sensitivity)
            self.controller = controller
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            controller?.stop()
            controller = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: sensitivity) { _, value in controller?.setSensitivity(value) }
        .onChange(of: model.client.isConnected) { _, connected in
            controller?.connectionChanged(isConnected: connected)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller?.becameInactive() }
        }
    }

    // MARK: Parts

    private var statusLine: some View {
        HStack(spacing: 8) {
            StatusDot(color: model.client.isConnected ? Color.mr.accent : Color.mr.text3)
            Text(model.sessionMacName).foregroundStyle(Color.mr.text).lineLimit(1)
            Spacer()
            if let start = controller?.sessionStart {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    Text(Self.elapsed(from: start, to: context.date))
                        .monospacedDigit()
                        .foregroundStyle(Color.mr.text2)
                }
            }
            SettingsButton { showsSettings = true }
        }
    }

    private var topRow: some View {
        HStack(spacing: 8) {
            Button("Recenter") { controller?.send(.recenter) }
                .buttonStyle(MRButtonStyle(.ghost))
            Button("Black") { controller?.send(.blackScreen) }
                .buttonStyle(MRButtonStyle(.ghost))
            Button("Air Mouse") { model.setMode(.airMouse) }
                .buttonStyle(MRButtonStyle(.ghost))
        }
    }

    private var surface: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.mr.background2)
            DotGrid()
            CornerTicks()
            if let controller {
                PresenterSurface(controller: controller)
            }
            hintLayer
                .allowsHitTesting(false)
            if let banner = controller?.banner {
                VStack {
                    Text(banner)
                        .font(.mrSmall)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(Color.mr.danger, in: RoundedRectangle(cornerRadius: 10))
                    Spacer()
                }
                .padding(10)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(controller?.tool != nil ? Color.mr.accent : Color.mr.line, lineWidth: 1)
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
                    .mrLabelStyle()
                    .foregroundStyle(Color.mr.accent)
            } else {
                Text("Tap next · hold laser")
                    .mrLabelStyle()
                    .foregroundStyle(Color.mr.text3)
            }
        }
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
            Text("Slide sideways to resize").font(.mrSmall).foregroundStyle(Color.mr.text3)
        }
    }

    private func row(icon: String, text: String, active: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(text).mrLabelStyle()
        }
        .foregroundStyle(active ? Color.mr.accent : Color.mr.text3)
    }
}

/// The resize guide: smaller to the left, bigger to the right.
private struct SizeBar: View {
    let tool: PresenterTool

    var body: some View {
        VStack(spacing: 10) {
            Text("\(tool.title) size").mrLabelStyle().foregroundStyle(Color.mr.accent)
            HStack(spacing: 10) {
                Image(systemName: "minus")
                Capsule().fill(Color.mr.accent.opacity(0.5)).frame(width: 160, height: 4)
                Image(systemName: "plus")
            }
            .foregroundStyle(Color.mr.accent)
        }
    }
}
