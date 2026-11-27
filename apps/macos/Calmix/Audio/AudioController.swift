import AppKit
import CalmixCore
import CoreAudio
import Foundation
import Observation
import os

/// Decides when the tap runs: on/off switch, call guard, output device, sleep.
/// All Core Audio work runs on `AudioWorker`. This class only keeps state and never blocks the main thread.
@MainActor
@Observable
final class AudioController {
    enum Status: Equatable {
        case starting
        case off
        case running
        case callBypass(app: String)
        case noDevice
        case failed(String)
        /// `coreaudiod` does not answer. Sound plays without Calmix.
        case notResponding
        /// The tap gets no sound while apps play. Most likely the System Audio Recording permission is missing.
        /// Calmix runs a probe that does not mute apps, so sound plays without the EQ.
        case noPermission
    }

    private(set) var status: Status = .starting
    private(set) var device: OutputDevice?
    private(set) var latencyMilliseconds: Double?
    /// Apps that play audio now (for the mixer list). Calmix itself is not in the list.
    private(set) var playingProcesses: [AudioProcessInfo] = []
    /// Every process with an audio connection, playing or not ("Show all apps").
    private(set) var audioClients: [AudioProcessInfo] = []
    /// Real output devices for the device menu in the header.
    private(set) var outputDevices: [OutputDevice] = []
    /// Peak level 0…1 per app bundle ID, for apps with an own tap.
    private(set) var appLevels: [String: Float] = [:]
    /// Mixer volumes per app bundle ID.
    var appVolumes: [String: AppVolume] = [:] { didSet { publish() } }

    var isEnabled = true { didSet { reconcile() } }
    var keepEQDuringCalls = false { didSet { reconcile() } }
    var excludedApps: [String] = ExclusionRules.defaultCallApps { didSet { reconcile() } }
    /// Called when the default output device changes, before the new graph starts.
    var onDeviceChange: ((OutputDevice) -> Void)?

    @ObservationIgnored let engine = RealtimeEngine()
    @ObservationIgnored private let worker = AudioWorker()
    @ObservationIgnored private var graph: AudioWorker.GraphInfo?
    @ObservationIgnored private var preset: EQPreset?
    @ObservationIgnored private var processes: [AudioProcessInfo] = []
    /// Excluded bundle IDs seen in this session. The set only grows, so helpers do not cause repeated rebuilds.
    @ObservationIgnored private var seenExclusions = Set<String>()
    /// Apps that played in this session, with the exact bundle IDs of their processes. Each gets an own tap.
    @ObservationIgnored private var knownApps: [String: Set<String>] = [:]
    @ObservationIgnored private var appOrder: [String] = []
    /// App IDs of the per-app taps of the running graph, in tap order (tap 1, 2, …).
    @ObservationIgnored private var graphAppIDs: [String] = []
    @ObservationIgnored private var callApp: String?
    @ObservationIgnored private var lastCallInput: Date?
    @ObservationIgnored private var isSleeping = false
    @ObservationIgnored private var forceRebuild = false
    @ObservationIgnored private var lastWatchdogRebuild = Date.distantPast
    @ObservationIgnored private var timers: [Timer] = []
    @ObservationIgnored private var tick = 0
    @ObservationIgnored private var pollStarted: Date?
    @ObservationIgnored private var reconcileStarted: Date?
    @ObservationIgnored private var reconcileAgain = false
    @ObservationIgnored private var rebuildCount = 0
    /// Probe mode (ADR-0014): set when the real graph gets no sound while apps play.
    @ObservationIgnored private var probeMode = false
    @ObservationIgnored private var graphStartedAt: Date?
    @ObservationIgnored private let log = Logger(subsystem: "sk.softverse.Calmix", category: "audio")

    /// Time without call input before the EQ comes back (spike 2).
    private let callReleaseDelay: TimeInterval = 2
    /// A Core Audio call that takes longer than this means `coreaudiod` does not answer.
    private let hangTimeout: TimeInterval = 4

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isSleeping = true
                self?.reconcile()
            }
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                self?.isSleeping = false
                self?.forceRebuild = true
                self?.poll()
            }
        }
        timers = [
            Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            },
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkForHang() }
            },
        ]
        let worker = worker
        Task { [weak self] in
            await worker.installListener { Task { @MainActor in self?.poll() } }
        }
        poll()
    }

    func shutdown() {
        timers.forEach { $0.invalidate() }
        // No wait: when the process ends, macOS removes the private tap and aggregate device,
        // and `.mutedWhenTapped` gives the sound back at once (spike 1).
    }

    /// Sends a preset to the audio thread.
    func apply(_ preset: EQPreset) {
        self.preset = preset
        publish()
    }

    func setDefaultOutput(_ device: OutputDevice) {
        Task {
            await worker.setDefaultOutput(device)
            poll()
        }
    }

    func rebuild(reason: String) {
        log.notice("Rebuild requested: \(reason, privacy: .public)")
        forceRebuild = true
        reconcile()
    }

    // MARK: - Polling

    private func poll() {
        guard pollStarted == nil else { return }
        pollStarted = Date()
        tick += 1
        let checkRate = tick % 4 == 0
        Task {
            let snapshot = await worker.snapshot(includeDevices: checkRate || outputDevices.isEmpty)
            var rateChanged = false
            if checkRate, let graph, let rate = await worker.sampleRate(of: graph.device), rate > 0, rate != graph.sampleRate {
                rateChanged = true
            }
            pollStarted = nil
            handle(snapshot, rateChanged: rateChanged)
        }
    }

    private func handle(_ snapshot: AudioWorker.Snapshot, rateChanged: Bool) {
        if status == .notResponding { status = .starting; forceRebuild = true }
        processes = snapshot.processes
        if let devices = snapshot.outputDevices, devices != outputDevices { outputDevices = devices }
        let me = getpid()
        let playing = processes.filter { $0.isRunningOutput && $0.pid != me && !$0.bundleID.isEmpty }
        if playing != playingProcesses { playingProcesses = playing }
        let clients = processes.filter { $0.pid != me && !$0.bundleID.isEmpty }
        if clients.map(\.bundleID) != audioClients.map(\.bundleID) { audioClients = clients }

        if snapshot.device?.uid != device?.uid || (rateChanged && snapshot.device != nil) {
            device = snapshot.device
            if let device = snapshot.device {
                log.notice("Output device: \(device.name, privacy: .public) \(Int(device.sampleRate)) Hz")
                if !rateChanged { onDeviceChange?(device) }
            }
            forceRebuild = true
        }

        // Call guard (ADR-0004).
        if let call = ExclusionRules.callProcesses(processes, ownPID: me).first {
            lastCallInput = Date()
            callApp = Self.appName(for: call)
        } else if let last = lastCallInput, Date().timeIntervalSince(last) >= callReleaseDelay {
            lastCallInput = nil
            callApp = nil
        }

        learnApps()
        updateLevels()
        watchdog()
        reconcile()
        if let graph {
            let frames = engine.latencyFrames
            latencyMilliseconds = frames > 0 ? Double(frames) / graph.sampleRate * 1000 : nil
        } else {
            latencyMilliseconds = nil
        }
    }

    private func checkForHang() {
        let now = Date()
        let stuck = [pollStarted, reconcileStarted].contains { $0.map { now.timeIntervalSince($0) > hangTimeout } ?? false }
        if stuck, status != .notResponding {
            log.error("Core Audio does not answer")
            status = .notResponding
        }
    }

    // MARK: - Reconcile

    /// Brings the graph in line with the wanted state. Runs one at a time.
    private func reconcile() {
        guard reconcileStarted == nil else { reconcileAgain = true; return }
        reconcileStarted = Date()
        Task {
            repeat {
                reconcileAgain = false
                await reconcileOnce()
            } while reconcileAgain
            reconcileStarted = nil
        }
    }

    private func reconcileOnce() async {
        guard let device else {
            await stopGraph()
            status = .noDevice
            return
        }
        let inCall = callApp != nil && !keepEQDuringCalls
        guard isEnabled, !isSleeping, !inCall else {
            await stopGraph()
            status = inCall ? .callBypass(app: callApp ?? "Call") : .off
            return
        }
        seenExclusions.formUnion(ExclusionRules.tapExclusions(roots: excludedApps, processes: processes))
        // Drop entries that the user removed from the list.
        seenExclusions = seenExclusions.filter { ExclusionRules.isExcluded($0, roots: excludedApps) }
        // Taps list the live process objects too: `bundleIDs` alone misses helpers (ADR-0015).
        let me = getpid()
        let others = processes.filter { $0.pid != me && !$0.bundleID.isEmpty && $0.objectID != 0 }
        let exclusions = TapTarget(
            bundleIDs: seenExclusions.sorted(),
            processes: others.filter { ExclusionRules.isExcluded($0.bundleID, roots: excludedApps) }.map(\.objectID).sorted())
        let appIDs = Array(appOrder.filter { !ExclusionRules.isExcluded($0, roots: excludedApps) }
            .prefix(RealtimeEngine.maxTaps - 1))
        let appTaps = appIDs.map { appID in
            let ids = (knownApps[appID] ?? []).filter { !ExclusionRules.isExcluded($0, roots: excludedApps) }
            let objects = others.filter { p in
                (ids.contains(p.bundleID) || ExclusionRules.matches(p.bundleID, root: appID))
                    && !ExclusionRules.isExcluded(p.bundleID, roots: excludedApps)
            }
            return TapTarget(bundleIDs: ids.sorted(), processes: objects.map(\.objectID).sorted())
        }
        let wantedTaps = probeMode ? [] : appTaps
        if !forceRebuild, let graph, graph.device.uid == device.uid, graph.excluded == exclusions,
           graph.appTaps == wantedTaps, graph.isProbe == probeMode {
            let wanted: Status = probeMode && probeLooksDenied ? .noPermission : .running
            if status != wanted { status = wanted }
            return
        }
        forceRebuild = false
        rebuildCount += 1
        do {
            graph = try await worker.start(device: device, excluded: exclusions, appTaps: wantedTaps, probe: probeMode,
                                           engine: engine)
            graphStartedAt = Date()
            graphAppIDs = probeMode ? [] : appIDs
            publish()
            status = .running
            log.notice("Running on \(device.name, privacy: .public), \(exclusions.processes.count) excluded processes, \(appTaps.count) app taps (\(appTaps.map { "\($0.processes.count)" }.joined(separator: "/"), privacy: .public) processes), build \(self.rebuildCount)")
        } catch {
            graph = nil
            log.error("Start failed: \(String(describing: error), privacy: .public)")
            status = .failed(String(describing: error))
        }
    }

    private func stopGraph() async {
        guard graph != nil else { return }
        graph = nil
        graphAppIDs = []
        graphStartedAt = nil
        await worker.stop()
    }

    private func publish() {
        guard let preset else { return }
        let rate = graph?.sampleRate ?? device?.sampleRate ?? 48_000
        let bands = preset.bands.filter(\.isEnabled)
        let coefficients = Array(bands.flatMap { BiquadCoefficients.stages(for: $0, sampleRate: rate) }
            .prefix(RealtimeEngine.maxBands))
        let preamp = preset.preamp + EQResponse.automaticHeadroom(bands: bands, sampleRate: rate)
        let tapGains = [1.0] + graphAppIDs.map { (appVolumes[$0] ?? AppVolume()).gain }
        engine.publish(coefficients: coefficients, preampDB: preamp, bypass: false, tapGains: tapGains)
    }

    /// Remembers each app that plays (and its helper bundle IDs). A new app or helper rebuilds the graph once.
    private func learnApps() {
        let me = getpid()
        let playing = processes.filter {
            $0.isRunningOutput && $0.pid != me && !$0.bundleID.isEmpty && !ExclusionRules.isExcluded($0.bundleID, roots: excludedApps)
        }
        guard !playing.isEmpty else { return }
        for group in MixerApp.group(playing) {
            if knownApps[group.appID] == nil { appOrder.append(group.appID) }
            knownApps[group.appID, default: []].formUnion(group.bundleIDs)
        }
    }

    private func updateLevels() {
        guard graph != nil, !graphAppIDs.isEmpty else {
            if !appLevels.isEmpty { appLevels = [:] }
            return
        }
        let peaks = engine.takeTapPeaks(count: graphAppIDs.count + 1)
        var levels: [String: Float] = [:]
        for (i, appID) in graphAppIDs.enumerated() where i + 1 < peaks.count {
            // Fall back slowly, so the meter does not flicker at 4 Hz.
            levels[appID] = max(min(peaks[i + 1], 1), (appLevels[appID] ?? 0) * 0.6)
        }
        appLevels = levels
        if tick % 20 == 0 {
            log.debug("Levels: \(levels.map { "\($0.key)=\(String(format: "%.3f", $0.value))" }.joined(separator: " "), privacy: .public) global=\(String(format: "%.3f", peaks.first ?? 0), privacy: .public)")
        }
    }

    /// True when an app that Calmix taps plays sound now.
    private var tappedAppPlays: Bool {
        let me = getpid()
        return processes.contains {
            $0.isRunningOutput && $0.pid != me && !$0.bundleID.isEmpty && !ExclusionRules.isExcluded($0.bundleID, roots: excludedApps)
        }
    }

    /// True after a tap delivered sound in this run: the permission is granted (ADR-0016).
    @ObservationIgnored private var permissionConfirmed = false
    /// True when a tap delivered sound in an earlier run.
    @ObservationIgnored private var permissionConfirmedBefore = UserDefaults.standard.bool(forKey: "audioCaptureConfirmed")

    /// The probe got no sound while apps play. An app can keep its output open and play silence
    /// (Spotify when paused), so after an earlier confirmation the probe waits longer (ADR-0016).
    private var probeLooksDenied: Bool {
        guard let graph, graph.isProbe, let start = graphStartedAt else { return false }
        let wait: TimeInterval = permissionConfirmedBefore ? 30 : 3
        return Date().timeIntervalSince(start) > wait && !engine.hasSignal.load(ordering: .relaxed) && tappedAppPlays
    }

    private func confirmPermission() {
        guard !permissionConfirmed else { return }
        permissionConfirmed = true
        if !permissionConfirmedBefore {
            permissionConfirmedBefore = true
            UserDefaults.standard.set(true, forKey: "audioCaptureConfirmed")
        }
    }

    /// Two jobs:
    /// 1. Permission (ADR-0014). The real graph mutes the apps it taps. Without the permission the tap gets
    ///    only zeros, so the user would hear nothing. When the real graph never gets sound while apps play,
    ///    switch to the probe, which does not mute. When the probe gets sound, go back to the real graph.
    /// 2. A tap can deliver only silence after a long uptime (risk R1). Rebuild when it had sound and then stops.
    private func watchdog() {
        guard let graph, let start = graphStartedAt else { return }
        let hadSignal = engine.hasSignal.load(ordering: .relaxed)
        if hadSignal { confirmPermission() }
        if graph.isProbe {
            if hadSignal {
                log.notice("Probe got sound. Back to the real graph.")
                probeMode = false
                forceRebuild = true
            } else if probeLooksDenied, status != .noPermission {
                log.notice("Probe gets no sound while apps play: permission probably missing")
                status = .noPermission
            }
            return
        }
        if !hadSignal {
            // Silence with a confirmed permission means the apps play silence. Do not probe.
            if !permissionConfirmed, Date().timeIntervalSince(start) > 3, tappedAppPlays {
                log.notice("Real graph got no sound in 3 s while apps play. Switch to the probe.")
                probeMode = true
                forceRebuild = true
            }
            return
        }
        let callbacksPerSecond = graph.sampleRate / 128
        guard Double(engine.consecutiveSilentCallbacks.load(ordering: .relaxed)) > callbacksPerSecond * 3 else { return }
        guard tappedAppPlays, Date().timeIntervalSince(lastWatchdogRebuild) > 10 else { return }
        lastWatchdogRebuild = Date()
        log.notice("Watchdog: the tap is silent while apps play")
        forceRebuild = true
    }

    static func appName(for process: AudioProcessInfo) -> String {
        if let app = NSRunningApplication(processIdentifier: process.pid), let name = app.localizedName { return name }
        if process.bundleID.hasPrefix("com.microsoft.teams") { return "Microsoft Teams" }
        if process.bundleID.hasPrefix("us.zoom") { return "Zoom" }
        return process.bundleID.split(separator: ".").last.map(String.init) ?? "Call"
    }
}
