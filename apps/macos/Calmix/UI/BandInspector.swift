import CalmixCore
import SwiftUI

/// One compact inspector for the selected band (mockup `.inspector`): type, plain-language name, help,
/// and three value boxes that you can drag, nudge with the arrow keys or type into.
struct BandInspector: View {
    @Bindable var model: AppModel
    let band: EQBand
    @State private var showHelp = false
    @Environment(\.colorScheme) private var colorScheme

    private var index: Int { (model.preset.bands.firstIndex { $0.id == band.id } ?? 0) + 1 }
    private var info: FilterTypeInfo { FilterTypeInfo(band.type) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow.padding(.bottom, 6)
            typeRow
            Text(info.description)
                .font(.system(size: 11))
                .foregroundStyle(Theme.label2)
                .frame(minHeight: 15, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 8)
            fields
        }
        .padding(.horizontal, 10)
        .padding(.top, 8).padding(.bottom, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 0.5)
        }
    }

    private var topRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(Theme.color(forFrequency: band.frequency, dark: colorScheme == .dark)).frame(width: 10, height: 10)
                Text("Band \(index)").font(.system(size: 12, weight: .semibold))
            }
            Spacer()
            Toggle(isOn: binding(\.isEnabled)) { Text("Band enabled") }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .help(Text("Turn this band on or off"))
            Button { model.removeBand(id: band.id) } label: {
                Image(systemName: "trash").font(.system(size: 12))
            }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut(.delete, modifiers: [])
            .help(Text("Remove band (⌫)"))
            .accessibilityLabel(Text("Remove band"))
        }
    }

    private var typeRow: some View {
        HStack(spacing: 8) {
            QuietSegmentedControl(values: FilterType.allCases, selection: typeBinding, height: 26, segmentWidth: 30,
                                  accessibilityLabel: Text("Filter type")) { type in
                FilterGlyph(type: type)
                    .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: 22, height: 12)
                    .help(Text("\(String(localized: FilterTypeInfo(type).name)) — \(String(localized: FilterTypeInfo(type).summary))"))
                    .accessibilityLabel(Text(FilterTypeInfo(type).name))
            }
            HStack(spacing: 3) {
                Text(info.name).font(.system(size: 12, weight: .semibold))
                Text(verbatim: "(\(String(localized: info.alias)))").font(.system(size: 12)).foregroundStyle(Theme.label3)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Button { showHelp.toggle() } label: {
                Text(verbatim: "?")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(showHelp ? Theme.label : Theme.label2)
                    .frame(width: 18, height: 18)
                    .background(showHelp ? Theme.fill3 : Theme.fill2, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(Text("What do the filter types do?"))
            .accessibilityLabel(Text("What do the filter types do?"))
            .popover(isPresented: $showHelp, arrowEdge: .bottom) { FilterHelp(current: band.type) }
        }
    }

    private var fields: some View {
        HStack(spacing: 6) {
            ValueBox(title: "Frequency", value: Format.frequencyWithUnit(band.frequency),
                     editText: Format.number(band.frequency.rounded(), digits: 0),
                     onScrub: { d in update { $0.frequency *= pow(2, d / 60) } },
                     onStep: { s in update { $0.frequency *= pow(2, Double(s) / 12) } },
                     onCommit: { t in if let v = Self.parse(t) { update { $0.frequency = v } } })
                .frame(width: 129)   // mockup grid: 1.25fr 1fr 1fr
            if band.type.hasGain {
                ValueBox(title: "Gain", value: Format.gain(band.gain), editText: Format.number(band.gain, digits: 1),
                         onScrub: { d in update { $0.gain = (($0.gain + d * 0.05) * 10).rounded() / 10 } },
                         onStep: { s in update { $0.gain += 0.5 * Double(s) } },
                         onCommit: { t in if let v = Self.parse(t, allowKilo: false) { update { $0.gain = v } } })
            } else {
                // Cut filters have no gain. The second box sets the slope (12–48 dB/oct).
                ValueBox(title: "Slope", value: String(localized: "\(band.cutSlope) dB/oct"),
                         hint: band.cutStages > 1 ? String(localized: "steep") : nil,
                         editText: String(band.cutSlope),
                         onScrub: { d in update { $0.cutStages = min(max(1 + Int((Double($0.cutStages - 1) * 30 + d) / 30), 1), 4) } },
                         onStep: { s in update { $0.cutStages = min(max($0.cutStages + s, 1), 4) } },
                         onCommit: { t in
                             if let v = Self.parse(t, allowKilo: false) { update { $0.cutStages = min(max(Int((v / 12).rounded()), 1), 4) } }
                         })
                    .help(Text("How fast the filter removes sound past the frequency: 12, 24, 36 or 48 dB per octave."))
            }
            if !band.type.hasGain, band.cutStages > 1 {
                ValueBox(title: info.qTitle, value: "—", hint: String(localized: "Butterworth"), isAvailable: false)
                    .help(Text("Steep cut filters use a fixed Butterworth shape. Resonance works only at 12 dB/oct."))
            } else {
            ValueBox(title: info.qTitle, value: Format.q(band.q), hint: String(localized: info.qHint(band.q)),
                     editText: Format.q(band.q),
                     onScrub: { d in update { $0.q *= exp(d * 0.01) } },
                     onStep: { s in update { $0.q *= pow(1.12, Double(s)) } },
                     onCommit: { t in if let v = Self.parse(t, allowKilo: false) { update { $0.q = v } } })
            }
        }
    }

    // MARK: Helpers

    private var typeBinding: Binding<FilterType> {
        Binding(get: { band.type }, set: { type in
            update {
                $0.type = type
                if type == .lowShelf || type == .highShelf { $0.q = min($0.q, 1.2) }
            }
        })
    }

    private func update(_ change: (inout EQBand) -> Void) {
        var b = band
        change(&b)
        let range = model.graphRange
        b.gain = min(max(b.gain, -range), range)
        model.update(b)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<EQBand, T>) -> Binding<T> {
        Binding(get: { band[keyPath: keyPath] }, set: { value in update { $0[keyPath: keyPath] = value } })
    }

    /// Reads "1.2k", "1,2 kHz", "−3", "420 Hz".
    static func parse(_ text: String, allowKilo: Bool = true) -> Double? {
        let lower = text.lowercased().replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "\u{2212}", with: "-")
        let number = lower.filter { "0123456789.-+".contains($0) }
        guard var value = Double(number) else { return nil }
        if allowKilo, lower.contains("k") { value *= 1_000 }
        return value
    }
}
