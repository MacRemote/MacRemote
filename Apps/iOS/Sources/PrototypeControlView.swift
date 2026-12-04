import MacRemoteKit
import SwiftUI

/// The prototype control screen. It tests the motion feel. It is not the MVP gesture surface.
struct PrototypeControlView: View {
    let client: RemoteClient
    @State private var streamer: MotionStreamer?
    @State private var sensitivity = MotionMapper.defaultSensitivity
    // Resets to false also when the system cancels the gesture (Control Center, a call, the lock button).
    @GestureState private var isHolding = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label("Connected", systemImage: "circle.fill")
                    .foregroundStyle(.green)
                Spacer()
                Button("Disconnect") { client.disconnect() }
            }

            RoundedRectangle(cornerRadius: 28)
                .fill(isHolding ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.15))
                .overlay(Text(isHolding ? "Moving" : "Hold to move").font(.title2))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($isHolding) { _, state, _ in state = true }
                )

            Button {
                client.send(.click(.left))
            } label: {
                Label("Click", systemImage: "cursorarrow.click").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            HStack {
                Button {
                    client.send(.slide(.previous))
                } label: {
                    Label("Previous", systemImage: "chevron.left").frame(maxWidth: .infinity)
                }
                Button {
                    client.send(.slide(.next))
                } label: {
                    Label("Next", systemImage: "chevron.right").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            VStack(alignment: .leading) {
                Text("Sensitivity \(Int(sensitivity * 100)) %")
                Slider(value: $sensitivity, in: 0...1)
            }
        }
        .padding()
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
}
