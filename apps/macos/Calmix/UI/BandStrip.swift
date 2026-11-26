import CalmixCore
import SwiftUI

/// Horizontal strip of band pills with faded edges, the band count and "+ Add" (mockup `.bands-row`).
struct BandStrip: View {
    @Bindable var model: AppModel
    @State private var fadeLeading = false
    @State private var fadeTrailing = false
    @Environment(\.colorScheme) private var colorScheme

    private var isFull: Bool { model.preset.bands.count >= EQPreset.maxBands }

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(Array(model.preset.bands.enumerated()), id: \.element.id) { i, band in
                            pill(band, index: i).id(band.id)
                        }
                    }
                }
                .scrollIndicators(.never)
                .onScrollGeometryChange(for: [Bool].self) { geo in
                    [geo.contentOffset.x > 2, geo.contentOffset.x + geo.containerSize.width < geo.contentSize.width - 2]
                } action: { _, fades in
                    fadeLeading = fades[0]
                    fadeTrailing = fades[1]
                }
                .mask(fadeMask)
                .onChange(of: model.selectedBandID) { _, id in
                    if let id { withAnimation(.snappy) { proxy.scrollTo(id) } }
                }
            }
            Text(verbatim: "\(model.preset.bands.count)/\(EQPreset.maxBands)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Theme.label3)
                .fixedSize()
            Button {
                addBandInWidestGap()
            } label: {
                Text("+ Add")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.label3)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Theme.fill1, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isFull)
            .opacity(isFull ? 0.45 : 1)
            .fixedSize()
            .help(isFull ? Text("Max \(EQPreset.maxBands) bands") : Text("Add band (or double-click the graph)"))
            .accessibilityLabel(Text("Add band"))
        }
    }

    private var fadeMask: some View {
        LinearGradient(stops: [
            .init(color: fadeLeading ? .clear : .black, location: 0),
            .init(color: .black, location: 0.15),
            .init(color: .black, location: 0.85),
            .init(color: fadeTrailing ? .clear : .black, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }

    private func pill(_ band: EQBand, index: Int) -> some View {
        let selected = band.id == model.selectedBandID
        let color = Theme.color(forFrequency: band.frequency, dark: colorScheme == .dark)
        return Button {
            model.selectedBandID = band.id
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(band.isEnabled ? color : .clear)
                    .overlay { Circle().strokeBorder(color, lineWidth: band.isEnabled ? 0 : 1.5) }
                    .frame(width: 8, height: 8)
                    .background { Circle().stroke(color.opacity(band.isEnabled ? 0.3 : 0), lineWidth: 3) }
                Text(verbatim: Format.frequencyShort(band.frequency))
                    .font(.system(size: 11, design: .monospaced))
            }
            .foregroundStyle(selected ? Theme.label : Theme.label2)
            .padding(.leading, 6).padding(.trailing, 7)
            .frame(height: 22)
            .background(selected ? AnyShapeStyle(color.opacity(0.2)) : AnyShapeStyle(Theme.fill1), in: Capsule())
            .overlay { Capsule().strokeBorder(color.opacity(selected ? 0.55 : 0), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Band \(index + 1), \(String(localized: FilterTypeInfo(band.type).name)), \(Format.frequencyWithUnit(band.frequency))"))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// Adds a band in the widest gap of the log axis (mockup behaviour).
    private func addBandInWidestGap() {
        let logs = ([20.0] + model.preset.bands.map(\.frequency) + [20_000]).map(log10).sorted()
        var gap = 0, width = 0.0
        for i in 0..<(logs.count - 1) where logs[i + 1] - logs[i] > width {
            width = logs[i + 1] - logs[i]
            gap = i
        }
        model.addBand(frequency: pow(10, (logs[gap] + logs[gap + 1]) / 2), gain: 0)
    }
}
