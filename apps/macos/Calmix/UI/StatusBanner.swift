import SwiftUI

/// Call mode and error banners (mockup `.banner`): a tinted card with a round icon, two lines and an action.
struct StatusBanner: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.displayStatus {
        case .callBypass(let app):
            banner(icon: "phone.fill", tint: Theme.call, background: Theme.callTint,
                   title: Text("Call in \(app)"),
                   detail: Text("EQ paused so voices sound natural. It resumes when the call ends.")) {
                Button { model.keepEQDuringCalls = true } label: { Text("Keep EQ on") }
                    .buttonStyle(QuietButtonStyle())
            }
        case .failed(let message):
            banner(icon: "exclamationmark.triangle.fill", tint: Theme.orange, background: Theme.orange.opacity(0.12),
                   title: Text("Audio could not start"), detail: Text(verbatim: message)) {
                Button { model.audio.rebuild(reason: "user retry") } label: { Text("Retry") }
                    .buttonStyle(QuietButtonStyle())
            }
        case .notResponding:
            banner(icon: "exclamationmark.octagon.fill", tint: Theme.red, background: Theme.red.opacity(0.12),
                   title: Text("macOS audio does not respond"),
                   detail: Text("Sound plays without Calmix. If it stays like this, run “sudo killall coreaudiod” in Terminal.")) {
                EmptyView()
            }
        case .noPermission:
            banner(icon: "lock.fill", tint: Theme.orange, background: Theme.orange.opacity(0.12),
                   title: Text("Calmix gets no sound"),
                   detail: Text("Sound plays without the EQ. Allow Calmix in System Settings → Privacy & Security → Screen & System Audio Recording.")) {
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") {
                        NSWorkspace.shared.open(url)
                    }
                } label: { Text("Open Settings") }
                    .buttonStyle(QuietButtonStyle())
            }
        case .noDevice:
            banner(icon: "speaker.slash.fill", tint: Theme.label3, background: Theme.fill1,
                   title: Text("No output device"), detail: Text("Connect speakers or headphones.")) {
                EmptyView()
            }
        case .running, .off, .starting:
            EmptyView()
        }
    }

    private func banner<Action: View>(icon: String, tint: AdaptiveColor, background: AdaptiveColor, title: Text, detail: Text,
                                      @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(tint, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                title.font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.label)
                detail.font(.system(size: 11)).foregroundStyle(Theme.label2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            action()
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(background, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(tint.opacity(0.4), lineWidth: 0.5)
        }
        .padding(.bottom, 10)
        .transition(.opacity.combined(with: .move(edge: .top)))
        .accessibilityElement(children: .combine)
    }
}
