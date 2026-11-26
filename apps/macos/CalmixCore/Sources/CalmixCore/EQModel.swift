import Foundation

/// The five filter types of a band (ADR-0005, design direction "Filter types explained").
public enum FilterType: String, Codable, CaseIterable, Sendable {
    case lowCut
    case lowShelf
    case bell
    case highShelf
    case highCut

    /// Plain-language name for the UI.
    public var displayName: String {
        switch self {
        case .lowCut: "Low cut"
        case .lowShelf: "Bass shelf"
        case .bell: "Bell"
        case .highShelf: "Treble shelf"
        case .highCut: "High cut"
        }
    }

    /// Short help text for the UI.
    public var help: String {
        switch self {
        case .lowCut: "Removes everything below the frequency. Use it for rumble."
        case .lowShelf: "Raises or lowers everything below the frequency, like a bass knob."
        case .bell: "Raises or lowers a range around the frequency. Q sets the width."
        case .highShelf: "Raises or lowers everything above the frequency, like a treble knob."
        case .highCut: "Removes everything above the frequency. Use it for hiss."
        }
    }

    /// Cut filters only remove. They have no gain.
    public var hasGain: Bool { self != .lowCut && self != .highCut }
}

public struct EQBand: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var type: FilterType
    public var frequency: Double   // Hz
    public var gain: Double        // dB, ignored for cut filters
    public var q: Double
    public var isEnabled: Bool
    /// Cut filters only: number of 12 dB/oct stages (1…4 = 12, 24, 36, 48 dB/oct).
    public var cutStages: Int

    public static let cutStageRange = 1...4

    /// Slope of a cut filter in dB per octave.
    public var cutSlope: Int { cutStages * 12 }

    public init(id: UUID = UUID(), type: FilterType = .bell, frequency: Double, gain: Double = 0,
                q: Double = 1, isEnabled: Bool = true) {
        self.id = id
        self.type = type
        self.frequency = frequency
        self.gain = gain
        self.q = q
        self.isEnabled = isEnabled
        self.cutStages = 1
    }

    public init(id: UUID = UUID(), type: FilterType, frequency: Double, gain: Double = 0, q: Double = 1,
                isEnabled: Bool = true, cutStages: Int) {
        self.init(id: id, type: type, frequency: frequency, gain: gain, q: q, isEnabled: isEnabled)
        self.cutStages = min(max(cutStages, Self.cutStageRange.lowerBound), Self.cutStageRange.upperBound)
    }

    private enum CodingKeys: String, CodingKey { case id, type, frequency, gain, q, isEnabled, cutStages }

    /// Libraries saved before `cutStages` existed still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        type = try c.decode(FilterType.self, forKey: .type)
        frequency = try c.decode(Double.self, forKey: .frequency)
        gain = try c.decodeIfPresent(Double.self, forKey: .gain) ?? 0
        q = try c.decodeIfPresent(Double.self, forKey: .q) ?? 1
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        cutStages = try c.decodeIfPresent(Int.self, forKey: .cutStages) ?? 1
    }

    public static let frequencyRange = 20.0...20_000.0
    public static let gainRange = -24.0...24.0
    public static let qRange = 0.1...18.0

    /// Returns a copy with all values inside the valid ranges.
    public func clamped() -> EQBand {
        var b = self
        b.frequency = min(max(frequency, Self.frequencyRange.lowerBound), Self.frequencyRange.upperBound)
        b.gain = min(max(gain, Self.gainRange.lowerBound), Self.gainRange.upperBound)
        b.q = min(max(q, Self.qRange.lowerBound), Self.qRange.upperBound)
        b.cutStages = min(max(cutStages, Self.cutStageRange.lowerBound), Self.cutStageRange.upperBound)
        return b
    }
}

public struct EQPreset: Codable, Hashable, Identifiable, Sendable {
    public static let maxBands = 16

    public var id: UUID
    public var name: String
    public var bands: [EQBand]
    /// Manual preamp in dB. Calmix adds automatic headroom on top of it.
    public var preamp: Double
    public var isBuiltIn: Bool

    public init(id: UUID = UUID(), name: String, bands: [EQBand], preamp: Double = 0, isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.bands = bands
        self.preamp = preamp
        self.isBuiltIn = isBuiltIn
    }
}

public extension EQPreset {
    /// Stable IDs, so that device links to built-in presets survive app updates.
    static let flatID = UUID(uuidString: "00000000-0000-0000-0000-00000000F1A7")!

    static let builtIn: [EQPreset] = [
        EQPreset(id: flatID, name: "Flat", bands: [
            EQBand(type: .lowShelf, frequency: 100, q: 0.7),
            EQBand(frequency: 400, q: 1),
            EQBand(frequency: 2_000, q: 1),
            EQBand(type: .highShelf, frequency: 8_000, q: 0.7),
        ], isBuiltIn: true),
        EQPreset(id: UUID(uuidString: "00000000-0000-0000-0000-00000000BA55")!, name: "Bass Boost", bands: [
            EQBand(type: .lowShelf, frequency: 110, gain: 6, q: 0.7),
            EQBand(frequency: 250, gain: -1.5, q: 1.2),
        ], isBuiltIn: true),
        EQPreset(id: UUID(uuidString: "00000000-0000-0000-0000-00000000F0CA")!, name: "Vocal", bands: [
            EQBand(type: .lowCut, frequency: 80, q: 0.7),
            EQBand(frequency: 250, gain: -2, q: 1),
            EQBand(frequency: 3_000, gain: 3, q: 1),
        ], isBuiltIn: true),
        EQPreset(id: UUID(uuidString: "00000000-0000-0000-0000-0000000071EB")!, name: "Treble Boost", bands: [
            EQBand(type: .highShelf, frequency: 6_000, gain: 4, q: 0.7),
        ], isBuiltIn: true),
        EQPreset(id: UUID(uuidString: "00000000-0000-0000-0000-00000000100D")!, name: "Loudness", bands: [
            EQBand(type: .lowShelf, frequency: 90, gain: 5, q: 0.7),
            EQBand(frequency: 1_000, gain: -1, q: 0.8),
            EQBand(type: .highShelf, frequency: 9_000, gain: 3, q: 0.7),
        ], isBuiltIn: true),
    ]
}
