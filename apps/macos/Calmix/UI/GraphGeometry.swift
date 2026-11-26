import CalmixCore
import CoreGraphics
import Foundation

/// Maps frequency and gain to points in the graph (mockup: 184 pt high, 22 pt top and 16 pt bottom padding).
struct GraphGeometry {
    let size: CGSize
    let range: Double

    static let topPadding: CGFloat = 22
    static let bottomPadding: CGFloat = 16
    /// The spectrum maps this dB window to the plot height.
    static let spectrumTop: Float = -14
    static let spectrumBottom: Float = -86

    var width: CGFloat { size.width }
    var height: CGFloat { size.height }
    var plotHeight: CGFloat { height - Self.topPadding - Self.bottomPadding }
    var midY: CGFloat { Self.topPadding + plotHeight / 2 }
    var pointsPerDB: CGFloat { plotHeight / 2 / CGFloat(range) }
    /// The plot area. Curves are clipped to it.
    var plotRect: CGRect { CGRect(x: 0, y: Self.topPadding - 4, width: width, height: plotHeight + 4) }

    func x(_ frequency: Double) -> CGFloat { CGFloat(Theme.position(of: frequency)) * width }

    func frequency(atX x: CGFloat) -> Double {
        pow(10, log10(20) + 3 * Double(min(max(x / width, 0), 1)))
    }

    func y(_ db: Double) -> CGFloat { midY - CGFloat(db) * pointsPerDB }

    func gain(atY y: CGFloat) -> Double { Double((midY - y) / pointsPerDB) }

    func spectrumY(_ db: Float) -> CGFloat {
        let top = Self.spectrumTop, bottom = Self.spectrumBottom
        let t = CGFloat((min(max(db, bottom), top) - bottom) / (top - bottom))
        return Self.topPadding - 6 + (1 - t) * (plotHeight + 6)
    }

    /// Node position. A shelf node sits at half its gain, where the shelf curve passes the frequency.
    func node(_ band: EQBand) -> CGPoint {
        let g: Double = switch band.type {
        case .lowCut, .highCut: 0
        case .lowShelf, .highShelf: band.gain / 2
        case .bell: band.gain
        }
        return CGPoint(x: x(band.frequency), y: y(g))
    }
}
