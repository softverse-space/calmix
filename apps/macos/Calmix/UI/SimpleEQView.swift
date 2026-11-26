import CalmixCore
import SwiftUI

/// Simple mode: a 10-band graphic EQ with vertical sliders and quick presets (mockup `.simple`).
struct SimpleEQView: View {
    @Bindable var model: AppModel

    /// Mockup order: Bass +, Vocal, Treble +, Flat.
    private var quickPresets: [(name: String, gains: [Double])] {
        let all = GraphicEQ.quickPresets
        return all.filter { $0.name != "Flat" } + all.filter { $0.name == "Flat" }
    }

    var body: some View {
        let gains = model.displaySimpleGains
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(GraphicEQ.frequencies.indices, id: \.self) { i in
                    GraphicSlider(frequency: GraphicEQ.frequencies[i], gain: i < gains.count ? gains[i] : 0) { db in
                        model.setDisplaySimpleGain(i, db)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 6) {
                ForEach(quickPresets, id: \.name) { preset in
                    Button { model.applyDisplayQuickPreset(preset.gains) } label: { Text(Self.title(preset.name)) }
                        .buttonStyle(QuietButtonStyle())
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 8).padding(.bottom, 6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 0.5)
        }
    }

    private static func title(_ name: String) -> LocalizedStringResource {
        switch name {
        case "Bass+": "Bass +"
        case "Treble+": "Treble +"
        case "Vocal": "Vocal"
        default: "Flat"
        }
    }
}
