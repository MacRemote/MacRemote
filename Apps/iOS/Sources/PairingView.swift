import MacRemoteDesign
import SwiftUI

/// Pairs with one Mac: shows the code that the user compares on the Mac.
struct PairingView: View {
    @Environment(AppModel.self) private var model
    let macName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Button("Cancel") { model.cancelPairing() }
                    .mrLabelStyle()
                    .foregroundStyle(Color.mr.text2)
                    .frame(minHeight: 44)
                Spacer()
            }
            MRSectionLabel("pair with")
            Text(macName).font(.mrTitle).foregroundStyle(Color.mr.text)
            content
            Spacer()
        }
        .padding(20)
        .background(Color.mr.background.ignoresSafeArea())
    }

    @ViewBuilder private var content: some View {
        switch model.pairing.state {
        case .idle, .connecting:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Connecting…").foregroundStyle(Color.mr.text2)
            }
        case .waitingForMac:
            VStack(alignment: .leading, spacing: 10) {
                Text("On your Mac, open MacRemote and choose Pair New iPhone.")
                    .foregroundStyle(Color.mr.text)
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Waiting for the Mac…").font(.mrSmall).foregroundStyle(Color.mr.text2)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mrCard()
        case .showingCode(let code):
            VStack(spacing: 14) {
                Text(code)
                    .mrCodeStyle()
                    .foregroundStyle(Color.mr.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .mrCard()
                    .accessibilityLabel("Code \(code)")
                Text("Check that your Mac shows the same code, then click Allow on the Mac.")
                    .font(.mrSmall)
                    .foregroundStyle(Color.mr.text2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .paired(let name):
            HStack(spacing: 10) {
                StatusDot()
                Text("Paired with \(name). Connecting…").foregroundStyle(Color.mr.text)
            }
        case .failed(let reason):
            VStack(alignment: .leading, spacing: 12) {
                Text(reason).foregroundStyle(Color.mr.danger)
                Button("Try Again") { model.retryPairing() }
                    .buttonStyle(MRButtonStyle(.primary))
            }
        }
    }
}
