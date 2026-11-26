import Foundation

/// A known output device and the preset that Calmix loads for it (ADR-0006).
public struct DeviceLink: Codable, Hashable, Sendable {
    public var uid: String
    public var name: String
    public var presetID: UUID
    public var isEnabled: Bool

    public init(uid: String, name: String, presetID: UUID, isEnabled: Bool = true) {
        self.uid = uid
        self.name = name
        self.presetID = presetID
        self.isEnabled = isEnabled
    }
}

/// All user data that Calmix stores. One JSON file.
public struct CalmixLibrary: Codable, Equatable, Sendable {
    public var userPresets: [EQPreset] = []
    public var deviceLinks: [DeviceLink] = []
    /// Preset for devices without a link.
    public var defaultPresetID: UUID = EQPreset.flatID
    /// Unsaved edits per device UID. They come back when the device returns.
    public var drafts: [String: EQPreset] = [:]
    public var isEnabled = true
    public var excludedApps: [String] = ExclusionRules.defaultCallApps
    public var keepEQDuringCalls = false
    /// Simple or Advanced, per device UID.
    public var modes: [String: EQMode] = [:]
    /// Simple mode gains (10 values), per device UID.
    public var simpleGains: [String: [Double]] = [:]
    /// Mixer volume per app bundle ID.
    public var appVolumes: [String: AppVolume] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CalmixLibrary()
        userPresets = try c.decodeIfPresent([EQPreset].self, forKey: .userPresets) ?? d.userPresets
        deviceLinks = try c.decodeIfPresent([DeviceLink].self, forKey: .deviceLinks) ?? d.deviceLinks
        defaultPresetID = try c.decodeIfPresent(UUID.self, forKey: .defaultPresetID) ?? d.defaultPresetID
        drafts = try c.decodeIfPresent([String: EQPreset].self, forKey: .drafts) ?? d.drafts
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled
        excludedApps = try c.decodeIfPresent([String].self, forKey: .excludedApps) ?? d.excludedApps
        keepEQDuringCalls = try c.decodeIfPresent(Bool.self, forKey: .keepEQDuringCalls) ?? d.keepEQDuringCalls
        modes = try c.decodeIfPresent([String: EQMode].self, forKey: .modes) ?? d.modes
        simpleGains = try c.decodeIfPresent([String: [Double]].self, forKey: .simpleGains) ?? d.simpleGains
        appVolumes = try c.decodeIfPresent([String: AppVolume].self, forKey: .appVolumes) ?? d.appVolumes
    }

    public var allPresets: [EQPreset] { EQPreset.builtIn + userPresets }

    public func preset(id: UUID) -> EQPreset? { allPresets.first { $0.id == id } }

    /// The preset for a device: its draft, else its linked preset, else the default preset.
    public func preset(forDevice uid: String) -> EQPreset {
        if let draft = drafts[uid] { return draft }
        if let link = deviceLinks.first(where: { $0.uid == uid && $0.isEnabled }), let p = preset(id: link.presetID) {
            return p
        }
        return preset(id: defaultPresetID) ?? EQPreset.builtIn[0]
    }

    public func link(forDevice uid: String) -> DeviceLink? { deviceLinks.first { $0.uid == uid } }

    public mutating func linkDevice(uid: String, name: String, presetID: UUID) {
        if let i = deviceLinks.firstIndex(where: { $0.uid == uid }) {
            deviceLinks[i].presetID = presetID
            deviceLinks[i].name = name
            deviceLinks[i].isEnabled = true
        } else {
            deviceLinks.append(DeviceLink(uid: uid, name: name, presetID: presetID))
        }
    }

    /// Saves a preset. A built-in preset is never changed: the user gets a copy.
    @discardableResult
    public mutating func save(_ preset: EQPreset, asNewNamed name: String? = nil) -> EQPreset {
        var p = preset
        if let name {
            p.id = UUID(); p.name = name; p.isBuiltIn = false
            userPresets.append(p)
        } else if p.isBuiltIn {
            p.id = UUID(); p.name = "\(p.name) (custom)"; p.isBuiltIn = false
            userPresets.append(p)
        } else if let i = userPresets.firstIndex(where: { $0.id == p.id }) {
            userPresets[i] = p
        } else {
            userPresets.append(p)
        }
        return p
    }

    public mutating func deletePreset(id: UUID) {
        userPresets.removeAll { $0.id == id }
        for i in deviceLinks.indices where deviceLinks[i].presetID == id { deviceLinks[i].presetID = EQPreset.flatID }
        if defaultPresetID == id { defaultPresetID = EQPreset.flatID }
    }
}

/// Reads and writes the library as JSON. Writes are atomic.
public struct LibraryStore: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "Calmix/library.json")
    }

    public func load() -> CalmixLibrary {
        guard let data = try? Data(contentsOf: url) else { return CalmixLibrary() }
        return (try? JSONDecoder().decode(CalmixLibrary.self, from: data)) ?? CalmixLibrary()
    }

    public func save(_ library: CalmixLibrary) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(library).write(to: url, options: .atomic)
    }
}
