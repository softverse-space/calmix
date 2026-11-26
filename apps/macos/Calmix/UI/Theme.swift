import AppKit
import SwiftUI

/// Design tokens from docs/design/mockup.html ("Quiet Glass, Loud Signal").
/// Chrome is monochrome. Only the audio has colour: one ramp from warm (bass) to cool (treble).
enum Theme {
    static let popoverWidth: CGFloat = 392
    static let popoverPadding: CGFloat = 12
    static let graphHeight: CGFloat = 184
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 7

    // MARK: Surfaces and labels (light value, dark value)

    static let card = AdaptiveColor(light: .white.opacity(0.55), dark: .white.opacity(0.055))
    static let cardStroke = AdaptiveColor(light: .black.opacity(0.06), dark: .white.opacity(0.07))
    static let graphBackground = AdaptiveColor(light: .white.opacity(0.62), dark: .black.opacity(0.30))
    static let fill1 = AdaptiveColor(light: .black.opacity(0.04), dark: .white.opacity(0.06))
    static let fill2 = AdaptiveColor(light: .black.opacity(0.07), dark: .white.opacity(0.10))
    static let fill3 = AdaptiveColor(light: .black.opacity(0.11), dark: .white.opacity(0.16))
    static let separator = AdaptiveColor(light: .black.opacity(0.09), dark: .white.opacity(0.09))
    static let label = AdaptiveColor(light: .black.opacity(0.86), dark: .white.opacity(0.92))
    static let label2 = AdaptiveColor(light: rgb(60, 60, 67, 0.68), dark: rgb(235, 235, 245, 0.62))
    static let label3 = AdaptiveColor(light: rgb(60, 60, 67, 0.45), dark: rgb(235, 235, 245, 0.38))
    static let label4 = AdaptiveColor(light: rgb(60, 60, 67, 0.2), dark: rgb(235, 235, 245, 0.18))
    static let menuBackground = AdaptiveColor(light: rgb(250, 250, 252, 0.9), dark: rgb(40, 40, 46, 0.86))
    static let solidBackground = AdaptiveColor(light: rgb(248, 248, 250, 0.97), dark: rgb(38, 38, 43, 0.97))
    /// Used only by the snapshot renderer. The live popover gets its glass from `NSPopover`.
    static let popoverBackground = AdaptiveColor(light: rgb(246, 246, 248, 0.86), dark: rgb(28, 28, 32, 0.84))

    // MARK: Semantic colours

    static let accent = AdaptiveColor(light: hex(0x007AFF), dark: hex(0x0A84FF))
    static let green = AdaptiveColor(light: hex(0x28A745), dark: hex(0x30D158))
    static let yellow = AdaptiveColor(light: hex(0xE0A800), dark: hex(0xFFD60A))
    static let red = AdaptiveColor(light: hex(0xFF3B30), dark: hex(0xFF453A))
    static let orange = AdaptiveColor(light: hex(0xFF9500), dark: hex(0xFF9F0A))
    static let call = AdaptiveColor(light: hex(0x1E9E40), dark: hex(0x30D158))
    static let callTint = AdaptiveColor(light: rgb(40, 167, 69, 0.12), dark: rgb(48, 209, 88, 0.14))

    // MARK: Graph

    static func grid(_ dark: Bool) -> Color { dark ? .white.opacity(0.06) : .black.opacity(0.05) }
    static func gridStrong(_ dark: Bool) -> Color { dark ? .white.opacity(0.16) : .black.opacity(0.16) }
    static func spectrumAlpha(_ dark: Bool) -> Double { dark ? 0.40 : 0.38 }

    // MARK: Frequency ramp

    /// Six hues, evenly spaced on the 20 Hz – 20 kHz log axis: orange → pink → purple → indigo → blue → cyan.
    private static let lightHues: [SIMD3<Double>] = [0xF08A00, 0xF2295A, 0xA845D6, 0x5856D6, 0x007AFF, 0x1FA2D6].map(components)
    private static let darkHues: [SIMD3<Double>] = [0xFF9F0A, 0xFF375F, 0xBF5AF2, 0x5E5CE6, 0x0A84FF, 0x64D2FF].map(components)

    /// Position 0…1 of a frequency on the 20 Hz – 20 kHz log axis.
    static func position(of frequency: Double) -> Double {
        (log10(min(max(frequency, 20), 20_000)) - log10(20)) / 3
    }

    /// The ramp colour at position `t` (0…1).
    static func hue(at t: Double, dark: Bool, opacity: Double = 1) -> Color {
        let hues = dark ? darkHues : lightHues
        let p = min(max(t, 0), 1) * Double(hues.count - 1)
        let i = min(Int(p), hues.count - 2)
        let c = hues[i] + (hues[i + 1] - hues[i]) * (p - Double(i))
        return Color(.sRGB, red: c.x, green: c.y, blue: c.z, opacity: opacity)
    }

    static func color(forFrequency frequency: Double, dark: Bool, opacity: Double = 1) -> Color {
        hue(at: position(of: frequency), dark: dark, opacity: opacity)
    }

    /// The ramp as a horizontal gradient.
    static func rampGradient(dark: Bool, opacity: Double = 1) -> Gradient {
        Gradient(stops: (0...10).map { i in
            Gradient.Stop(color: hue(at: Double(i) / 10, dark: dark, opacity: opacity), location: Double(i) / 10)
        })
    }

    // MARK: Fonts

    static let mono = Font.system(size: 11, design: .monospaced)

    // MARK: Helpers

    private static func components(_ hex: Int) -> SIMD3<Double> {
        SIMD3(Double((hex >> 16) & 0xFF), Double((hex >> 8) & 0xFF), Double(hex & 0xFF)) / 255
    }

    private static func hex(_ value: Int) -> Color {
        let c = components(value)
        return Color(.sRGB, red: c.x, green: c.y, blue: c.z)
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }
}
