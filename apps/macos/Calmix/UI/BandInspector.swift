import CalmixCore
import SwiftUI

/// One compact inspector instead of a slider per band. Plain-language filter names (design direction §Band inspector).
struct BandInspector: View {
    @Bindable var model: AppModel
    let band: EQBand
    @State private var showHelp = false

    private var index: Int { (model.preset.bands.firstIndex { $0.id == band.id } ?? 0) + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(Theme.color(forFrequency: band.frequency)).frame(width: 9, height: 9)
                Text("Band \(index)").font(.callout.weight(.semibold))
                Spacer()
                Toggle("Enabled", isOn: binding(\.isEnabled)).toggleStyle(.switch).controlSize(.mini).labelsHidden()
                    .help("Turn this band on or off")
                Button { model.removeBand(id: band.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .help("Delete band")
                    .accessibilityLabel("Delete band")
            }

            HStack(spacing: 6) {
                Picker("Filter type", selection: binding(\.type)) {
                    ForEach(FilterType.allCases, id: \.self) { type in
                        FilterGlyph(type: type).tag(type).help("\(type.displayName): \(type.help)")
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)
                Text(band.type.displayName).font(.caption.weight(.medium))
                Spacer(minLength: 0)
                Button { showHelp.toggle() } label: { Image(systemName: "questionmark.circle") }
                    .buttonStyle(.borderless)
                    .help("What do the filter types do?")
                    .popover(isPresented: $showHelp, arrowEdge: .bottom) { FilterHelp() }
            }
            Text(band.type.help).font(.caption).foregroundStyle(.secondary)

            ParameterRow(title: "Frequency", value: Format.frequencyWithUnit(band.frequency),
                         slider: Binding(get: { Theme.position(of: band.frequency) },
                                         set: { v in update { $0.frequency = pow(10, log10(20) + 3 * v) } }))
            if band.type.hasGain {
                ParameterRow(title: "Gain", value: Format.gain(band.gain),
                             slider: Binding(get: { (band.gain + 24) / 48 },
                                             set: { v in update { $0.gain = ((v * 48 - 24) * 10).rounded() / 10 } }))
            } else {
                HStack {
                    Text("Gain").font(.caption).foregroundStyle(.secondary).frame(width: 74, alignment: .leading)
                    Text("n/a · cut filters only remove").font(.caption).foregroundStyle(.tertiary)
                }
            }
            ParameterRow(title: qTitle, value: String(format: "%.2f", band.q),
                         slider: Binding(get: { log(band.q / 0.1) / log(180) },
                                         set: { v in update { $0.q = (0.1 * pow(180, v) * 100).rounded() / 100 } }))
        }
        .padding(12)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Theme.corner))
    }

    private var qTitle: LocalizedStringKey {
        switch band.type {
        case .bell: "Width (Q)"
        case .lowShelf, .highShelf: "Slope (Q)"
        case .lowCut, .highCut: "Resonance"
        }
    }

    private func update(_ change: (inout EQBand) -> Void) {
        var b = band
        change(&b)
        model.update(b)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<EQBand, T>) -> Binding<T> {
        Binding(get: { band[keyPath: keyPath] }, set: { value in
            var b = band
            b[keyPath: keyPath] = value
            model.update(b)
        })
    }
}

private struct ParameterRow: View {
    let title: LocalizedStringKey
    let value: String
    @Binding var slider: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.caption).foregroundStyle(.secondary).frame(width: 74, alignment: .leading)
            Slider(value: $slider, in: 0...1).controlSize(.small)
                .accessibilityLabel(Text(title))
                .accessibilityValue(value)
            Text(value).font(Theme.mono).frame(width: 70, alignment: .trailing)
        }
    }
}

/// Small drawing of a filter shape, used in the type picker and the help popover.
struct FilterGlyph: View {
    let type: FilterType
    var size = CGSize(width: 22, height: 12)

    var body: some View {
        Image(nsImage: Self.image(type, size: size))
            .renderingMode(.template)
            .accessibilityLabel(type.displayName)
    }

    static func image(_ type: FilterType, size: CGSize) -> NSImage {
        let image = NSImage(size: size, flipped: true) { r in
            let mid = r.midY, top = r.minY + 1.5, bottom = r.maxY - 1.5
            let p = NSBezierPath()
            p.lineWidth = 1.4
            p.lineCapStyle = .round
            switch type {
            case .lowCut:
                p.move(to: NSPoint(x: r.minX + 1, y: bottom))
                p.curve(to: NSPoint(x: r.midX, y: mid), controlPoint1: NSPoint(x: r.minX + 6, y: bottom),
                        controlPoint2: NSPoint(x: r.midX - 4, y: mid))
                p.line(to: NSPoint(x: r.maxX - 1, y: mid))
            case .highCut:
                p.move(to: NSPoint(x: r.minX + 1, y: mid))
                p.line(to: NSPoint(x: r.midX, y: mid))
                p.curve(to: NSPoint(x: r.maxX - 1, y: bottom), controlPoint1: NSPoint(x: r.midX + 4, y: mid),
                        controlPoint2: NSPoint(x: r.maxX - 6, y: bottom))
            case .lowShelf:
                p.move(to: NSPoint(x: r.minX + 1, y: top + 1))
                p.line(to: NSPoint(x: r.minX + 6, y: top + 1))
                p.curve(to: NSPoint(x: r.midX + 4, y: mid + 2), controlPoint1: NSPoint(x: r.midX - 2, y: top + 1),
                        controlPoint2: NSPoint(x: r.midX, y: mid + 2))
                p.line(to: NSPoint(x: r.maxX - 1, y: mid + 2))
            case .highShelf:
                p.move(to: NSPoint(x: r.minX + 1, y: mid + 2))
                p.line(to: NSPoint(x: r.midX - 4, y: mid + 2))
                p.curve(to: NSPoint(x: r.maxX - 6, y: top + 1), controlPoint1: NSPoint(x: r.midX, y: mid + 2),
                        controlPoint2: NSPoint(x: r.midX + 2, y: top + 1))
                p.line(to: NSPoint(x: r.maxX - 1, y: top + 1))
            case .bell:
                p.move(to: NSPoint(x: r.minX + 1, y: mid + 2))
                p.curve(to: NSPoint(x: r.midX, y: top), controlPoint1: NSPoint(x: r.midX - 4, y: mid + 2),
                        controlPoint2: NSPoint(x: r.midX - 3, y: top))
                p.curve(to: NSPoint(x: r.maxX - 1, y: mid + 2), controlPoint1: NSPoint(x: r.midX + 3, y: top),
                        controlPoint2: NSPoint(x: r.midX + 4, y: mid + 2))
            }
            NSColor.black.setStroke()
            p.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// "?" popover: what each filter type does, with a small drawing.
private struct FilterHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Filter types").font(.headline)
            ForEach(FilterType.allCases, id: \.self) { type in
                HStack(alignment: .top, spacing: 10) {
                    FilterGlyph(type: type, size: CGSize(width: 34, height: 18))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(type.displayName).font(.callout.weight(.semibold))
                        Text(type.help).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            Text("Frequency: where the filter works. Gain: how much it raises or lowers. Q: how narrow a bell is, or how steep a shelf or cut is.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 300)
    }
}
