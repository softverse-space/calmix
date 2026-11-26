import AppKit

/// Menu-bar icon, design variant A "Curve & Node" (docs/design/icon-variants.html).
/// Template image on a 22 × 16 pt artboard. The state is shown by shape, never by colour:
/// on = full glyph, bypassed = 45 % + diagonal slash, call = 50 % + solid dot top right.
enum MenuBarIcon {
    enum State { case on, bypassed, call }

    static func image(_ state: State) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            draw(state, in: cg)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = switch state {
        case .on: String(localized: "Calmix, equalizer on")
        case .bypassed: String(localized: "Calmix, equalizer off")
        case .call: String(localized: "Calmix, paused for a call")
        }
        return image
    }

    /// Draws the glyph in a flipped 22 × 16 coordinate space (the SVG space of the design file).
    static func draw(_ state: State, in cg: CGContext, color: CGColor = .black) {
        let glyphAlpha: CGFloat = switch state {
        case .on: 1
        case .bypassed: 0.45
        case .call: 0.5
        }
        cg.saveGState()
        cg.setAlpha(glyphAlpha)
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        cg.setStrokeColor(color)
        cg.setFillColor(color)
        cg.setLineWidth(1.6)
        cg.setLineCap(.round)
        cg.addPath(curve)
        cg.strokePath()
        cg.fillEllipse(in: CGRect(x: 9.8 - 2.3, y: 4 - 2.3, width: 4.6, height: 4.6))
        // Knock the glyph out around the state mark, so the mark stays clear at 16 px.
        cg.setBlendMode(.clear)
        switch state {
        case .on: break
        case .bypassed:
            cg.setLineWidth(4)
            cg.addPath(slash)
            cg.strokePath()
        case .call:
            cg.fillEllipse(in: CGRect(x: 18.6 - 4.6, y: 3.4 - 4.6, width: 9.2, height: 9.2))
        }
        cg.endTransparencyLayer()
        cg.restoreGState()
        // The state mark is drawn at full opacity.
        cg.saveGState()
        cg.setBlendMode(.normal)
        cg.setStrokeColor(color)
        cg.setFillColor(color)
        cg.setLineCap(.round)
        cg.setLineWidth(1.6)
        switch state {
        case .on: break
        case .bypassed:
            cg.addPath(slash)
            cg.strokePath()
        case .call:
            cg.fillEllipse(in: CGRect(x: 18.6 - 3.1, y: 3.4 - 3.1, width: 6.2, height: 6.2))
        }
        cg.restoreGState()
    }

    /// `M1.5 10.8 C5 10.8 6.2 4 9.8 4 s4.6 8.2 8 8.2 c1.6 0 2.3-2.3 3.2-2.3`
    private static var curve: CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 1.5, y: 10.8))
        p.addCurve(to: CGPoint(x: 9.8, y: 4), control1: CGPoint(x: 5, y: 10.8), control2: CGPoint(x: 6.2, y: 4))
        p.addCurve(to: CGPoint(x: 17.8, y: 12.2), control1: CGPoint(x: 13.4, y: 4), control2: CGPoint(x: 14.4, y: 12.2))
        p.addCurve(to: CGPoint(x: 21, y: 9.9), control1: CGPoint(x: 19.4, y: 12.2), control2: CGPoint(x: 20.1, y: 9.9))
        return p
    }

    private static var slash: CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 2.5, y: 15.5))
        p.addLine(to: CGPoint(x: 19.5, y: 0.5))
        return p
    }
}
