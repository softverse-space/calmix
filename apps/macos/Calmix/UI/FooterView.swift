import AppKit
import SwiftUI

/// Format and CPU line, Settings and the "…" menu (mockup `.ftr`).
struct FooterView: View {
    @Bindable var model: AppModel
    @State private var cpu = CPUMeter()
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: statLine)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Theme.label3)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                NSApp.activate()
                openSettings()
            } label: {
                Image(systemName: "gearshape").font(.system(size: 13))
            }
            .buttonStyle(IconButtonStyle())
            .help(Text("Settings… (⌘,)"))
            .accessibilityLabel(Text("Settings"))
            MenuButton(entries: moreMenu) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 24, height: 22)
                    .foregroundStyle(Theme.label2)
                    .contentShape(Rectangle())
            }
            .help(Text("More"))
            .accessibilityLabel(Text("More"))
        }
        .padding(.horizontal, 2)
        .padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
        .padding(.top, 10)
        .task(id: model.isPopoverOpen) {
            guard model.isPopoverOpen, model.previewState == nil else { cpu.reset(); return }
            while !Task.isCancelled {
                cpu.sample()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var statLine: String {
        var parts: [String] = []
        if let rate = model.displaySampleRate {
            parts.append(Format.number(rate / 1_000, digits: rate.truncatingRemainder(dividingBy: 1_000) == 0 ? 0 : 1) + " kHz")
            parts.append("32-bit")
        }
        if let percent = model.previewState?.cpuPercent ?? cpu.percent {
            parts.append("CPU " + Format.number(percent, digits: 1) + " %")
        }
        return parts.joined(separator: " · ")
    }

    private func moreMenu() -> [MenuEntry] {
        [
            .item(model.isEnabled ? String(localized: "Turn EQ Off") : String(localized: "Turn EQ On")) {
                model.isEnabled.toggle()
            },
            .item(String(localized: "Keep EQ On During Calls"), checked: model.keepEQDuringCalls) {
                model.keepEQDuringCalls.toggle()
            },
            .separator,
            .item(String(localized: "Settings…")) {
                NSApp.activate()
                openSettings()
            },
            .item(String(localized: "Check for Updates…"),
                  enabled: (NSApp.delegate as? AppDelegate)?.updates.canCheckForUpdates ?? false) {
                (NSApp.delegate as? AppDelegate)?.updates.checkForUpdates()
            },
            .item(String(localized: "About Calmix")) {
                NSApp.activate()
                NSApp.orderFrontStandardAboutPanel(nil)
            },
            .separator,
            .item(String(localized: "Quit Calmix")) { NSApp.terminate(nil) },
        ]
    }
}
