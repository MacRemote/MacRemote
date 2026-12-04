import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The Air Mouse screen: hold to move the cursor. Part 5 replaces it with the Air Mouse gestures.
struct PrototypeControlView: View {
    @Environment(AppModel.self) private var model
    @State private var streamer: MotionStreamer?
    @AppStorage(SettingsKey.sensitivity) private var sensitivity = MotionMapper.defaultSensitivity
    @State private var showsSettings = false
    // Resets to false also when the system cancels the gesture (Control Center, a call, the lock button).
    @GestureState private var isHolding = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var commandID: UInt32 = 0

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                StatusDot(color: model.client.isConnected ? Color.mr.accent : Color.mr.text3)
                Text(macName).foregroundStyle(Color.mr.text).lineLimit(1)
                Spacer()
                SettingsButton { showsSettings = true }
            }

            HStack(spacing: 8) {
                Button("Click") { send(.click(.left)) }
                    .buttonStyle(MRButtonStyle(.ghost))
                Button("Presenter") { model.setMode(.presenter) }
                    .buttonStyle(MRButtonStyle(.ghost))
            }

            surface
                .allowsHitTesting(model.client.isConnected)
                .overlay { SessionNotice(macName: macName) }

            HStack(spacing: 8) {
                Button {
                    send(.slide(.previous))
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .buttonStyle(MRButtonStyle(.ghost))
                Button {
                    send(.slide(.next))
                } label: {
                    Label("Next", systemImage: "chevron.right")
                }
                .buttonStyle(MRButtonStyle(.primary))
            }

            StatusStrip([model.client.isConnected ? "Link ●" : "Link ○", "Air Mouse"])
        }
        .padding(16)
        .background(Color.mr.background.ignoresSafeArea())
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onChange(of: sensitivity) { _, newValue in streamer?.mapper.sensitivity = newValue }
        .onChange(of: isHolding) { _, holding in
            if holding { streamer?.begin() } else { streamer?.end() }
        }
        .onChange(of: model.client.isConnected) { _, connected in
            if !connected { streamer?.end() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { streamer?.end() }
        }
        .onAppear {
            let streamer = MotionStreamer { delta in
                model.client.send(.pointerDelta(dx: delta.dx, dy: delta.dy))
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

    private func send(_ command: RemoteCommand) {
        commandID &+= 1
        model.client.send(.command(id: commandID, command))
    }

    private var macName: String { model.sessionMacName }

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
