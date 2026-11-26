import AppKit
import SwiftUI

/// Design tokens from docs/design/design-direction.md ("Quiet Glass, Loud Signal").
/// Chrome uses system colours. Only the audio has colour: one ramp from warm (bass) to cool (treble).
enum Theme {
    static let popoverWidth: CGFloat = 384
    static let graphHeight: CGFloat = 196
    static let corner: CGFloat = 12
    static let spacing: CGFloat = 12

    /// Frequency ramp: orange → pink → purple → indigo → blue → cyan.
    static let ramp: [(Double, NSColor)] = [
        (0.00, NSColor(srgbRed: 1.00, green: 0.62, blue: 0.04, alpha: 1)),
        (0.25, NSColor(srgbRed: 1.00, green: 0.22, blue: 0.37, alpha: 1)),
        (0.45, NSColor(srgbRed: 0.75, green: 0.35, blue: 0.95, alpha: 1)),
        (0.62, NSColor(srgbRed: 0.37, green: 0.36, blue: 0.90, alpha: 1)),
        (0.80, NSColor(srgbRed: 0.04, green: 0.52, blue: 1.00, alpha: 1)),
        (1.00, NSColor(srgbRed: 0.39, green: 0.82, blue: 1.00, alpha: 1)),
    ]

    /// Position 0…1 of a frequency on the 20 Hz – 20 kHz log axis.
    static func position(of frequency: Double) -> Double {
        (log10(min(max(frequency, 20), 20_000)) - log10(20)) / 3
    }

    static func color(forFrequency frequency: Double) -> Color {
        Color(nsColor: rampColor(at: position(of: frequency)))
    }

    static func rampColor(at t: Double) -> NSColor {
        let t = min(max(t, 0), 1)
        for i in 1..<ramp.count where t <= ramp[i].0 {
            let (t0, c0) = ramp[i - 1], (t1, c1) = ramp[i]
            return c0.blended(withFraction: (t - t0) / (t1 - t0), of: c1) ?? c0
        }
        return ramp.last!.1
    }

    static var rampGradient: Gradient {
        Gradient(stops: ramp.map { Gradient.Stop(color: Color(nsColor: $0.1), location: $0.0) })
    }

    static let mono = Font.system(.caption, design: .monospaced)
}

/// Formatting shared by the graph and the inspector.
enum Format {
    static func frequency(_ f: Double) -> String {
        f >= 1_000 ? String(format: f >= 10_000 ? "%.1fk" : "%.2fk", f / 1_000) : String(format: "%.0f", f)
    }

    static func frequencyWithUnit(_ f: Double) -> String {
        f >= 1_000 ? String(format: "%.2f kHz", f / 1_000) : String(format: "%.0f Hz", f)
    }

    static func gain(_ g: Double) -> String { String(format: "%+.1f dB", g) }
}

/// Menu-bar icon "Curve & Node" (design variant A). Template image, three states by shape.
enum MenuBarIcon {
    enum State { case on, bypassed, call }

    static func image(_ state: State) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let alpha: CGFloat = state == .on ? 1 : 0.5
            NSColor.black.withAlphaComponent(alpha).setStroke()
            NSColor.black.withAlphaComponent(alpha).setFill()
            let curve = NSBezierPath()
            curve.lineWidth = 1.6
            curve.lineCapStyle = .round
            curve.move(to: NSPoint(x: 1.5, y: 5))
            curve.curve(to: NSPoint(x: 9, y: 12.5), controlPoint1: NSPoint(x: 5, y: 5), controlPoint2: NSPoint(x: 6, y: 12.5))
            curve.curve(to: NSPoint(x: 18.5, y: 4.5), controlPoint1: NSPoint(x: 12, y: 12.5), controlPoint2: NSPoint(x: 14, y: 4.5))
            curve.stroke()
            NSBezierPath(ovalIn: NSRect(x: 6.8, y: 10.3, width: 4.4, height: 4.4)).fill()
            switch state {
            case .on: break
            case .bypassed:
                NSColor.black.setStroke()
                let slash = NSBezierPath()
                slash.lineWidth = 1.6
                slash.lineCapStyle = .round
                slash.move(to: NSPoint(x: 3, y: 1.5))
                slash.line(to: NSPoint(x: 17, y: 14.5))
                slash.stroke()
            case .call:
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: 14.5, y: 10.5, width: 5, height: 5)).fill()
            }
            _ = rect
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = switch state {
        case .on: "Calmix, equalizer on"
        case .bypassed: "Calmix, equalizer off"
        case .call: "Calmix, call mode"
        }
        return image
    }
}
