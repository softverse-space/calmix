import AppKit
import CalmixCore

/// One app in the mixer. Helper processes are grouped under their parent app.
struct MixerApp: Identifiable, Equatable {
    /// Bundle ID of the app (the parent of its helpers). Key for volume and exclusion.
    let id: String
    let name: String
    let icon: NSImage
    /// Exact bundle IDs of the processes that play now (the app and its helpers).
    let processBundleIDs: [String]
    var isExcluded: Bool
    var volume: Double
    var isMuted: Bool
    /// Peak level 0…1 of this app before the EQ. Nil when the app has no own tap yet.
    var level: Float?

    static func == (a: MixerApp, b: MixerApp) -> Bool {
        a.id == b.id && a.isExcluded == b.isExcluded && a.volume == b.volume && a.isMuted == b.isMuted
            && a.level == b.level && a.processBundleIDs == b.processBundleIDs
    }

    /// Groups playing processes by parent app.
    static func group(_ processes: [AudioProcessInfo], appsOnly: Bool = false)
        -> [(appID: String, name: String, icon: NSImage, bundleIDs: [String])] {
        let regularApps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var order: [String] = []
        var groups: [String: (name: String, icon: NSImage, ids: Set<String>)] = [:]
        for p in processes where !p.bundleID.isEmpty {
            let parent = regularApps.first { app in
                guard let id = app.bundleIdentifier else { return false }
                return ExclusionRules.matches(p.bundleID, root: id)
            } ?? NSRunningApplication(processIdentifier: p.pid)
            // "Show all apps" lists real apps only, not system services such as CoreSpeech.
            if appsOnly, parent?.activationPolicy != .regular { continue }
            let appID = parent?.bundleIdentifier ?? p.bundleID
            if groups[appID] == nil {
                order.append(appID)
                groups[appID] = (parent?.localizedName ?? p.bundleID,
                                 parent?.icon ?? NSWorkspace.shared.icon(for: .application), [])
            }
            groups[appID]?.ids.insert(p.bundleID)
        }
        return order.compactMap { id in groups[id].map { (id, $0.name, $0.icon, $0.ids.sorted()) } }
    }
}
