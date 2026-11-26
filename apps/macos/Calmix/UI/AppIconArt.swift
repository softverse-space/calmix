import AppKit
import CoreGraphics

/// App icon, design variant A "Curve & Node" (docs/design/icon-variants.html):
/// a dark indigo squircle with a glowing curve in the frequency ramp and a white node.
/// Drawn in the 1024 × 1024 design space with y pointing down.
enum AppIconArt {
    static func image(pixels: Int) -> NSImage {
        let size = CGFloat(pixels)
        return NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            cg.scaleBy(x: size / 1024, y: size / 1024)
            draw(in: cg)
            return true
        }
    }

    static func draw(in cg: CGContext) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // Body: radial gradient from deep indigo to near black.
        cg.saveGState()
        cg.addPath(squircle)
        cg.clip()
        let body = CGGradient(colorsSpace: space, colors: [color(0x2B1F5C), color(0x0B0918)] as CFArray, locations: [0, 1])!
        cg.drawRadialGradient(body, startCenter: CGPoint(x: 347, y: 265), startRadius: 0,
                              endCenter: CGPoint(x: 347, y: 265), endRadius: 824, options: [.drawsAfterEndLocation])
        // Faint grid, like the graph in the popover.
        cg.setStrokeColor(CGColor(gray: 1, alpha: 0.07))
        cg.setLineWidth(4)
        for y in [380.0, 512, 644] {
            cg.move(to: CGPoint(x: 180, y: y)); cg.addLine(to: CGPoint(x: 844, y: y))
        }
        for x in [300.0, 512, 724] {
            cg.move(to: CGPoint(x: x, y: 200)); cg.addLine(to: CGPoint(x: x, y: 824))
        }
        cg.strokePath()

        // Glow, then the curve itself, both in the ramp.
        strokeRamp(cg, width: 54, blur: 18, alpha: 0.7, space: space)
        strokeRamp(cg, width: 54, blur: 0, alpha: 1, space: space)

        // Node.
        let node = CGRect(x: 485 - 62, y: 340 - 62, width: 124, height: 124)
        cg.setFillColor(CGColor(gray: 1, alpha: 1))
        cg.fillEllipse(in: node)
        cg.setStrokeColor(color(0xBF5AF2))
        cg.setLineWidth(14)
        cg.strokeEllipse(in: node)
        cg.restoreGState()
    }

    private static func strokeRamp(_ cg: CGContext, width: CGFloat, blur: CGFloat, alpha: CGFloat, space: CGColorSpace) {
        let ramp = [0xFF9F0A, 0xFF375F, 0xBF5AF2, 0x5E5CE6, 0x0A84FF, 0x64D2FF].map(color)
        let gradient = CGGradient(colorsSpace: space, colors: ramp as CFArray, locations: [0, 0.2, 0.4, 0.6, 0.8, 1])!
        cg.saveGState()
        cg.setAlpha(alpha)
        if blur > 0 {
            // Glow: a shadow around the stroke. Shadow blur is in device space, so scale it with the icon.
            let scale = abs(cg.ctm.a)
            cg.setShadow(offset: .zero, blur: blur * 2.5 * scale, color: color(0xBF5AF2))
        }
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        cg.addPath(curve)
        cg.setLineWidth(width)
        cg.setLineCap(.round)
        cg.replacePathWithStrokedPath()
        cg.clip()
        cg.drawLinearGradient(gradient, start: CGPoint(x: 180, y: 0), end: CGPoint(x: 869, y: 0), options: [])
        cg.endTransparencyLayer()
        cg.restoreGState()
    }

    /// `M180 610 C315 610 365 340 485 340 s180 320 300 320 c40 0 62-62 84-62`
    private static var curve: CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 180, y: 610))
        p.addCurve(to: CGPoint(x: 485, y: 340), control1: CGPoint(x: 315, y: 610), control2: CGPoint(x: 365, y: 340))
        p.addCurve(to: CGPoint(x: 785, y: 660), control1: CGPoint(x: 605, y: 340), control2: CGPoint(x: 665, y: 660))
        p.addCurve(to: CGPoint(x: 869, y: 598), control1: CGPoint(x: 825, y: 660), control2: CGPoint(x: 847, y: 598))
        return p
    }

    /// Continuous-corner squircle, 824 pt body on the 1024 canvas.
    private static var squircle: CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 512, y: 100))
        p.addCurve(to: CGPoint(x: 161, y: 161), control1: CGPoint(x: 312, y: 100), control2: CGPoint(x: 222, y: 100))
        p.addCurve(to: CGPoint(x: 100, y: 512), control1: CGPoint(x: 100, y: 222), control2: CGPoint(x: 100, y: 312))
        p.addCurve(to: CGPoint(x: 161, y: 863), control1: CGPoint(x: 100, y: 712), control2: CGPoint(x: 100, y: 802))
        p.addCurve(to: CGPoint(x: 512, y: 924), control1: CGPoint(x: 222, y: 924), control2: CGPoint(x: 312, y: 924))
        p.addCurve(to: CGPoint(x: 863, y: 863), control1: CGPoint(x: 712, y: 924), control2: CGPoint(x: 802, y: 924))
        p.addCurve(to: CGPoint(x: 924, y: 512), control1: CGPoint(x: 924, y: 802), control2: CGPoint(x: 924, y: 712))
        p.addCurve(to: CGPoint(x: 863, y: 161), control1: CGPoint(x: 924, y: 312), control2: CGPoint(x: 924, y: 222))
        p.addCurve(to: CGPoint(x: 512, y: 100), control1: CGPoint(x: 802, y: 100), control2: CGPoint(x: 712, y: 100))
        p.closeSubpath()
        return p
    }

    private static func color(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
