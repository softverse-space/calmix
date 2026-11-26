import AppKit
import SwiftUI

/// App glyph, title, output device menu and the power switch (mockup `.hdr`).
struct HeaderView: View {
    @Bindable var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 10) {
            AppGlyph()
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Calmix").font(.system(size: 13, weight: .semibold)).tracking(-0.13)
                MenuButton(entries: deviceMenu) {
                    HStack(spacing: 4) {
                        Image(systemName: model.displayDeviceSymbol).font(.system(size: 10.5))
                        if let name = model.displayDeviceName {
                            Text(verbatim: name).lineLimit(1).truncationMode(.tail)
                        } else {
                            Text("No output device")
                        }
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold))
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.label2)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Output device"))
                .accessibilityValue(Text(verbatim: model.displayDeviceName ?? ""))
            }
            Spacer(minLength: 0)
            Toggle(isOn: $model.isEnabled) { Text("Calmix EQ") }
                .toggleStyle(.switch)
                .labelsHidden()
                .help(Text("Turn the EQ on or off"))
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    private func deviceMenu() -> [MenuEntry] {
        var entries: [MenuEntry] = [.header(String(localized: "Output"))]
        let current = model.audio.device?.uid
        for device in model.outputDevices where !device.isVirtual {
            entries.append(.item(device.name, checked: device.uid == current) { model.selectOutput(device) })
        }
        entries.append(.separator)
        entries.append(.item(String(localized: "Device Presets…")) {
            NSApp.activate()
            openSettings()
        })
        entries.append(.item(String(localized: "Sound Settings…")) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        })
        return entries
    }
}
