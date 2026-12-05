import MacRemoteKit
import UIKit

/// Plays the haptics of the gesture surface. The user can turn them off in Settings.
@MainActor final class Haptics {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let notification = UINotificationFeedbackGenerator()

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true
    }

    /// Prepares the generators, so that the first haptic has no delay.
    func prepare() {
        for generator in [light, medium, heavy, soft] { generator.prepare() }
        notification.prepare()
    }

    func play(_ haptic: Haptic) {
        guard isEnabled else { return }
        switch haptic {
        case .tick:
            light.impactOccurred()
        case .toolOn:
            medium.impactOccurred()
        case .double:
            medium.impactOccurred()
            Task { @MainActor [medium] in
                try? await Task.sleep(for: .milliseconds(80))
                medium.impactOccurred()
            }
        case .strong:
            heavy.impactOccurred()
        case .step:
            soft.impactOccurred(intensity: 0.5)
        case .failure:
            notification.notificationOccurred(.error)
        }
    }
}
