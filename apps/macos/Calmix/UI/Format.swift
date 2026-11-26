import Foundation

/// Number formatting shared by the graph, the band strip and the inspector.
enum Format {
    /// "420 Hz", "2.50 kHz", "10.5 kHz".
    static func frequencyWithUnit(_ f: Double) -> String {
        if f >= 1_000 {
            return number(f / 1_000, digits: f >= 10_000 ? 1 : 2) + " kHz"
        }
        return number(f.rounded(), digits: 0) + " Hz"
    }

    /// Short form for pills and axis labels: "80", "420", "2.5k", "11k".
    static func frequencyShort(_ f: Double) -> String {
        guard f >= 1_000 else { return number(f.rounded(), digits: 0) }
        let k = f / 1_000
        let rounded = f >= 10_000 ? k.rounded() : (k * 10).rounded() / 10
        return number(rounded, digits: rounded == rounded.rounded() ? 0 : 1) + "k"
    }

    /// "+1.5 dB", "−2.0 dB" (with a real minus sign).
    static func gain(_ g: Double) -> String { signed(g, digits: 1) + " dB" }

    /// "+1.5", "−2", "0".
    static func signed(_ value: Double, digits: Int) -> String {
        let text = number(abs(value), digits: digits)
        if (value * pow(10, Double(digits))).rounded() == 0 { return number(0, digits: digits) }
        return (value > 0 ? "+" : "\u{2212}") + text
    }

    static func q(_ q: Double) -> String { number(q, digits: 2) }

    static func number(_ value: Double, digits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))
    }
}
