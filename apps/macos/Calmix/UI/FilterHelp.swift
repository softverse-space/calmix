import CalmixCore
import SwiftUI

/// "?" popover: what each filter type does, with a mini graph from the real filter maths (mockup `.help-pop`).
struct FilterHelp: View {
    let current: FilterType?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Filter types").font(.system(size: 12, weight: .semibold)).padding(.bottom, 4)
            ForEach(FilterType.allCases, id: \.self) { type in
                let info = FilterTypeInfo(type)
                HStack(spacing: 8) {
                    MiniResponse(type: type)
                        .frame(width: 76, height: 30)
                        .background(Theme.graphBackground, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Text(info.name).font(.system(size: 11.5, weight: .semibold))
                            Text(verbatim: "(\(String(localized: info.alias)))").font(.system(size: 11.5)).foregroundStyle(Theme.label3)
                        }
                        Text(info.summary).font(.system(size: 10.5)).foregroundStyle(Theme.label2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(4)
                .background(type == current ? AnyShapeStyle(Theme.fill2) : AnyShapeStyle(.clear),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityElement(children: .combine)
            }
            Divider().padding(.vertical, 4)
            Text("Dashed line = cut instead of boost. **Width (Q)**: a high value is narrow, a low value is wide. **Slope**: how steep the edge is. Cut filters have no gain.")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.label3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(width: 300)
    }
}

/// The response of one filter type at 1 kHz: solid for a boost, dashed for a cut.
private struct MiniResponse: View {
    let type: FilterType
    @Environment(\.colorScheme) private var colorScheme

    private static let frequencies = EQResponse.logFrequencies(count: 61)

    var body: some View {
        Canvas { context, size in
            let mid: CGFloat = 13
            var zero = Path()
            zero.move(to: CGPoint(x: 0, y: mid)); zero.addLine(to: CGPoint(x: size.width, y: mid))
            context.stroke(zero, with: .color(Theme.gridStrong(colorScheme == .dark)), lineWidth: 1)
            var marker = Path()
            let x1k = CGFloat(Theme.position(of: 1_000)) * size.width
            marker.move(to: CGPoint(x: x1k, y: 2)); marker.addLine(to: CGPoint(x: x1k, y: size.height - 2))
            context.stroke(marker, with: .color(Theme.label4.color(colorScheme == .dark)), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            let accent = Theme.accent.color(colorScheme == .dark)
            if type.hasGain {
                context.stroke(path(gain: -6, size: size, mid: mid), with: .color(accent.opacity(0.6)),
                               style: StrokeStyle(lineWidth: 1.3, dash: [3, 2]))
            }
            context.stroke(path(gain: type.hasGain ? 6 : 0, size: size, mid: mid), with: .color(accent),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        .accessibilityHidden(true)
    }

    private func path(gain: Double, size: CGSize, mid: CGFloat) -> Path {
        let band = EQBand(type: type, frequency: 1_000, gain: gain, q: type == .bell ? 1.4 : 0.71)
        let values = EQResponse.magnitudeDB(bands: [band], at: Self.frequencies)
        var path = Path()
        for (i, db) in values.enumerated() {
            let p = CGPoint(x: CGFloat(i) / 60 * size.width, y: min(max(mid - CGFloat(db) * 1.6, 1), size.height + 4))
            i == 0 ? path.move(to: p) : path.addLine(to: p)
        }
        return path
    }
}
