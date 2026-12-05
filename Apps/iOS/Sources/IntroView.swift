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
                MRSectionLabel("local network")
                Text("MacRemote finds your Mac on the local network and talks to it directly.")
                    .foregroundStyle(Color.mr.text)
                Text("iOS asks for permission next. The connection stays between your iPhone and your Mac. No cloud.")
                    .font(.mrSmall)
                    .foregroundStyle(Color.mr.text2)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Continue") { model.finishIntro() }
                .buttonStyle(MRButtonStyle(.primary))
        }
        .padding(24)
        .background(Color.mr.background.ignoresSafeArea())
    }
}
