import MacRemoteDesign
import SwiftUI

/// The "Pair New iPhone" window. The pairing service runs only while this window is open.
struct PairingWindow: View {
    let service: PairingService
    let macName: String
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LaserRingMark().frame(width: 40, height: 40)
            content
        }
        .padding(24)
        .frame(width: 380, alignment: .leading)
        .onAppear { service.open() }
        .onDisappear { service.close() }
        .onChange(of: service.state) { _, state in
            guard case .paired = state else { return }
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                dismissWindow(id: PairingWindow.id)
            }
        }
    }

    static let id = "pairing"

    @ViewBuilder private var content: some View {
        switch service.state {
        case .idle, .waiting:
            Text("Pair New iPhone").font(.title3.bold())
            Text("On your iPhone, open MacRemote and choose \(macName).")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for iPhone").font(.callout).foregroundStyle(.secondary)
            }
            if case .waiting(let note?) = service.state {
                Text(note).font(.callout).foregroundStyle(.red)
            }
        case .request(let deviceName, let code):
            Text("Pairing Request").font(.title3.bold())
            Text("\(deviceName) wants to control this Mac.")
                .fixedSize(horizontal: false, vertical: true)
            Text(code)
                .font(.mr(34, weight: .medium))
                .monospacedDigit()
                .tracking(5)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text("Allow only if the iPhone shows the same code.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Spacer()
                // No default button: Return must not allow a pairing.
                Button("Don't Allow") { service.decide(allow: false) }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                Button("Allow") { service.decide(allow: true) }
                    .buttonStyle(.glassProminent)
            }
        case .confirming(let deviceName):
            Text("Pairing Request").font(.title3.bold())
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Finishing the pairing with \(deviceName)…").font(.callout).foregroundStyle(.secondary)
            }
        case .paired(let deviceName):
            Text("Paired").font(.title3.bold())
            Text("\(deviceName) can now control this Mac.")
        }
    }
}
