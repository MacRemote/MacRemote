import MacRemoteDesign
import SwiftUI

/// A notice over the surface while this iPhone cannot control the Mac: in use by another iPhone, or reconnecting.
struct SessionNotice: View {
    @Environment(AppModel.self) private var model
    let macName: String

    var body: some View {
        if case .inUse(let name) = model.client.status {
            notice("\(macName) is in use by \(name).", showsProgress: false)
        } else if model.isReconnecting || !model.client.isConnected {
            notice("Reconnecting…", showsProgress: true)
        }
    }

    private func notice(_ text: String, showsProgress: Bool) -> some View {
        VStack(spacing: 14) {
            if showsProgress { ProgressView() }
            Text(text).font(.body).multilineTextAlignment(.center)
            Button("Cancel") { model.disconnect() }
                // Not a glass button: the panel is glass already, and glass on glass is hard to read.
                .buttonStyle(.bordered)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A glass panel over the whole surface, in the surface shape. It also takes the touches that the surface
        // must not get.
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

extension AppModel {
    /// The name of the Mac of the session.
    var sessionMacName: String {
        if case .connected(let name) = client.status { return name }
        return paired.first { $0.id == targetMacID }?.name ?? "Mac"
    }
}
