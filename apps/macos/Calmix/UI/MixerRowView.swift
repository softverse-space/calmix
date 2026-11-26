import CalmixCore
import SwiftUI

/// One app in the mixer (mockup `.row`): icon, name, tag, percentage, volume slider with meter, mute.
/// Right-click opens the exclude menu (ADR-0004).
struct MixerRowView: View {
    @Bindable var model: AppModel
    let app: MixerApp
    @Environment(\.openSettings) private var openSettings

    private var percent: Int { Int((app.volume * 100).rounded()) }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 28, height: 28)
                .opacity(app.isMuted ? 0.5 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: app.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .opacity(app.isMuted ? 0.5 : 1)
                    if isInCall { liveTag } else if app.isExcluded { excludedTag }
                    Spacer(minLength: 4)
                    (app.isMuted ? Text("Muted") : Text(verbatim: "\(percent)%"))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.label3)
                        .fixedSize()
                }
                VolumeMeterSlider(volume: app.volume, level: app.level, isMuted: app.isMuted, isEnabled: !app.isExcluded) { v in
                    model.setVolume(v, for: app.id)
                }
                .accessibilityLabel(Text("\(app.name) volume"))
            }
            Button {
                model.setMuted(!app.isMuted, for: app.id)
            } label: {
                Image(systemName: app.isMuted ? "speaker.slash" : "speaker.wave.2")
                    .font(.system(size: 13))
                    .foregroundStyle(app.isMuted ? AnyShapeStyle(Theme.red) : AnyShapeStyle(Theme.label2))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(app.isMuted ? Text("Unmute \(app.name)") : Text("Mute \(app.name)"))
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .contentShape(Rectangle())
        .contextMenu { menu }
    }

    private var isInCall: Bool {
        guard app.isExcluded, case .callBypass(let callApp) = model.displayStatus else { return false }
        return callApp == app.name
    }

    private var liveTag: some View {
        HStack(spacing: 3) {
            PulsingDot()
            Text("In call · EQ off")
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(Theme.call)
        .padding(.leading, 4).padding(.trailing, 6).padding(.vertical, 1)
        .background(Theme.callTint, in: Capsule())
        .lineLimit(1)
        .fixedSize()
    }

    private var excludedTag: some View {
        HStack(spacing: 3) {
            Image(systemName: "checkmark.shield.fill").font(.system(size: 9))
            Text("Excluded · call-safe")
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(Theme.call)
        .padding(.leading, 4).padding(.trailing, 6).padding(.vertical, 1)
        .background(Theme.callTint, in: Capsule())
        .lineLimit(1)
        .fixedSize()
        .help(Text("\(app.name) audio skips the EQ."))
    }

    @ViewBuilder
    private var menu: some View {
        Text(verbatim: app.name)
        if let root = model.library.excludedApps.first(where: { r in app.processBundleIDs.contains { ExclusionRules.matches($0, root: r) } }) {
            Button { model.setExcluded(root, excluded: false) } label: { Text("Process with Calmix") }
        } else {
            Button { model.setExcluded(app.id, excluded: true) } label: { Text("Exclude from Processing (Call-Safe)") }
        }
        Button { model.setVolume(1, for: app.id) } label: { Text("Reset Volume") }
        Divider()
        Button { openSettings() } label: { Text("Manage Excluded Apps…") }
    }
}
