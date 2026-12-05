import AppKit
import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The content of the menu bar panel.
struct MenuPanel: View {
    let server: RemoteServer
    @State private var isAccessGranted = AccessibilityAccess.isGranted
    @State private var panelWindow = WindowReference()
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue
    @AppStorage(OverlayLookSettings.laserColorKey) private var laserColor = OverlayLookSettings.LaserColor.red
    @AppStorage(OverlayLookSettings.dimLevelKey) private var dimLevel = OverlayLookSettings.defaultDimLevel
    @State private var peerToPeer = PeerToPeerSetting.isOn
    @Environment(\.openWindow) private var openWindow

    private var tracker: PresentationTracker { server.tracker }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Wordmark()
                .frame(height: 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            statusSection
            divider
            targetSection
            divider
            lookSection
            if !isAccessGranted { accessRow }
            Text("Share the entire screen. A single shared window does not show the pointer.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            divider
            devicesSection
            divider
            settingsSection
            Button("Quit MacRemote") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.borderless)
                .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 320)
        .background(WindowReader(reference: panelWindow))
        .task {
            // Accessibility access and the screens change outside the app, so read them again while the panel shows.
            // The menu bar keeps this view alive after the panel closes, so the loop checks that the panel is
            // visible.
            while !Task.isCancelled {
                if panelWindow.isVisible {
                    isAccessGranted = AccessibilityAccess.isGranted
                    tracker.refresh()
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: Sections

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                StatusDot(color: statusColor)
                Text(statusText).font(.headline).lineLimit(2)
            }
            if let motionText {
                Text(motionText).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(server.standbyDevices) { device in
                Button("Switch to \(device.name)") { server.switchTo(deviceID: device.id) }
                    .buttonStyle(.glass)
            }
        }
    }

    private var motionText: String? {
        let links = server.motionLinks
        let names = [
            links.contains(.udp) ? "UDP" : nil,
            links.contains(.bluetooth) ? "Bluetooth" : nil,
            links.contains(.tcp) && !links.contains(.udp) ? "TCP (fallback)" : nil,
        ].compactMap(\.self)
        return names.isEmpty ? nil : "Motion: " + names.joined(separator: " + ")
    }

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("Overlay display") {
                Picker("Overlay display", selection: displayChoice) {
                    Text("Auto (\(autoDisplayName))").tag(DisplayChoice.auto)
                    ForEach(tracker.displays) { display in
                        Text(display.name).tag(DisplayChoice.display(display.id))
                    }
                    // A chosen display that is not connected keeps its row, so the picker does not show a blank.
                    if case .display(let id) = tracker.displayChoice, !tracker.displays.contains(where: { $0.id == id })
                    {
                        Text("Disconnected display").tag(DisplayChoice.display(id))
                    }
                }
            }
            row("Slide target") {
                Picker("Slide target", selection: targetChoice) {
                    Text("Auto (\(autoTargetName))").tag(TargetChoice.auto)
                    ForEach(targetApps) { app in
                        Text(app.name).tag(TargetChoice.app(bundleID: app.bundleID))
                    }
                }
            }
        }
    }

    private var lookSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Pointer Look")
            row("Laser color") {
                Picker("Laser color", selection: $laserColor) {
                    ForEach(OverlayLookSettings.LaserColor.allCases) { color in
                        Text(color.title).tag(color)
                    }
                }
            }
            row("Laser size") { sizePicker(.laser) }
            row("Spotlight size") { sizePicker(.spotlight) }
            row("Dim level") {
                Picker("Dim level", selection: $dimLevel) {
                    ForEach(OverlayLookSettings.dimLevels, id: \.self) { level in
                        Text("\(Int((level * 100).rounded())) %").tag(level)
                    }
                }
            }
        }
    }

    private var accessRow: some View {
        HStack {
            Label("Accessibility access is off", systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.red)
            Spacer()
            Button("Grant") { AccessibilityAccess.request() }
                .buttonStyle(.glassProminent)
                .fixedSize()
        }
        .padding(10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var devicesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Paired Devices")
            if server.pairedDevices.isEmpty {
                Text("No iPhone is paired.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(server.pairedDevices) { device in
                HStack {
                    Text(device.name).lineLimit(1)
                    Spacer()
                    Button("Remove", role: .destructive) { server.removePairing(deviceID: device.id) }
                        .buttonStyle(.borderless)
                }
            }
            Button("Pair New iPhone…") {
                openWindow(id: PairingWindow.id)
                NSApplication.shared.activate()
            }
            .buttonStyle(.glassProminent)
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearancePreference.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: appearance) { _, newValue in newValue.applyToApplication() }
            LoginItemToggle(title: "Open at Login")
            Toggle(
                PeerToPeerPolicy.settingTitle,
                isOn: Binding(
                    get: { peerToPeer },
                    set: {
                        peerToPeer = $0
                        server.setPeerToPeer($0)
                    }))
            Text(PeerToPeerPolicy.settingHelp)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Helpers

    private var divider: some View {
        Divider()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(.secondary)
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            control()
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
        }
    }

    private func sizePicker(_ tool: PresenterTool) -> some View {
        let level = server.presenterState.sizeLevel(tool)
        let isPreset = OverlayGeometry.presets.contains { $0.level == level }
        return Picker(
            "\(tool.rawValue) size",
            selection: Binding(get: { level }, set: { server.setSizeLevel(tool, to: $0) })
        ) {
            ForEach(OverlayGeometry.presets, id: \.level) { preset in
                Text(preset.name).tag(preset.level)
            }
            if !isPreset {
                Text("Custom").tag(level)
            }
        }
    }

    private var displayChoice: Binding<DisplayChoice> {
        Binding(get: { tracker.displayChoice }, set: { tracker.displayChoice = $0 })
    }

    private var targetChoice: Binding<TargetChoice> {
        Binding(get: { tracker.targetChoice }, set: { tracker.targetChoice = $0 })
    }

    private var autoDisplayName: String {
        guard tracker.displayChoice == .auto, let id = tracker.resolved?.displayID else { return "no display" }
        return tracker.displays.first { $0.id == id }?.name ?? "no display"
    }

    private var autoTargetName: String {
        guard tracker.targetChoice == .auto else { return "front app" }
        return tracker.resolved?.app?.name ?? "front app"
    }

    /// The running apps, and the chosen app also when it does not run.
    private var targetApps: [PresentationTracker.RunningApp] {
        var apps = tracker.runningApps
        if case .app(let bundleID) = tracker.targetChoice, !apps.contains(where: { $0.bundleID == bundleID }) {
            apps.append(
                PresentationTracker.RunningApp(bundleID: bundleID, name: "\(Self.appName(bundleID)) (not running)"))
        }
        return apps
    }

    /// The name of an installed app that does not run. The bundle ID is the fallback when the app is not found.
    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private var statusText: String {
        switch server.status {
        case .starting: "Starting…"
        case .waiting: "Waiting for iPhone"
        case .connected(let deviceName): "\(deviceName) · \(server.mode == .presenter ? "Presenter" : "Air Mouse")"
        case .failed(let reason): "Error: \(reason)"
        }
    }

    private var statusColor: Color {
        switch server.status {
        case .connected: Color.accentColor
        case .failed: Color.red
        case .starting, .waiting: Color.secondary
        }
    }
}
