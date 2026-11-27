import CalmixCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    var updates: UpdateController

    var body: some View {
        TabView {
            GeneralSettings(model: model, updates: updates).tabItem { Label("General", systemImage: "gearshape") }
            DeviceSettings(model: model).tabItem { Label("Devices", systemImage: "hifispeaker.2") }
            ExcludedAppsSettings(model: model).tabItem { Label("Excluded Apps", systemImage: "checkmark.shield") }
            AboutSettings(updates: updates).tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 520, height: 420)
    }
}

private struct GeneralSettings: View {
    @Bindable var model: AppModel
    @Bindable var updates: UpdateController
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Toggle("Equalizer on", isOn: $model.isEnabled)
            Toggle("Keep the EQ on during calls", isOn: $model.keepEQDuringCalls)
            Text("By default, Calmix pauses the EQ while an app uses the microphone. Call apps are never processed.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Open Calmix at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            Section("Updates") {
                if updates.isEnabled {
                    Toggle("Check for updates automatically", isOn: $updates.automaticallyChecks)
                    HStack {
                        if let last = updates.lastCheck {
                            Text("Last check: \(last.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Check for Updates…") { updates.checkForUpdates() }
                            .disabled(!updates.canCheckForUpdates)
                    }
                } else {
                    Text("This build does not update itself. Download new versions from GitHub.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// Version, links and license.
private struct AboutSettings: View {
    var updates: UpdateController

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return String(localized: "Version \(short) (\(build))")
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: AppIconArt.image(pixels: 256))
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            VStack(spacing: 3) {
                Text(verbatim: "Calmix").font(.title.weight(.semibold))
                Text(version).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Text("A free, open-source equalizer and app mixer for macOS. Safe in calls.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 360)
            HStack(spacing: 18) {
                Link("Website", destination: Links.website)
                Link("Source Code", destination: Links.repository)
                Link("Release Notes", destination: Links.releases)
                Link("Report an Issue", destination: Links.issues)
            }
            .font(.callout)
            if updates.isEnabled {
                Button("Check for Updates…") { updates.checkForUpdates() }
                    .disabled(!updates.canCheckForUpdates)
            }
            Spacer(minLength: 0)
            VStack(spacing: 3) {
                Text("Calmix sends no data. The only network request is the update check.")
                HStack(spacing: 4) {
                    Text(verbatim: "© 2026 Softverse, spol. s r. o. ·")
                    Link("Apache License 2.0", destination: Links.license)
                }
                Text("Uses Sparkle (MIT License).")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.top, 24).padding(.bottom, 16).padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DeviceSettings: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                if model.library.deviceLinks.isEmpty {
                    Text("No linked devices yet. Choose a preset in the popover and click “Use for this device”.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.library.deviceLinks, id: \.uid) { link in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(link.name)
                            if link.uid == model.audio.device?.uid {
                                Text("Current output").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Picker("Preset", selection: Binding(
                            get: { link.presetID },
                            set: { model.setLinkedPreset($0, forDevice: link.uid) })) {
                            ForEach(model.library.allPresets) { Text($0.name).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(width: 160)
                        Toggle("Auto-load", isOn: Binding(
                            get: { link.isEnabled },
                            set: { model.setLinkEnabled($0, forDevice: link.uid) }))
                        .toggleStyle(.switch).labelsHidden()
                        .help("Load this preset when the device becomes the output")
                    }
                }
            } header: {
                Text("Preset per output device")
            } footer: {
                Text("Devices without a link use the last preset. Virtual devices such as BlackHole are not listed.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ExcludedAppsSettings: View {
    @Bindable var model: AppModel
    @State private var newBundleID = ""

    var body: some View {
        Form {
            Section {
                ForEach(model.library.excludedApps, id: \.self) { id in
                    HStack {
                        Text(Self.displayName(id))
                        Text(id).font(.caption.monospaced()).foregroundStyle(.secondary)
                        Spacer()
                        Button { model.setExcluded(id, excluded: false) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(id)")
                    }
                }
                HStack {
                    TextField("Bundle ID, for example com.example.app", text: $newBundleID)
                    Button("Add") {
                        let id = newBundleID.trimmingCharacters(in: .whitespaces)
                        if !id.isEmpty { model.setExcluded(id, excluded: true) }
                        newBundleID = ""
                    }
                }
                Button("Restore Default Call Apps") {
                    for id in ExclusionRules.defaultCallApps { model.setExcluded(id, excluded: true) }
                }
            } header: {
                Text("Calmix never processes these apps")
            } footer: {
                Text("An entry also covers the app's helper processes. You can also right-click an app in the popover.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    static func displayName(_ bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path)
        }
        return bundleID
    }
}
