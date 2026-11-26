import CalmixCore
import SwiftUI

struct PopoverView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacing) {
            HeaderView(model: model)
            StatusBanner(model: model)
            PresetBar(model: model)
            EQGraphView(model: model)
                .opacity(model.isEnabled ? 1 : 0.55)
            BandStrip(model: model)
            if let band = model.selectedBand {
                BandInspector(model: model, band: band)
            }
            MixerView(model: model)
            FooterView(model: model)
        }
        .padding(14)
        .frame(width: Theme.popoverWidth)
        .overlay(alignment: .top) { ToastView(text: model.toast) }
        .animation(.snappy(duration: 0.2), value: model.selectedBandID)
        .animation(.snappy(duration: 0.2), value: model.toast)
    }
}

// MARK: - Header

private struct HeaderView: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: MenuBarIcon.image(.on))
                .renderingMode(.template)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(LinearGradient(gradient: Theme.rampGradient, startPoint: .bottomLeading, endPoint: .topTrailing),
                            in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Calmix").font(.headline)
                if let device = model.audio.device {
                    Label(device.name, systemImage: device.systemImage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("No output device").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("Equalizer", isOn: $model.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .help(model.isEnabled ? "Turn the equalizer off" : "Turn the equalizer on")
        }
    }
}

// MARK: - Status

private struct StatusBanner: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.audio.status {
        case .callBypass(let app):
            banner(icon: "phone.fill", tint: .green,
                   title: "Call mode", detail: "EQ paused while \(app) uses the microphone.") {
                Button("Keep EQ on") { model.keepEQDuringCalls = true }.controlSize(.small)
            }
        case .failed(let message):
            banner(icon: "exclamationmark.triangle.fill", tint: .orange,
                   title: "Audio could not start", detail: message) {
                Button("Retry") { model.audio.rebuild(reason: "user retry") }.controlSize(.small)
            }
        case .notResponding:
            banner(icon: "exclamationmark.octagon.fill", tint: .red, title: "macOS audio does not respond",
                   detail: "Sound plays without Calmix. If it stays like this, run “sudo killall coreaudiod” in Terminal.") {
                EmptyView()
            }
        case .noDevice:
            banner(icon: "speaker.slash", tint: .secondary, title: "No output device", detail: "Connect speakers or headphones.") {
                EmptyView()
            }
        case .running, .off, .starting:
            if model.keepEQDuringCalls {
                banner(icon: "phone", tint: .secondary, title: "EQ stays on during calls", detail: "Call apps are still excluded.") {
                    Button("Pause in calls") { model.keepEQDuringCalls = false }.controlSize(.small)
                }
            }
        }
    }

    private func banner<Action: View>(icon: String, tint: Color, title: LocalizedStringKey, detail: String,
                                      @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            action()
        }
        .padding(10)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Presets

private struct PresetBar: View {
    @Bindable var model: AppModel
    @State private var askName = false
    @State private var newName = ""

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                Section("Built-in") {
                    ForEach(EQPreset.builtIn) { p in presetButton(p) }
                }
                if !model.library.userPresets.isEmpty {
                    Section("My presets") {
                        ForEach(model.library.userPresets) { p in presetButton(p) }
                    }
                }
                Divider()
                Button("Save") { model.saveCurrent() }.disabled(!model.hasUnsavedChanges)
                Button("Save as New Preset…") { newName = model.preset.name; askName = true }
                Button("Revert Changes") { model.revert() }.disabled(!model.hasUnsavedChanges)
                Button("Delete Preset", role: .destructive) { model.deleteCurrentPreset() }.disabled(model.preset.isBuiltIn)
            } label: {
                HStack {
                    Image(systemName: "slider.horizontal.3")
                    Text(model.preset.name).lineLimit(1)
                    if model.hasUnsavedChanges { Text("Edited").font(.caption2).foregroundStyle(.secondary) }
                }
            }
            .menuStyle(.button)
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            if model.isLinkedToDevice && !model.hasUnsavedChanges {
                Label("Linked", systemImage: "link")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Calmix loads this preset when \(model.audio.device?.name ?? "this device") becomes the output.")
            } else {
                Button {
                    model.linkToCurrentDevice()
                } label: {
                    Label("Use for this device", systemImage: "link.badge.plus")
                }
                .controlSize(.small)
                .disabled(model.audio.device == nil)
                .help("Save this preset and load it each time this output device is selected.")
            }
        }
        .alert("Save as New Preset", isPresented: $askName) {
            TextField("Name", text: $newName)
            Button("Save") { if !newName.isEmpty { model.saveAsNew(name: newName) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func presetButton(_ p: EQPreset) -> some View {
        Button {
            model.select(presetID: p.id)
        } label: {
            if p.id == model.preset.id { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
        }
    }
}

// MARK: - Band strip

private struct BandStrip: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.preset.bands) { band in
                            pill(band).id(band.id)
                        }
                    }
                }
                .onChange(of: model.selectedBandID) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                }
            }
            Text("\(model.preset.bands.count)/\(EQPreset.maxBands)")
                .font(Theme.mono).foregroundStyle(.tertiary)
            Button {
                model.addBand()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .disabled(model.preset.bands.count >= EQPreset.maxBands)
            .help(model.preset.bands.count >= EQPreset.maxBands ? "Max 16 bands" : "Add a band")
            .accessibilityLabel("Add band")
        }
    }

    private func pill(_ band: EQBand) -> some View {
        let selected = band.id == model.selectedBandID
        return Button {
            model.selectedBandID = band.id
        } label: {
            HStack(spacing: 4) {
                Circle().fill(Theme.color(forFrequency: band.frequency)).frame(width: 7, height: 7)
                Text(Format.frequency(band.frequency)).font(Theme.mono)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(selected ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.accentColor.opacity(0.7) : .clear))
            .opacity(band.isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Band \(Format.frequencyWithUnit(band.frequency)), \(band.type.displayName)")
    }
}

// MARK: - Footer and toast

private struct FooterView: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack {
            if let device = model.audio.device {
                Text("\(Int(device.sampleRate / 1_000)) kHz")
                if let latency = model.audio.latencyMilliseconds {
                    Text("·")
                    Text(String(format: "%.1f ms", latency)).help("Added latency")
                }
            }
            Spacer()
            SettingsLink { Image(systemName: "gearshape") }
                .buttonStyle(.borderless)
                .help("Settings")
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .buttonStyle(.borderless)
                .help("Quit Calmix. Sound plays without the equalizer.")
        }
        .font(Theme.mono)
        .foregroundStyle(.secondary)
    }
}

private struct ToastView: View {
    let text: String?

    var body: some View {
        if let text {
            Label(text, systemImage: "arrow.triangle.swap")
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(.regularMaterial, in: Capsule())
                .shadow(radius: 6, y: 2)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
