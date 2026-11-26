import CalmixCore
import SwiftUI

/// Preset pop-up with link icon and "— Edited", the Simple | Advanced control, and the link line under it
/// (mockup `.toolbar` and `.link-line`).
struct PresetBar: View {
    @Bindable var model: AppModel
    @State private var askName = false
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                MenuButton(entries: presetMenu) { presetLabel }
                    .accessibilityLabel(Text("Preset"))
                    .accessibilityValue(Text(verbatim: model.preset.name))
                QuietSegmentedControl(values: [EQMode.simple, .advanced], selection: $model.displayMode,
                                      accessibilityLabel: Text("Editor mode")) { mode in
                    Text(mode == .simple ? "Simple" : "Advanced").font(.system(size: 12, weight: .medium))
                }
                .fixedSize()
            }
            linkLine
        }
        .alert(Text("Save as New Preset"), isPresented: $askName) {
            TextField(text: $newName) { Text("Name") }
            Button { if !newName.isEmpty { model.saveAsNew(name: newName) } } label: { Text("Save") }
            Button(role: .cancel) {} label: { Text("Cancel") }
        }
    }

    private var presetLabel: some View {
        HStack(spacing: 6) {
            Image(systemName: model.displayIsLinked ? "link" : "list.bullet")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.label2)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: model.preset.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.label)
                if model.hasUnsavedChanges {
                    Text("— Edited").font(.system(size: 11)).foregroundStyle(Theme.label3)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.label2)
        }
        .padding(.leading, 10).padding(.trailing, 8)
        .frame(height: 26)
        .frame(maxWidth: .infinity)
        .background(Theme.fill2, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var linkLine: some View {
        if let device = model.displayDeviceName {
            HStack(spacing: 5) {
                if model.displayIsLinked {
                    Image(systemName: "link").font(.system(size: 10.5, weight: .medium))
                    Text("Linked to \(device)").foregroundStyle(Theme.label2).lineLimit(1)
                } else {
                    Image(systemName: "link").font(.system(size: 10.5, weight: .medium)).opacity(0.6)
                    Text("Not linked to \(device)").foregroundStyle(Theme.label2).lineLimit(1)
                    Spacer(minLength: 4)
                    Button { model.linkToCurrentDevice() } label: { Text("Use for this device") }
                        .buttonStyle(QuietButtonStyle(height: 18, fontSize: 11))
                        .disabled(model.audio.device == nil)
                        .help(Text("Save this preset and load it each time this output device is selected."))
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.label3)
            .frame(minHeight: 18, alignment: .leading)
            .padding(.horizontal, 2)
            .padding(.bottom, 4)
        }
    }

    private func presetMenu() -> [MenuEntry] {
        var entries: [MenuEntry] = [.header(String(localized: "Built-in"))]
        entries += EQPreset.builtIn.map(presetEntry)
        if !model.library.userPresets.isEmpty {
            entries += [.separator, .header(String(localized: "My presets"))]
            entries += model.library.userPresets.map(presetEntry)
        }
        let deviceName = model.audio.device?.name
        entries += [
            .separator,
            .item(String(localized: "Use for This Device"), subtitle: deviceName, checked: model.isLinkedToDevice,
                  enabled: model.audio.device != nil) { model.linkToCurrentDevice() },
            .item(String(localized: "Save"), enabled: model.hasUnsavedChanges) { model.saveCurrent() },
            .item(String(localized: "Save as New Preset…")) {
                newName = model.preset.name
                askName = true
            },
            .item(String(localized: "Import AutoEQ Profile…")) { model.importAutoEQWithPanel() },
            .item(String(localized: "Revert Changes"), enabled: model.hasUnsavedChanges) { model.revert() },
            .item(String(localized: "Delete Preset"), enabled: !model.preset.isBuiltIn) { model.deleteCurrentPreset() },
        ]
        return entries
    }

    private func presetEntry(_ preset: EQPreset) -> MenuEntry {
        let linkedDevice = model.library.deviceLinks.first { $0.presetID == preset.id }?.name
        return .item(preset.name, subtitle: linkedDevice, checked: preset.id == model.preset.id) {
            model.select(presetID: preset.id)
            model.displayMode = .advanced
        }
    }
}
