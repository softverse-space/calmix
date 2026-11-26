import Foundation

/// Simple mode: a fixed 10-band graphic EQ (ADR-0005). Each device keeps its own gains.
public enum EQMode: String, Codable, Sendable {
    case simple
    case advanced
}

public enum GraphicEQ {
    /// Octave bands, 32 Hz – 16 kHz.
    public static let frequencies: [Double] = [32, 64, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]
    public static let flat = [Double](repeating: 0, count: 10)
    public static let gainRange = -12.0...12.0

    /// Quick presets for Simple mode.
    public static let quickPresets: [(name: String, gains: [Double])] = [
        ("Flat", flat),
        ("Bass+", [6, 5, 3.5, 1.5, 0, 0, 0, 0, 0, 0]),
        ("Vocal", [-2, -1.5, -1, 0, 1, 2.5, 3, 2, 0.5, 0]),
        ("Treble+", [0, 0, 0, 0, 0, 0.5, 1.5, 3, 4.5, 5]),
    ]

    /// Stable band IDs, so that the UI keeps its selection when gains change.
    private static let ids: [UUID] = (0..<10).map { UUID(uuidString: String(format: "00000000-0000-0000-0000-0000000060%02d", $0))! }

    /// The bands that play in Simple mode. The outer bands are shelves, the others bells with octave width.
    public static func bands(gains: [Double]) -> [EQBand] {
        frequencies.enumerated().map { i, f in
            let type: FilterType = i == 0 ? .lowShelf : (i == frequencies.count - 1 ? .highShelf : .bell)
            let g = i < gains.count ? min(max(gains[i], gainRange.lowerBound), gainRange.upperBound) : 0
            return EQBand(id: ids[i], type: type, frequency: f, gain: g, q: type == .bell ? 1.41 : 0.71)
        }
    }

    public static func preset(gains: [Double]) -> EQPreset {
        EQPreset(id: UUID(uuidString: "00000000-0000-0000-0000-000000005170")!, name: "Simple", bands: bands(gains: gains))
    }
}

/// Volume of one app in the mixer. The key is the app's bundle ID (helpers map to it).
public struct AppVolume: Codable, Hashable, Sendable {
    public var volume: Double   // 0 … 1
    public var isMuted: Bool

    public init(volume: Double = 1, isMuted: Bool = false) {
        self.volume = volume
        self.isMuted = isMuted
    }

    /// Linear gain for the audio thread.
    public var gain: Double { isMuted ? 0 : volume * volume }   // square law: the slider feels even
    public var isUnity: Bool { !isMuted && volume >= 0.999 }
}
