import CalmixCore
import SwiftUI

/// The graph is the editor: drag a node to change frequency and gain. Double-click a node to reset its gain.
/// Double-click empty space to add a band. The live spectrum (post EQ) is drawn behind the curve.
struct EQGraphView: View {
    @Bindable var model: AppModel
    @State private var dragID: UUID?
    @State private var hoverID: UUID?
    @Environment(\.colorScheme) private var colorScheme

    private var isSimple: Bool { model.displayMode == .simple }
    private var range: Double { isSimple ? 12 : model.graphRange }

    var body: some View {
        let dark = colorScheme == .dark
        let bands = model.displayBands
        let active = model.isEQActive
        GeometryReader { geo in
            let g = GraphGeometry(size: geo.size, range: range)
            ZStack {
                SpectrumLayer(model: model, geometry: g, dark: dark)
                Canvas { context, _ in
                    GraphRenderer(geometry: g, bands: bands, dark: dark, active: active, isSimple: isSimple,
                                  selectedID: isSimple ? nil : model.selectedBandID,
                                  highlightedID: dragID ?? hoverID).draw(in: context)
                }
            }
            .saturation(active ? 1 : 0.15)
            .opacity(active ? 1 : 0.8)
            .contentShape(Rectangle())
            .gesture(dragGesture(g))
            .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { value in doubleClick(at: value.location, g) })
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hoverID = hit(point, g)?.id
                case .ended: hoverID = nil
                }
            }
            .pointerStyle(dragID != nil ? .grabActive : (hoverID != nil ? .grabIdle : nil))
            .overlay { tooltip(g, bands: bands) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Equalizer curve"))
            .accessibilityValue(Text(accessibilitySummary(bands)))
        }
        .frame(height: Theme.graphHeight)
        .background(Theme.graphBackground, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 0.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(alignment: .topLeading) { headroomChip.padding(.top, 7).padding(.leading, 9) }
        .overlay(alignment: .topTrailing) {
            if !isSimple { rangePicker.padding(.top, 5).padding(.trailing, 6) }
        }
    }

    // MARK: Interaction

    private func hit(_ point: CGPoint, _ g: GraphGeometry) -> EQBand? {
        let bands = model.displayBands
        let best = bands.min { a, b in distance(g.node(a), point) < distance(g.node(b), point) }
        guard let best, distance(g.node(best), point) < 16 else { return nil }
        return best
    }

    private func dragGesture(_ g: GraphGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragID == nil {
                    guard let band = hit(value.startLocation, g) else { return }
                    dragID = band.id
                    if !isSimple { model.selectedBandID = band.id }
                }
                guard let id = dragID else { return }
                var gain = g.gain(atY: value.location.y)
                if isSimple {
                    guard let i = model.displayBands.firstIndex(where: { $0.id == id }) else { return }
                    model.setDisplaySimpleGain(i, min(max(gain, -range), range))
                    return
                }
                guard var band = model.preset.bands.first(where: { $0.id == id }) else { return }
                band.frequency = g.frequency(atX: value.location.x)
                if band.type.hasGain {
                    if band.type != .bell { gain *= 2 }   // a shelf node sits at half its gain
                    // Snap to 0 dB near the centre line.
                    gain = abs(gain) < range * 0.03 ? 0 : (gain * 10).rounded() / 10
                    band.gain = min(max(gain, -range), range)
                }
                model.update(band)
            }
            .onEnded { _ in dragID = nil }
    }

    private func doubleClick(at point: CGPoint, _ g: GraphGeometry) {
        if let band = hit(point, g) {
            if isSimple {
                if let i = model.displayBands.firstIndex(where: { $0.id == band.id }) { model.setDisplaySimpleGain(i, 0) }
            } else {
                var b = band
                b.gain = 0
                model.update(b)
            }
        } else if !isSimple {
            let gain = (min(max(g.gain(atY: point.y), -range), range) * 10).rounded() / 10
            model.addBand(frequency: g.frequency(atX: point.x), gain: gain)
        }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    // MARK: Overlays

    @ViewBuilder
    private func tooltip(_ g: GraphGeometry, bands: [EQBand]) -> some View {
        if let id = dragID ?? hoverID, let band = bands.first(where: { $0.id == id }) {
            let p = g.node(band)
            Text(tooltipText(band))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.label)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Theme.menuBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.separator, lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.2), radius: 7, y: 4)
                .fixedSize()
                .position(x: min(max(p.x, 70), g.width - 70), y: max(p.y, 40) - 26)
                .allowsHitTesting(false)
        }
    }

    private func tooltipText(_ band: EQBand) -> AttributedString {
        var f = AttributedString(Format.frequencyWithUnit(band.frequency))
        f.font = .system(size: 11, weight: .semibold, design: .monospaced)
        if isSimple { return f + AttributedString(" · " + Format.gain(band.gain)) }
        let middle = band.type.hasGain ? Format.gain(band.gain) : String(localized: FilterTypeInfo(band.type).name)
        return f + AttributedString(" · \(middle) · Q \(Format.q(band.q))")
    }

    private var headroomChip: some View {
        let text: String
        if !model.isEnabled {
            text = String(localized: "Bypassed")
        } else if case .callBypass = model.displayStatus {
            text = String(localized: "Paused for call")
        } else {
            let headroom = EQResponse.automaticHeadroom(bands: model.displayBands.filter(\.isEnabled))
            text = headroom < -0.05
                ? String(localized: "Headroom \(Format.signed(headroom, digits: 1)) dB · auto")
                : String(localized: "Headroom 0 dB")
        }
        return Text(text)
            .font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(Theme.label2)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Theme.fill1, in: Capsule())
            .help(Text("Calmix lowers the level by this amount, so boosts never clip."))
    }

    private var rangePicker: some View {
        QuietSegmentedControl(values: [6.0, 12.0, 24.0], selection: $model.graphRange, height: 20, horizontalPadding: 6,
                              accessibilityLabel: Text("Graph range")) { value in
            Text(verbatim: "±\(Int(value))").font(.system(size: 10.5, weight: .medium))
        }
    }

    private func accessibilitySummary(_ bands: [EQBand]) -> String {
        bands.enumerated().map { i, b in
            String(localized: "Band \(i + 1): \(String(localized: FilterTypeInfo(b.type).name)), \(Format.frequencyWithUnit(b.frequency))")
                + (b.type.hasGain ? ", \(Format.gain(b.gain))" : "")
        }.joined(separator: "; ")
    }
}
