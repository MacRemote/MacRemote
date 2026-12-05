import MacRemoteDesign
import SwiftUI

/// Pairs with one Mac: shows the code that the user compares on the Mac.
struct PairingView: View {
    @Environment(AppModel.self) private var model
    let macName: String

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pair With").font(.subheadline).foregroundStyle(.secondary)
                    Text(macName).font(.title2.bold())
                }
                content
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.systemBackground).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancelPairing() }
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.pairing.state {
        case .idle, .connecting:
            HStack(spacing: 10) {
                ProgressView()
                Text("Connecting…").foregroundStyle(.secondary)
            }
        case .waitingForMac:
            VStack(alignment: .leading, spacing: 10) {
                Text("On your Mac, open MacRemote and choose Pair New iPhone.")
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Waiting for the Mac…").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        case .showingCode(let code):
            VStack(spacing: 14) {
                Text(code)
                    .mrCodeStyle()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityLabel("Code \(code)")
                Text("Check that your Mac shows the same code, then click Allow on the Mac.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .paired(let name):
            HStack(spacing: 10) {
                StatusDot()
                Text("Paired with \(name). Connecting…")
            }
        case .failed(let reason):
            VStack(alignment: .leading, spacing: 12) {
                Text(reason).foregroundStyle(.red)
                Button("Try Again") { model.retryPairing() }
                    .mrProminentButton()
            }
        }
    }
}
