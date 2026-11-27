import AppKit
import CalmixCore
import Foundation
import Observation
import UniformTypeIdentifiers

/// UI state and user actions. Keeps the library on disk and the audio controller in sync.
@MainActor
@Observable
final class AppModel {
    /// UI only: sample state for the debug snapshot renderer. Nil in normal use.
    var previewState: PreviewState?
    let audio = AudioController()
    private(set) var library: CalmixLibrary
    /// The preset that plays now, with unsaved edits.
    private(set) var preset: EQPreset
    var selectedBandID: UUID?
    /// Short message after a device change, for example "Realtek USB2.0 Audio · Edifier Room".
    private(set) var toast: String?
    /// The graph shows ±6, ±12 or ±24 dB.
    var graphRange: Double = 12
    /// The spectrum runs only while the popover is open.
    var isPopoverOpen = false {
        didSet {
            audio.engine.visualizationEnabled.store(isPopoverOpen, ordering: .relaxed)
            if !isPopoverOpen { spectrum.reset() }
        }
    }
    @ObservationIgnored let spectrum = SpectrumAnalyzer()

    @ObservationIgnored private let store: LibraryStore
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    /// - Parameter libraryURL: The library file. The snapshot renderer uses a temporary file.
    init(libraryURL: URL = LibraryStore.defaultURL()) {
        store = LibraryStore(url: libraryURL)
        let library = store.load()
        self.library = library
        preset = library.preset(id: library.defaultPresetID) ?? EQPreset.builtIn[0]
        audio.isEnabled = library.isEnabled
        audio.keepEQDuringCalls = library.keepEQDuringCalls
        audio.excludedApps = library.excludedApps
        audio.appVolumes = library.appVolumes
        audio.onDeviceChange = { [weak self] device in self?.deviceChanged(device) }
    }

    func start() {
        applyToAudio()
        audio.start()
    }

    // MARK: Derived

    var deviceUID: String? { audio.device?.uid }

    var savedPreset: EQPreset? { library.preset(id: preset.id) }

    var hasUnsavedChanges: Bool { savedPreset.map { $0.bands != preset.bands || $0.preamp != preset.preamp } ?? true }

    var isLinkedToDevice: Bool {
        guard let uid = deviceUID, let link = library.link(forDevice: uid) else { return false }
        return link.isEnabled && link.presetID == preset.id
    }

    var selectedBand: EQBand? { preset.bands.first { $0.id == selectedBandID } }

    // MARK: Switches

    var isEnabled: Bool {
        get { library.isEnabled }
        set {
            library.isEnabled = newValue
            audio.isEnabled = newValue
            scheduleSave()
        }
    }

    var keepEQDuringCalls: Bool {
        get { library.keepEQDuringCalls }
        set {
            library.keepEQDuringCalls = newValue
            audio.keepEQDuringCalls = newValue
            scheduleSave()
        }
    }

    func setExcluded(_ bundleID: String, excluded: Bool) {
        library.excludedApps.removeAll { $0 == bundleID }
        if excluded { library.excludedApps.append(bundleID) }
        audio.excludedApps = library.excludedApps
        scheduleSave()
    }

    // MARK: Simple / Advanced

    /// Simple or Advanced for the current device.
    var eqMode: EQMode {
        get { deviceUID.flatMap { library.modes[$0] } ?? .advanced }
        set {
            guard let uid = deviceUID else { return }
            library.modes[uid] = newValue
            if newValue == .simple { selectedBandID = nil }
            applyToAudio()
            scheduleSave()
        }
    }

    /// The 10 gains of Simple mode for the current device.
    var simpleGains: [Double] { deviceUID.flatMap { library.simpleGains[$0] } ?? GraphicEQ.flat }

    func setSimpleGain(_ index: Int, _ db: Double) {
        guard let uid = deviceUID, GraphicEQ.frequencies.indices.contains(index) else { return }
        var gains = simpleGains
        gains[index] = min(max((db * 2).rounded() / 2, GraphicEQ.gainRange.lowerBound), GraphicEQ.gainRange.upperBound)
        library.simpleGains[uid] = gains
        applyToAudio()
        scheduleSave()
    }

    func applyQuickPreset(_ gains: [Double]) {
        guard let uid = deviceUID else { return }
        library.simpleGains[uid] = gains
        applyToAudio()
        scheduleSave()
    }

    /// The bands that play now: Simple gains or the Advanced preset.
    var activePreset: EQPreset { eqMode == .simple ? GraphicEQ.preset(gains: simpleGains) : preset }

    // MARK: Output devices

    var outputDevices: [OutputDevice] { audio.outputDevices }

    /// Makes a device the macOS default output. Only on a user click; Calmix never changes it by itself.
    func selectOutput(_ device: OutputDevice) { audio.setDefaultOutput(device) }

    // MARK: Mixer

    /// "Show all apps": list every app with an audio connection, not only the apps that play now.
    var showAllApps = false

    /// Apps that play now, or all apps with an audio connection.
    var mixerApps: [MixerApp] {
        let source = showAllApps ? audio.audioClients : audio.playingProcesses
        return MixerApp.group(source, appsOnly: showAllApps).map { g in
            let v = library.appVolumes[g.appID] ?? AppVolume()
            return MixerApp(id: g.appID, name: g.name, icon: g.icon, processBundleIDs: g.bundleIDs,
                            isExcluded: g.bundleIDs.contains { ExclusionRules.isExcluded($0, roots: library.excludedApps) },
                            volume: v.volume, isMuted: v.isMuted, level: audio.appLevels[g.appID])
        }
    }

    func setVolume(_ volume: Double, for appID: String) {
        var v = library.appVolumes[appID] ?? AppVolume()
        v.volume = min(max(volume, 0), 1)
        library.appVolumes[appID] = v
        audio.appVolumes = library.appVolumes
        scheduleSave()
    }

    func setMuted(_ muted: Bool, for appID: String) {
        var v = library.appVolumes[appID] ?? AppVolume()
        v.isMuted = muted
        library.appVolumes[appID] = v
        audio.appVolumes = library.appVolumes
        scheduleSave()
    }

    // MARK: Device links

    func setLinkedPreset(_ presetID: UUID, forDevice uid: String) {
        guard let i = library.deviceLinks.firstIndex(where: { $0.uid == uid }) else { return }
        library.deviceLinks[i].presetID = presetID
        if uid == deviceUID { library.drafts[uid] = nil; select(presetID: presetID) }
        scheduleSave()
    }

    func setLinkEnabled(_ enabled: Bool, forDevice uid: String) {
        guard let i = library.deviceLinks.firstIndex(where: { $0.uid == uid }) else { return }
        library.deviceLinks[i].isEnabled = enabled
        scheduleSave()
    }

    // MARK: Presets

    func select(presetID: UUID) {
        guard let p = library.preset(id: presetID) else { return }
        preset = p
        selectedBandID = p.bands.first?.id
        if let uid = deviceUID { library.drafts[uid] = nil }
        presetChanged(markDraft: false)
    }

    /// Links the current preset to the current output device (ADR-0006).
    func linkToCurrentDevice() {
        guard let device = audio.device else { return }
        if hasUnsavedChanges { saveCurrent() }
        library.linkDevice(uid: device.uid, name: device.name, presetID: preset.id)
        library.drafts[device.uid] = nil
        scheduleSave()
    }

    /// Saves edits. A built-in preset becomes a user copy.
    func saveCurrent() {
        let saved = library.save(preset)
        preset = saved
        if let uid = deviceUID { library.drafts[uid] = nil }
        scheduleSave()
    }

    func saveAsNew(name: String) {
        preset = library.save(preset, asNewNamed: name)
        if let uid = deviceUID { library.drafts[uid] = nil }
        scheduleSave()
    }

    /// Imports a headphone correction ("ParametricEQ.txt" from AutoEQ) as a new preset (F12).
    func importAutoEQ(from url: URL) throws {
        let text = try String(contentsOf: url, encoding: .utf8)
        var name = url.deletingPathExtension().lastPathComponent
        for suffix in [" ParametricEQ", "ParametricEQ"] where name.hasSuffix(suffix) {
            name = String(name.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
        }
        if name.isEmpty { name = url.deletingLastPathComponent().lastPathComponent }
        let imported = try AutoEQImport.preset(from: text, name: name)
        preset = library.save(imported, asNewNamed: name)
        selectedBandID = preset.bands.first?.id
        if let uid = deviceUID { library.drafts[uid] = nil }
        if eqMode == .simple { eqMode = .advanced }
        presetChanged(markDraft: false)
        showToast(String(localized: "Imported “\(name)” · \(imported.bands.count) bands"))
    }

    func importAutoEQWithPanel() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Import AutoEQ Profile")
        panel.message = String(localized: "Choose a ParametricEQ.txt file from AutoEQ.")
        panel.allowedContentTypes = [.plainText]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try importAutoEQ(from: url)
        } catch AutoEQImport.Failure.tooManyFilters(let count) {
            showToast(String(localized: "The file has \(count) filters. Calmix supports \(EQPreset.maxBands)."))
        } catch {
            showToast(String(localized: "This file is not an AutoEQ ParametricEQ.txt file."))
        }
    }

    func revert() {
        if let saved = savedPreset { preset = saved }
        presetChanged(markDraft: false)
        if let uid = deviceUID { library.drafts[uid] = nil }
    }

    func deleteCurrentPreset() {
        guard !preset.isBuiltIn else { return }
        library.deletePreset(id: preset.id)
        select(presetID: EQPreset.flatID)
    }

    // MARK: Bands

    func update(_ band: EQBand) {
        guard let i = preset.bands.firstIndex(where: { $0.id == band.id }) else { return }
        preset.bands[i] = band.clamped()
        presetChanged(markDraft: true)
    }

    func addBand(frequency: Double = 1_000, gain: Double = 0) {
        guard preset.bands.count < EQPreset.maxBands else { return }
        let band = EQBand(frequency: frequency, gain: gain, q: 1).clamped()
        preset.bands.append(band)
        preset.bands.sort { $0.frequency < $1.frequency }
        selectedBandID = band.id
        presetChanged(markDraft: true)
    }

    func removeBand(id: UUID) {
        preset.bands.removeAll { $0.id == id }
        if selectedBandID == id { selectedBandID = preset.bands.first?.id }
        presetChanged(markDraft: true)
    }

    func setPreamp(_ db: Double) {
        preset.preamp = min(max(db, -24), 12)
        presetChanged(markDraft: true)
    }

    // MARK: Private

    private func applyToAudio() { audio.apply(activePreset) }

    private func presetChanged(markDraft: Bool) {
        applyToAudio()
        if markDraft, let uid = deviceUID { library.drafts[uid] = preset }
        scheduleSave()
    }

    private func deviceChanged(_ device: OutputDevice) {
        let next = library.preset(forDevice: device.uid)
        preset = next
        selectedBandID = next.bands.first?.id
        applyToAudio()
        showToast("\(device.name) · \(next.name)")
    }

    private func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            try? self.store.save(self.library)
        }
    }

    func saveNow() {
        saveTask?.cancel()
        try? store.save(library)
    }
}
