import CalmixCore
import SwiftUI

/// Small drawing of a filter shape for the type picker (mockup `.types svg`, 24 × 14 view box).
struct FilterGlyph: Shape {
    let type: FilterType

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24, sy = rect.height / 14
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        switch type {
        case .lowCut:
            path.move(to: p(2, 13))
            path.addCurve(to: p(11, 3), control1: p(6, 13), control2: p(7, 3))
            path.addLine(to: p(22, 3))
        case .lowShelf:
            path.move(to: p(2, 4))
            path.addLine(to: p(7, 4))
            path.addCurve(to: p(15, 10), control1: p(11, 4), control2: p(11, 10))
            path.addLine(to: p(22, 10))
        case .bell:
            path.move(to: p(2, 11))
            path.addLine(to: p(7, 11))
            path.addCurve(to: p(12, 3), control1: p(10, 11), control2: p(10, 3))
            path.addCurve(to: p(17, 11), control1: p(14, 3), control2: p(14, 11))
            path.addLine(to: p(22, 11))
        case .highShelf:
            path.move(to: p(2, 10))
            path.addLine(to: p(9, 10))
            path.addCurve(to: p(17, 4), control1: p(13, 10), control2: p(13, 4))
            path.addLine(to: p(22, 4))
        case .highCut:
            path.move(to: p(2, 3))
            path.addLine(to: p(13, 3))
            path.addCurve(to: p(22, 13), control1: p(17, 3), control2: p(18, 13))
        }
        return path
    }
}
