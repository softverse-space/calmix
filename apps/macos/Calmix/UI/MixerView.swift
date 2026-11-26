import AppKit
import CalmixCore
import SwiftUI

/// Apps that play audio now. Right-click a row to exclude the app from processing (ADR-0004).
/// Per-app volume comes in the next step (per-process taps).
struct MixerView: View {
    @Bindable var model: AppModel

    private var rows: [MixerRow] {
        var seen = Set<String>()
        return model.audio.playingProcesses.compactMap { MixerRow(process: $0) }
            .filter { seen.insert($0.appID).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("APPS").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text("\(rows.count) playing").font(.caption2).foregroundStyle(.tertiary)
            }
            if rows.isEmpty {
                Text("No app plays audio now.")
                    .font(.caption).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        rowView(row)
                        if row.id != rows.last?.id { Divider().padding(.leading, 40) }
                    }
                }
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func rowView(_ row: MixerRow) -> some View {
        let excluded = ExclusionRules.isExcluded(row.bundleID, roots: model.library.excludedApps)
        return HStack(spacing: 10) {
            Image(nsImage: row.icon).resizable().frame(width: 22, height: 22).accessibilityHidden(true)
            Text(row.name).font(.callout).lineLimit(1)
            Spacer()
            if excluded {
                Label("Excluded · call-safe", systemImage: "checkmark.shield.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.green.opacity(0.12), in: Capsule())
            } else {
                Text("EQ").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .contentShape(Rectangle())
        .contextMenu {
            if let root = model.library.excludedApps.first(where: { ExclusionRules.matches(row.bundleID, root: $0) }) {
                Button("Process with Calmix") { model.setExcluded(root, excluded: false) }
            } else {
                Button("Exclude from Processing (Call-Safe)") { model.setExcluded(row.appID, excluded: true) }
            }
            SettingsLink { Text("Manage Excluded Apps…") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Open the context menu to exclude or include this app")
    }
}

/// One app in the mixer. Helper processes are shown as their parent app.
struct MixerRow: Identifiable {
    let id: String
    let appID: String
    let bundleID: String
    let name: String
    let icon: NSImage

    init?(process: AudioProcessInfo) {
        bundleID = process.bundleID
        let app = NSRunningApplication(processIdentifier: process.pid)
        // Map "com.google.Chrome.helper" to the running app "com.google.Chrome".
        let parent = NSWorkspace.shared.runningApplications.first { candidate in
            guard let id = candidate.bundleIdentifier, candidate.activationPolicy == .regular else { return false }
            return ExclusionRules.matches(process.bundleID, root: id)
        }
        let owner = parent ?? app
        appID = owner?.bundleIdentifier ?? process.bundleID
        id = appID
        name = owner?.localizedName ?? process.bundleID
        icon = owner?.icon ?? NSWorkspace.shared.icon(for: .application)
    }
}
