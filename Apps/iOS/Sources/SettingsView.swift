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
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearancePreference.allCases, id: \.self) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section("Motion") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Sensitivity")
                            Spacer()
                            Text("\(Int((sensitivity * 100).rounded())) %")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $sensitivity, in: 0...1)
                    }
                    Toggle("Haptics", isOn: $haptics)
                }

                Section {
                    Toggle(PeerToPeerPolicy.settingTitle, isOn: $peerToPeer)
                        .onChange(of: peerToPeer) { model.peerToPeerChanged() }
                } header: {
                    Text("Connection")
                } footer: {
                    Text(PeerToPeerPolicy.settingHelp)
                }

                Section("Paired Macs") {
                    if model.paired.isEmpty {
                        Text("No Mac is paired.").foregroundStyle(.secondary)
                    }
                    ForEach(model.paired) { record in
                        HStack {
                            Text(record.name).lineLimit(1)
                            Spacer()
                            if record.id == model.targetMacID {
                                Button("Disconnect") {
                                    model.disconnect()
                                    dismiss()
                                }
                                .buttonStyle(.borderless)
                            }
                            Button("Forget", role: .destructive) { model.forget(macID: record.id) }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    SettingsView().environment(AppModel(store: MemoryPairingStore()))
}
