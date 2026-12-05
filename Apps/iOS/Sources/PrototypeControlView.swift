import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The prototype control screen. It tests the motion feel. It is not the MVP gesture surface.
struct PrototypeControlView: View {
    let client: RemoteClient
    @State private var streamer: MotionStreamer?
    @AppStorage(SettingsKey.sensitivity) private var sensitivity = MotionMapper.defaultSensitivity
    @State private var showsSettings = false
    // Resets to false also when the system cancels the gesture (Control Center, a call, the lock button).
    @GestureState private var isHolding = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                StatusDot()
                Text("Connected").foregroundStyle(Color.mr.text)
                Spacer()
                Button {
                    showsSettings = true
                } label: {
                    Image(systemName: "gearshape").foregroundStyle(Color.mr.text2)
                }
                .accessibilityLabel("Settings")
            }

            HStack(spacing: 8) {
                Button("Click") { client.send(.click(.left)) }
                    .buttonStyle(MRButtonStyle(.ghost))
                Button("Disconnect") { client.disconnect() }
                    .buttonStyle(MRButtonStyle(.danger))
            }

            surface

            HStack(spacing: 8) {
                Button {
                    client.send(.slide(.previous))
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .buttonStyle(MRButtonStyle(.ghost))
                Button {
                    client.send(.slide(.next))
                } label: {
                    Label("Next", systemImage: "chevron.right")
                }
                .buttonStyle(MRButtonStyle(.primary))
            }

            StatusStrip(["Link ●", "Prototype"])
        }
        .padding(16)
        .background(Color.mr.background.ignoresSafeArea())
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onChange(of: sensitivity) { _, newValue in streamer?.mapper.sensitivity = newValue }
        .onChange(of: isHolding) { _, holding in
            if holding { streamer?.begin() } else { streamer?.end() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { streamer?.end() }
        }
        .onAppear {
            let streamer = MotionStreamer { delta in
                client.send(.pointerDelta(dx: delta.dx, dy: delta.dy))
            }
            streamer.mapper.sensitivity = sensitivity
            streamer.start()
            self.streamer = streamer
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            streamer?.stop()
            streamer = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private var surface: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.mr.background2)
            DotGrid()
            CornerTicks()
            VStack(spacing: 6) {
                Text(isHolding ? "Moving" : "Hold to move")
                    .mrLabelStyle()
                    .foregroundStyle(isHolding ? Color.mr.accent : Color.mr.text3)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isHolding ? Color.mr.accent : Color.mr.line, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isHolding) { _, state, _ in state = true }
        )
    }
}
