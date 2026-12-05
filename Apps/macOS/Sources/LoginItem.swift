import ServiceManagement

/// Opens MacRemote at login, with the system login items.
@MainActor enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// True when the user turned MacRemote off in the login items of System Settings. Only the user can turn it
    /// on again there.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Turns the login item on or off. Returns the error text when the system refuses.
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
