import CalmixCore
import SwiftUI

/// The graph is the editor: drag a node to change frequency and gain. Double-click empty space adds a band.
/// The live spectrum (post EQ) is drawn behind the curve.
struct EQGraphView: View {
    @Bindable var model: AppModel
    @State private var dragBandID: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gridFrequencies: [Double] = [50, 100, 200, 500, 1_000, 2_000, 5_000, 10_000]
    private static let curvePoints = EQResponse.logFrequencies(count: 220)

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                TimelineView(.animation(minimumInterval: reduceMotion ? 0.1 : 1.0 / 60, paused: !model.isPopoverOpen)) { _ in
                    Canvas { context, size in
                        drawSpectrum(context, size)
                    }
                }
                Canvas { context, size in
                    drawGrid(context, size)
                    drawSelectedBand(context, size)
                    drawCurve(context, size)
                    drawNodes(context, size)
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(size))
            .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { value in
                doubleClick(at: value.location, size: size)
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Equalizer curve")
            .accessibilityValue(accessibilitySummary)
        }
        .frame(height: Theme.graphHeight)
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: Theme.corner))
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(alignment: .topLeading) { headroomChip }
        .overlay(alignment: .topTrailing) { rangePicker }
    }

    // MARK: Mapping

    private func x(_ f: Double, _ w: CGFloat) -> CGFloat { CGFloat(Theme.position(of: f)) * w }

    private func frequency(atX x: CGFloat, _ w: CGFloat) -> Double {
        pow(10, log10(20) + 3 * Double(min(max(x / w, 0), 1)))
    }

    private func y(_ db: Double, _ h: CGFloat) -> CGFloat {
        let r = model.graphRange
        let inset: CGFloat = 14
        return inset + (h - 2 * inset) * CGFloat((r - min(max(db, -r), r)) / (2 * r))
    }

    private func gain(atY y: CGFloat, _ h: CGFloat) -> Double {
        let inset: CGFloat = 14
        let r = model.graphRange
        return r - Double((y - inset) / (h - 2 * inset)) * 2 * r
    }

    private func nodePoint(_ band: EQBand, _ size: CGSize) -> CGPoint {
        CGPoint(x: x(band.frequency, size.width), y: y(band.type.hasGain ? band.gain : 0, size.height))
    }

    // MARK: Drawing

    private func drawGrid(_ context: GraphicsContext, _ size: CGSize) {
        var grid = Path()
        for f in Self.gridFrequencies {
            let gx = x(f, size.width)
            grid.move(to: CGPoint(x: gx, y: 0)); grid.addLine(to: CGPoint(x: gx, y: size.height))
        }
        let step = model.graphRange / 2
        for db in stride(from: -model.graphRange, through: model.graphRange, by: step) where db != 0 {
            let gy = y(db, size.height)
            grid.move(to: CGPoint(x: 0, y: gy)); grid.addLine(to: CGPoint(x: size.width, y: gy))
        }
        context.stroke(grid, with: .color(.primary.opacity(0.07)), lineWidth: 1)
        var zero = Path()
        zero.move(to: CGPoint(x: 0, y: y(0, size.height))); zero.addLine(to: CGPoint(x: size.width, y: y(0, size.height)))
        context.stroke(zero, with: .color(.primary.opacity(0.18)), lineWidth: 1)
        for f in [100.0, 1_000, 10_000] {
            context.draw(Text(Format.frequency(f)).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary),
                         at: CGPoint(x: x(f, size.width), y: size.height - 7))
        }
        let label = Text("+\(Int(model.graphRange)) dB").font(.system(size: 9, design: .monospaced)).foregroundStyle(.tertiary)
        context.draw(label, at: CGPoint(x: size.width - 24, y: y(model.graphRange, size.height) + 10))
    }

    private func drawSpectrum(_ context: GraphicsContext, _ size: CGSize) {
        guard model.isPopoverOpen, case .running = model.audio.status else { return }
        model.spectrum.update(from: model.audio.engine, sampleRate: model.audio.device?.sampleRate ?? 48_000)
        let levels = model.spectrum.levels
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for (i, level) in levels.enumerated() {
            let px = size.width * CGFloat(i) / CGFloat(levels.count - 1)
            path.addLine(to: CGPoint(x: px, y: size.height * (1 - CGFloat(level) * 0.92)))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .linearGradient(Theme.rampGradient, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
        context.fill(path, with: .linearGradient(
            Gradient(colors: [.black.opacity(0.0), .black.opacity(0.55)]),
            startPoint: CGPoint(x: 0, y: size.height * 0.2), endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func curvePath(_ bands: [EQBand], _ size: CGSize) -> Path {
        let response = EQResponse.magnitudeDB(bands: bands, at: Self.curvePoints)
        var path = Path()
        for (i, f) in Self.curvePoints.enumerated() {
            let p = CGPoint(x: x(f, size.width), y: y(response[i], size.height))
            i == 0 ? path.move(to: p) : path.addLine(to: p)
        }
        return path
    }

    private func drawSelectedBand(_ context: GraphicsContext, _ size: CGSize) {
        guard let band = model.selectedBand, band.isEnabled else { return }
        var fill = curvePath([band], size)
        fill.addLine(to: CGPoint(x: size.width, y: y(0, size.height)))
        fill.addLine(to: CGPoint(x: 0, y: y(0, size.height)))
        fill.closeSubpath()
        context.fill(fill, with: .color(Theme.color(forFrequency: band.frequency).opacity(0.18)))
    }

    private func drawCurve(_ context: GraphicsContext, _ size: CGSize) {
        let path = curvePath(model.preset.bands, size)
        let shading = GraphicsContext.Shading.linearGradient(Theme.rampGradient, startPoint: .zero,
                                                             endPoint: CGPoint(x: size.width, y: 0))
        let dim = !model.isEnabled
        context.stroke(path, with: dim ? .color(.secondary) : shading,
                       style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
    }

    private func drawNodes(_ context: GraphicsContext, _ size: CGSize) {
        for (i, band) in model.preset.bands.enumerated() {
            let p = nodePoint(band, size)
            let selected = band.id == model.selectedBandID
            let radius: CGFloat = selected ? 8 : 6
            let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            let color = band.isEnabled ? Theme.color(forFrequency: band.frequency) : .gray
            if selected {
                context.fill(Path(ellipseIn: rect.insetBy(dx: -5, dy: -5)), with: .color(color.opacity(0.25)))
            }
            context.fill(Path(ellipseIn: rect), with: .color(color))
            context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.9)), lineWidth: 1.5)
            if selected {
                context.draw(Text("\(i + 1)").font(.system(size: 9, weight: .bold)).foregroundStyle(.white), at: p)
            }
        }
    }

    // MARK: Interaction

    private func dragGesture(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragBandID == nil {
                    let hit = model.preset.bands.min { a, b in
                        distance(nodePoint(a, size), value.startLocation) < distance(nodePoint(b, size), value.startLocation)
                    }
                    guard let hit, distance(nodePoint(hit, size), value.startLocation) < 16 else { return }
                    dragBandID = hit.id
                    model.selectedBandID = hit.id
                }
                guard let id = dragBandID, var band = model.preset.bands.first(where: { $0.id == id }) else { return }
                band.frequency = frequency(atX: value.location.x, size.width)
                if band.type.hasGain {
                    // Snap to 0 dB near the center line.
                    let g = gain(atY: value.location.y, size.height)
                    band.gain = abs(g) < model.graphRange * 0.03 ? 0 : (g * 10).rounded() / 10
                }
                model.update(band)
            }
            .onEnded { _ in dragBandID = nil }
    }

    private func doubleClick(at point: CGPoint, size: CGSize) {
        if let hit = model.preset.bands.first(where: { distance(nodePoint($0, size), point) < 16 }) {
            var band = hit
            band.gain = 0
            model.update(band)
        } else {
            model.addBand(frequency: frequency(atX: point.x, size.width), gain: gain(atY: point.y, size.height))
        }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    // MARK: Overlays

    private var headroomChip: some View {
        let headroom = EQResponse.automaticHeadroom(bands: model.preset.bands)
        return Text(headroom < 0 ? "Headroom \(String(format: "%.1f", headroom)) dB" : "Headroom 0 dB")
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(.thinMaterial, in: Capsule())
            .padding(8)
            .help("Calmix lowers the level by this amount, so boosts never clip.")
    }

    private var rangePicker: some View {
        Picker("Range", selection: $model.graphRange) {
            Text("±6").tag(6.0)
            Text("±12").tag(12.0)
            Text("±24").tag(24.0)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.mini)
        .frame(width: 110)
        .padding(6)
    }

    private var accessibilitySummary: String {
        model.preset.bands.enumerated().map { i, b in
            "Band \(i + 1): \(b.type.displayName), \(Format.frequencyWithUnit(b.frequency))"
                + (b.type.hasGain ? ", \(Format.gain(b.gain))" : "")
        }.joined(separator: "; ")
    }
}
