import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The user defaults keys of the iPhone app.
enum SettingsKey {
    static let sensitivity = "sensitivity"
}

/// The iPhone settings: appearance and motion sensitivity.
struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue
    @AppStorage(SettingsKey.sensitivity) private var sensitivity = MotionMapper.defaultSensitivity
    @Environment(\.dismiss) private var dismiss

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
    SettingsView()
}
