import Foundation

/// Imports headphone corrections in the AutoEQ / Equalizer APO "ParametricEQ.txt" format:
///
///     Preamp: -6.2 dB
///     Filter 1: ON LSC Fc 105 Hz Gain 2.6 dB Q 0.70
///     Filter 2: ON PK Fc 180 Hz Gain -3.1 dB Q 0.53
///
/// Reference: https://github.com/jaakkopasanen/AutoEq (MIT). Format description only, no code copied.
public enum AutoEQImport {
    public enum Failure: Error, Equatable {
        case noFilters
        case tooManyFilters(Int)
    }

    public static func preset(from text: String, name: String) throws -> EQPreset {
        var preamp = 0.0
        var bands: [EQBand] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let first = tokens.first?.lowercased() else { continue }
            if first == "preamp:", tokens.count >= 2, let value = Double(tokens[1]) {
                preamp = value
            } else if first == "filter" || first.hasPrefix("filter"), let band = parseFilter(tokens) {
                bands.append(band)
            }
        }
        guard !bands.isEmpty else { throw Failure.noFilters }
        guard bands.count <= EQPreset.maxBands else { throw Failure.tooManyFilters(bands.count) }
        return EQPreset(name: name, bands: bands, preamp: preamp)
    }

    /// "Filter 1: ON PK Fc 180 Hz Gain -3.1 dB Q 0.53"
    static func parseFilter(_ tokens: [String]) -> EQBand? {
        guard let onIndex = tokens.firstIndex(where: { $0.uppercased() == "ON" || $0.uppercased() == "OFF" }),
              onIndex + 1 < tokens.count else { return nil }
        let isOn = tokens[onIndex].uppercased() == "ON"
        let type: FilterType
        var defaultQ = 0.71
        switch tokens[onIndex + 1].uppercased() {
        case "PK", "PEQ": type = .bell; defaultQ = 1
        case "LSC", "LS", "LSQ": type = .lowShelf
        case "HSC", "HS", "HSQ": type = .highShelf
        case "LP", "LPQ": type = .highCut
        case "HP", "HPQ": type = .lowCut
        default: return nil
        }
        func value(after key: String) -> Double? {
            guard let i = tokens.firstIndex(where: { $0.caseInsensitiveCompare(key) == .orderedSame }), i + 1 < tokens.count
            else { return nil }
            return Double(tokens[i + 1])
        }
        guard let frequency = value(after: "Fc") else { return nil }
        return EQBand(type: type, frequency: frequency, gain: value(after: "Gain") ?? 0, q: value(after: "Q") ?? defaultQ,
                      isEnabled: isOn).clamped()
    }
}
