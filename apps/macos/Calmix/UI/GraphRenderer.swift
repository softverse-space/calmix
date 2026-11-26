import CalmixCore
import SwiftUI

/// Draws grid, selected band, total response and nodes (mockup `draw()`, steps 2–5).
struct GraphRenderer {
    let geometry: GraphGeometry
    let bands: [EQBand]
    let dark: Bool
    let active: Bool
    let isSimple: Bool
    let selectedID: UUID?
    let highlightedID: UUID?

    private static let curveFrequencies = EQResponse.logFrequencies(count: 300)
    private static let majorFrequencies: Set<Double> = [20, 50, 100, 200, 500, 1_000, 2_000, 5_000, 10_000, 20_000]
    private static let labelFrequencies: [Double] = [50, 100, 200, 500, 1_000, 2_000, 5_000, 10_000]

    private var g: GraphGeometry { geometry }

    func draw(in context: GraphicsContext) {
        drawGrid(context)
        var plot = context
        plot.clip(to: Path(g.plotRect))
        drawSelectedBand(plot)
        drawResponse(plot)
        drawNodes(context)
    }

    private var ramp: (Double) -> GraphicsContext.Shading {
        { opacity in
            .linearGradient(Theme.rampGradient(dark: dark, opacity: opacity), startPoint: .zero,
                            endPoint: CGPoint(x: g.width, y: 0))
        }
    }

    // MARK: Grid

    private func drawGrid(_ context: GraphicsContext) {
        var minor = Path(), major = Path()
        for decade in 1...4 {
            for m in 1...9 {
                let f = Double(m) * pow(10, Double(decade))
                guard f >= 20, f <= 20_000 else { continue }
                let x = g.x(f).rounded() + 0.5
                let top = CGPoint(x: x, y: GraphGeometry.topPadding - 4), bottom = CGPoint(x: x, y: g.height - GraphGeometry.bottomPadding)
                if Self.majorFrequencies.contains(f) {
                    major.move(to: top); major.addLine(to: bottom)
                } else {
                    minor.move(to: top); minor.addLine(to: bottom)
                }
            }
        }
        let step = g.range >= 24 ? 12.0 : (g.range >= 12 ? 6 : 3)
        for db in stride(from: -g.range, through: g.range, by: step) where db != 0 {
            let y = g.y(db).rounded() + 0.5
            major.move(to: CGPoint(x: 0, y: y)); major.addLine(to: CGPoint(x: g.width, y: y))
        }
        context.stroke(minor, with: .color(.gray.opacity(0.07)), lineWidth: 1)
        context.stroke(major, with: .color(Theme.grid(dark)), lineWidth: 1)
        var zero = Path()
        let y0 = g.y(0).rounded() + 0.5
        zero.move(to: CGPoint(x: 0, y: y0)); zero.addLine(to: CGPoint(x: g.width, y: y0))
        context.stroke(zero, with: .color(Theme.gridStrong(dark)), lineWidth: 1)

        let labelColor = Theme.label3.color(dark)
        let font = Font.system(size: 9.5, design: .monospaced)
        for f in Self.labelFrequencies {
            context.draw(Text(verbatim: Format.frequencyShort(f)).font(font).foregroundStyle(labelColor),
                         at: CGPoint(x: g.x(f), y: g.height - 3), anchor: .bottom)
        }
        for db in stride(from: -g.range + step, to: g.range, by: step) where db != 0 {
            context.draw(Text(verbatim: Format.signed(db, digits: 0)).font(font).foregroundStyle(labelColor),
                         at: CGPoint(x: g.width - 5, y: g.y(db) - 1), anchor: .bottomTrailing)
        }
    }

    // MARK: Curves

    private func responsePath(_ values: [Double], limit: Double) -> Path {
        var path = Path()
        for (i, f) in Self.curveFrequencies.enumerated() {
            let p = CGPoint(x: g.x(f), y: g.y(min(max(values[i], -limit), limit)))
            i == 0 ? path.move(to: p) : path.addLine(to: p)
        }
        return path
    }

    private func closedToZero(_ path: Path) -> Path {
        var p = path
        p.addLine(to: CGPoint(x: g.width, y: g.y(0)))
        p.addLine(to: CGPoint(x: 0, y: g.y(0)))
        p.closeSubpath()
        return p
    }

    private func drawSelectedBand(_ context: GraphicsContext) {
        guard !isSimple, active, let band = bands.first(where: { $0.id == selectedID }), band.isEnabled else { return }
        let values = EQResponse.magnitudeDB(bands: [band], at: Self.curveFrequencies)
        let line = responsePath(values, limit: g.range * 1.3)
        if band.type.hasGain {
            context.fill(closedToZero(line), with: .color(Theme.color(forFrequency: band.frequency, dark: dark, opacity: 0.16)))
        } else {
            // A cut: soft fade from 0 dB down to the plot bottom, no hard-edged blob.
            context.fill(closedToZero(line), with: .linearGradient(
                Gradient(colors: [Theme.color(forFrequency: band.frequency, dark: dark, opacity: 0.2),
                                  Theme.color(forFrequency: band.frequency, dark: dark, opacity: 0)]),
                startPoint: CGPoint(x: 0, y: g.y(0)), endPoint: CGPoint(x: 0, y: g.height - GraphGeometry.bottomPadding)))
        }
        context.stroke(line, with: .color(Theme.color(forFrequency: band.frequency, dark: dark, opacity: 0.55)), lineWidth: 1)
    }

    private func drawResponse(_ context: GraphicsContext) {
        let values = EQResponse.magnitudeDB(bands: bands.filter(\.isEnabled), at: Self.curveFrequencies)
        let line = responsePath(values, limit: g.range * 1.25)
        context.fill(closedToZero(line), with: ramp(active ? 0.10 : 0.03))
        if active {
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: dark ? .white.opacity(0.35) : .black.opacity(0.15), radius: 4))
                layer.stroke(line, with: ramp(1), style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
            }
        } else {
            context.stroke(line, with: .color(Theme.label3.color(dark)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        }
    }

    // MARK: Nodes

    private func drawNodes(_ context: GraphicsContext) {
        for (i, band) in bands.enumerated() {
            let p = g.node(band)
            let selected = band.id == selectedID
            let highlighted = band.id == highlightedID
            let radius: CGFloat = isSimple ? 4.5 : (selected ? 7.5 : (highlighted ? 6.5 : 5.5))
            let color = active ? Theme.color(forFrequency: band.frequency, dark: dark) : Theme.label3.color(dark)
            let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            if selected || (highlighted && !isSimple) {
                let halo = active ? Theme.color(forFrequency: band.frequency, dark: dark, opacity: 0.22) : .gray.opacity(0.15)
                context.fill(Path(ellipseIn: rect.insetBy(dx: -7, dy: -7)), with: .color(halo))
            }
            if band.isEnabled {
                context.fill(Path(ellipseIn: rect), with: .color(color))
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(dark ? 0.95 : 1)), lineWidth: 1.75)
            } else {
                context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.75)
            }
            if selected && !isSimple {
                context.draw(Text(verbatim: "\(i + 1)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white),
                             at: CGPoint(x: p.x, y: p.y + 0.5))
            }
        }
    }
}
