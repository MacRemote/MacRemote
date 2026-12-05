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
        .font(.mrBody)
        .foregroundStyle(Color.mr.text)
        .padding(24)
        .frame(width: 380, alignment: .leading)
        .background(Color.mr.background)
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
            MRSectionLabel("pair new iphone")
            Text("On your iPhone, open MacRemote and choose \(macName).")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for iPhone").font(.mrSmall).foregroundStyle(Color.mr.text2)
            }
            if case .waiting(let note?) = service.state {
                Text(note).font(.mrSmall).foregroundStyle(Color.mr.danger)
            }
        case .request(let deviceName, let code):
            MRSectionLabel("pairing request")
            Text("\(deviceName) wants to control this Mac.")
                .fixedSize(horizontal: false, vertical: true)
            Text(code)
                .font(.mr(34, weight: .medium))
                .monospacedDigit()
                .tracking(5)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .mrCard()
            Text("Allow only if the iPhone shows the same code.")
                .font(.mrSmall)
                .foregroundStyle(Color.mr.text2)
            HStack(spacing: 10) {
                // No default button: Return must not allow a pairing.
                Button("Don't Allow") { service.decide(allow: false) }
                    .buttonStyle(MRButtonStyle(.ghost))
                Button("Allow") { service.decide(allow: true) }
                    .buttonStyle(MRButtonStyle(.primary))
            }
        case .paired(let deviceName):
            MRSectionLabel("paired")
            Text("\(deviceName) can now control this Mac.")
        }
    }
}
