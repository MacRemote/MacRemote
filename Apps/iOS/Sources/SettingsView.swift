import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The user defaults keys of the iPhone app.
enum SettingsKey {
    static let sensitivity = "sensitivity"
    static let haptics = "haptics"
    static let peerToPeer = "peerToPeer"
}

/// The iPhone settings: appearance, motion sensitivity, haptics and paired Macs.
struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue
    @AppStorage(SettingsKey.sensitivity) private var sensitivity = MotionMapper.defaultSensitivity
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.peerToPeer) private var peerToPeer = true
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Settings").font(.mrTitle).foregroundStyle(Color.mr.text)
                Spacer()
                Button("Done") { dismiss() }
                    .mrLabelStyle()
                    .foregroundStyle(Color.mr.accent)
            }

            VStack(alignment: .leading, spacing: 10) {
                MRSectionLabel("appearance")
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearancePreference.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 10) {
                MRSectionLabel("motion")
                HStack {
                    Text("Sensitivity").foregroundStyle(Color.mr.text2)
                    Spacer()
                    Text("\(Int((sensitivity * 100).rounded())) %")
                        .monospacedDigit()
                        .foregroundStyle(Color.mr.text)
                }
                Slider(value: $sensitivity, in: 0...1)
                Toggle("Haptics", isOn: $haptics)
                    .foregroundStyle(Color.mr.text2)
            }
            .padding(14)
            .mrCard()

            VStack(alignment: .leading, spacing: 10) {
                MRSectionLabel("connection")
                Toggle(PeerToPeerPolicy.settingTitle, isOn: $peerToPeer)
                    .foregroundStyle(Color.mr.text2)
                    .onChange(of: peerToPeer) { model.peerToPeerChanged() }
                Text(PeerToPeerPolicy.settingHelp)
                    .font(.mrSmall)
                    .foregroundStyle(Color.mr.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .mrCard()

            VStack(alignment: .leading, spacing: 10) {
                MRSectionLabel("paired macs")
                if model.paired.isEmpty {
                    Text("No Mac is paired.").font(.mrSmall).foregroundStyle(Color.mr.text3)
                }
                ForEach(model.paired) { record in
                    HStack {
                        Text(record.name).foregroundStyle(Color.mr.text).lineLimit(1)
                        Spacer()
                        if record.id == model.targetMacID {
                            Button("Disconnect") {
                                model.disconnect()
                                dismiss()
                            }
                            .mrLabelStyle()
                            .foregroundStyle(Color.mr.accent)
                            .frame(minHeight: 44)
                        }
                        Button("Forget") { model.forget(macID: record.id) }
                            .mrLabelStyle()
                            .foregroundStyle(Color.mr.danger)
                            .frame(minHeight: 44)
                    }
                }
            }
            .padding(14)
            .mrCard()

            Spacer()
        }
        .padding(20)
        .background(Color.mr.background.ignoresSafeArea())
    }
}

#Preview {
    SettingsView().environment(AppModel(store: MemoryPairingStore()))
}
