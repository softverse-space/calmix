import SwiftUI

/// The small app glyph in the popover header: a white curve and node on the frequency ramp (mockup `.app-glyph`).
struct AppGlyph: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(stops: [
                .init(color: Theme.hue(at: 0, dark: dark), location: 0),
                .init(color: Theme.hue(at: 0.2, dark: dark), location: 0.35),
                .init(color: Theme.hue(at: 0.6, dark: dark), location: 0.70),
                .init(color: Theme.hue(at: 1, dark: dark), location: 1),
            ], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center),
                                  lineWidth: 0.5)
            }
            .overlay {
                ZStack {
                    GlyphCurve().stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    Circle().fill(.white).frame(width: 3.8, height: 3.8).position(x: 8, y: 3.5)
                }
                .frame(width: 18, height: 14)
            }
            .frame(width: 30, height: 30)
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
            .accessibilityHidden(true)
    }
}

/// `M1 9.5 C4 9.5 5 3.5 8 3.5 S11 10.5 14 10.5 c1.5 0 2-2 3-2` in an 18 × 14 box.
private struct GlyphCurve: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 18, sy = rect.height / 14
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.move(to: p(1, 9.5))
        path.addCurve(to: p(8, 3.5), control1: p(4, 9.5), control2: p(5, 3.5))
        path.addCurve(to: p(14, 10.5), control1: p(11, 3.5), control2: p(11, 10.5))
        path.addCurve(to: p(17, 8.5), control1: p(15.5, 10.5), control2: p(16, 8.5))
        return path
    }
}
