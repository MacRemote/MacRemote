import MacRemoteDesign
import SwiftUI

/// Explains why the app needs the local network, before iOS asks for it.
struct IntroView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer()
            Wordmark().frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                Text("Local Network").font(.headline)
                Text("MacRemote finds your Mac on the local network and talks to it directly.")
                Text("iOS asks for permission next. The connection stays between your iPhone and your Mac. No cloud.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: { model.finishIntro() }) {
                Text("Continue").font(.headline).frame(maxWidth: .infinity, minHeight: 34)
            }
            .mrProminentButton()
        }
        .padding(24)
        .background(Color(.systemBackground).ignoresSafeArea())
    }
}
