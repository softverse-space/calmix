import SwiftUI

/// The live spectrum behind the curve. 60 fps while the popover is open, 10 fps with Reduce Motion,
/// paused while the popover is closed (design direction §Spectrum).
struct SpectrumLayer: View {
    let model: AppModel
    let geometry: GraphGeometry
    let dark: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isLive: Bool {
        guard model.previewState == nil, model.isPopoverOpen, case .running = model.audio.status else { return false }
        return true
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.1 : nil, paused: !isLive)) { timeline in
            // `date` changes on each tick, so SwiftUI draws the canvas again on each frame.
            SpectrumCanvas(model: model, geometry: geometry, dark: dark, showPeaks: !reduceMotion,
                           isLive: isLive, date: timeline.date)
        }
    }
}

private struct SpectrumCanvas: View {
    let model: AppModel
    let geometry: GraphGeometry
    let dark: Bool
    let showPeaks: Bool
    let isLive: Bool
    let date: Date

    var body: some View {
        Canvas { context, _ in
            let analyzer = model.spectrum
            if isLive {
                analyzer.update(from: model.audio.engine, sampleRate: model.audio.device?.sampleRate ?? 48_000,
                                now: date.timeIntervalSinceReferenceDate)
            } else if model.previewState == nil {
                return
            }
            draw(levels: analyzer.levels, peaks: analyzer.peaks, in: context)
        }
    }

    private func draw(levels: [Float], peaks: [Float], in context: GraphicsContext) {
        let g = geometry
        let xs = SpectrumAnalyzer.binFrequencies.map { g.x($0) }
        let ys = levels.map { g.spectrumY($0) }
        let ramp = { (opacity: Double) -> GraphicsContext.Shading in
            .linearGradient(Theme.rampGradient(dark: dark, opacity: opacity), startPoint: .zero,
                            endPoint: CGPoint(x: g.width, y: 0))
        }

        // Fill: ramp colour, faded from top to bottom.
        let edge = smoothPath(xs, ys)
        var area = edge
        area.addLine(to: CGPoint(x: g.width, y: g.height))
        area.addLine(to: CGPoint(x: 0, y: g.height))
        area.addLine(to: CGPoint(x: 0, y: ys[0]))
        area.closeSubpath()
        context.drawLayer { layer in
            layer.fill(area, with: ramp(Theme.spectrumAlpha(dark)))
            layer.blendMode = .destinationIn
            layer.fill(Path(CGRect(origin: .zero, size: g.size)), with: .linearGradient(
                Gradient(colors: [.black, .black.opacity(0.15)]),
                startPoint: CGPoint(x: 0, y: GraphGeometry.topPadding), endPoint: CGPoint(x: 0, y: g.height)))
        }
        context.stroke(edge, with: ramp(0.45), lineWidth: 1)

        // Peak hold: small dots per bin.
        guard showPeaks else { return }
        var dots = Path()
        for (i, peak) in peaks.enumerated() where peak > GraphGeometry.spectrumBottom + 2 {
            dots.addRect(CGRect(x: xs[i] - 1, y: g.spectrumY(peak) - 0.6, width: 2, height: 1.2))
        }
        context.fill(dots, with: ramp(0.7))
    }

    /// A smooth line through the points: quadratic curves through the midpoints.
    private func smoothPath(_ xs: [CGFloat], _ ys: [CGFloat]) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: ys[0]))
        path.addLine(to: CGPoint(x: xs[0], y: ys[0]))
        for i in 1..<(xs.count - 1) {
            let mid = CGPoint(x: (xs[i] + xs[i + 1]) / 2, y: (ys[i] + ys[i + 1]) / 2)
            path.addQuadCurve(to: mid, control: CGPoint(x: xs[i], y: ys[i]))
        }
        path.addLine(to: CGPoint(x: xs[xs.count - 1], y: ys[ys.count - 1]))
        path.addLine(to: CGPoint(x: geometry.width, y: ys[ys.count - 1]))
        return path
    }
}
