import CalmixCore
import SwiftUI

/// Apps that play audio now, with volume, meter and mute (mockup "APPS" section).
struct MixerView: View {
    @Bindable var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let apps = model.displayMixerApps
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Apps")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.55)
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.label3)
                if !apps.isEmpty {
                    Text("\(apps.count) active").font(.system(size: 11)).foregroundStyle(Theme.label3)
                }
                Spacer()
                // TODO: needs a model API that lists all audio apps, not only the playing ones.
                Button { openSettings() } label: { Text("Show all apps") }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.label2)
            }
            .padding(.horizontal, 2)

            Group {
                if apps.isEmpty {
                    empty
                } else {
                    VStack(spacing: 0) {
                        ForEach(apps) { app in
                            MixerRowView(model: model, app: app)
                                .overlay(alignment: .top) {
                                    if app.id != apps.first?.id {
                                        Rectangle().fill(Theme.separator).frame(height: 0.5).padding(.leading, 48).padding(.trailing, 10)
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 0.5)
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 4) {
            Image(systemName: "speaker.wave.2")
                .font(.system(size: 16))
                .foregroundStyle(Theme.label2)
                .frame(width: 40, height: 40)
                .background(Theme.fill2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.bottom, 4)
            Text("Nothing is playing").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.label)
            Text("Apps appear here while they make sound.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.label2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18).padding(.horizontal, 18)
    }
}
