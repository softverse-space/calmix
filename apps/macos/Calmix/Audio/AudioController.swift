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
    }

    private(set) var status: Status = .starting
    private(set) var device: OutputDevice?
    private(set) var latencyMilliseconds: Double?
    /// Apps that play audio now (for the mixer list). Calmix itself is not in the list.
    private(set) var playingProcesses: [AudioProcessInfo] = []
    /// Real output devices for the device menu in the header.
    private(set) var outputDevices: [OutputDevice] = []
    /// Peak level 0…1 per app bundle ID, for apps with an own tap.
    private(set) var appLevels: [String: Float] = [:]
    /// Mixer volumes per app bundle ID.
    var appVolumes: [String: AppVolume] = [:] { didSet { reconcile() } }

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
        playingProcesses = processes.filter { $0.isRunningOutput && $0.pid != me && !$0.bundleID.isEmpty }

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
        let exclusions = seenExclusions.sorted()
        if !forceRebuild, let graph, graph.device.uid == device.uid, graph.excluded == exclusions {
            if status != .running { status = .running }
            return
        }
        forceRebuild = false
        rebuildCount += 1
        do {
            graph = try await worker.start(device: device, excluded: exclusions, engine: engine)
            publish()
            status = .running
            log.notice("Running on \(device.name, privacy: .public), \(exclusions.count) exclusions, build \(self.rebuildCount)")
        } catch {
            graph = nil
            log.error("Start failed: \(String(describing: error), privacy: .public)")
            status = .failed(String(describing: error))
        }
    }

    private func stopGraph() async {
        guard graph != nil else { return }
        graph = nil
        await worker.stop()
    }

    private func publish() {
        guard let preset else { return }
        let rate = graph?.sampleRate ?? device?.sampleRate ?? 48_000
        let bands = Array(preset.bands.filter(\.isEnabled).prefix(RealtimeEngine.maxBands))
        let coefficients = bands.map { BiquadCoefficients(band: $0, sampleRate: rate) }
        let preamp = preset.preamp + EQResponse.automaticHeadroom(bands: bands, sampleRate: rate)
        engine.publish(coefficients: coefficients, preampDB: preamp, bypass: false)
    }

    /// A tap can deliver only silence after a long uptime (risk R1). Rebuild when apps play but the tap is silent.
    private func watchdog() {
        guard let graph else { return }
        let callbacksPerSecond = graph.sampleRate / 128
        guard Double(engine.consecutiveSilentCallbacks.load(ordering: .relaxed)) > callbacksPerSecond * 3 else { return }
        let me = getpid()
        let tappedPlaying = processes.contains {
            $0.isRunningOutput && $0.pid != me && !ExclusionRules.isExcluded($0.bundleID, roots: excludedApps)
        }
        guard tappedPlaying, Date().timeIntervalSince(lastWatchdogRebuild) > 10 else { return }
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
