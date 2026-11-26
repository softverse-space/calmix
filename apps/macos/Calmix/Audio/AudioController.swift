import AppKit
import CalmixCore
import CoreAudio
import Foundation
import Observation
import os

/// Owns the audio path. Decides when the tap runs: on/off switch, call guard, output device, sleep.
@MainActor
@Observable
final class AudioController {
    enum Status: Equatable {
        case off
        case running
        case callBypass(app: String)
        case noDevice
        case failed(String)
    }

    private(set) var status: Status = .off
    private(set) var device: OutputDevice?
    private(set) var latencyMilliseconds: Double?
    /// Apps that play audio now (for the mixer list). Calmix itself is not in the list.
    private(set) var playingProcesses: [AudioProcessInfo] = []

    var isEnabled = true { didSet { evaluate() } }
    var keepEQDuringCalls = false { didSet { evaluate() } }
    var excludedApps: [String] = ExclusionRules.defaultCallApps { didSet { evaluate() } }
    /// Called when the default output device changes, before the new graph starts.
    var onDeviceChange: ((OutputDevice) -> Void)?

    @ObservationIgnored let engine = RealtimeEngine()
    @ObservationIgnored private var graph: TapGraph?
    @ObservationIgnored private var preset: EQPreset?
    @ObservationIgnored private var processes: [AudioProcessInfo] = []
    @ObservationIgnored private var callApp: String?
    @ObservationIgnored private var lastCallInput: Date?
    @ObservationIgnored private var isSleeping = false
    @ObservationIgnored private var lastWatchdogRebuild = Date.distantPast
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var tick = 0
    @ObservationIgnored private let log = Logger(subsystem: "sk.softverse.Calmix", category: "audio")

    /// Time without call input before the EQ comes back (spike 2).
    private let callReleaseDelay: TimeInterval = 2

    func start() {
        var addr = CoreAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(CoreAudio.system, &addr, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refreshDevice() }
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isSleeping = true
                self?.evaluate()
            }
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                self?.isSleeping = false
                self?.refreshDevice()
            }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        refreshDevice()
    }

    /// Removes the tap. Sound plays without Calmix at once.
    func shutdown() {
        pollTimer?.invalidate()
        teardown()
    }

    /// Sends a preset to the audio thread.
    func apply(_ preset: EQPreset) {
        self.preset = preset
        publish()
    }

    /// The panic button and the sleep path use the same teardown.
    func rebuild(reason: String) {
        log.notice("Rebuild: \(reason, privacy: .public)")
        teardown()
        evaluate()
    }

    // MARK: - Private

    private func publish() {
        guard let preset else { return }
        let rate = graph?.sampleRate ?? device?.sampleRate ?? 48_000
        let bands = preset.bands.filter(\.isEnabled).prefix(RealtimeEngine.maxBands)
        let coefficients = bands.map { BiquadCoefficients(band: $0, sampleRate: rate) }
        let preamp = preset.preamp + EQResponse.automaticHeadroom(bands: Array(bands), sampleRate: rate)
        engine.publish(coefficients: coefficients, preampDB: preamp, bypass: false)
    }

    private func refreshDevice() {
        let new = CoreAudio.defaultOutputDevice().flatMap(OutputDevice.init(id:))
        guard new != device else { evaluate(); return }
        device = new
        if let new {
            log.notice("Output device: \(new.name, privacy: .public)")
            onDeviceChange?(new)
        }
        teardown()
        evaluate()
    }

    private func poll() {
        tick += 1
        processes = CoreAudio.audioProcesses()
        let me = getpid()
        playingProcesses = processes.filter { $0.isRunningOutput && $0.pid != me && !$0.bundleID.isEmpty }

        // Call guard (ADR-0004).
        if let call = ExclusionRules.callProcesses(processes, ownPID: me).first {
            lastCallInput = Date()
            callApp = Self.appName(for: call)
        } else if let last = lastCallInput, Date().timeIntervalSince(last) >= callReleaseDelay {
            lastCallInput = nil
            callApp = nil
        }

        // Sample rate change on the current device (every second).
        if tick % 4 == 0, let device, let graph {
            let rate = (try? CoreAudio.value(device.id, kAudioDevicePropertyNominalSampleRate,
                                             initial: Float64(0))) ?? graph.sampleRate
            if rate > 0, rate != graph.sampleRate {
                refreshDeviceAfterFormatChange()
                return
            }
        }

        evaluate()
        watchdog()
        if let graph {
            let frames = engine.latencyFrames
            latencyMilliseconds = frames > 0 ? Double(frames) / graph.sampleRate * 1000 : nil
        }
    }

    private func refreshDeviceAfterFormatChange() {
        device = CoreAudio.defaultOutputDevice().flatMap(OutputDevice.init(id:))
        rebuild(reason: "sample rate changed")
    }

    /// Brings the graph in line with the wanted state.
    private func evaluate() {
        guard let device else {
            teardown()
            status = .noDevice
            return
        }
        let inCall = callApp != nil && !keepEQDuringCalls
        guard isEnabled, !isSleeping, !inCall else {
            teardown()
            status = inCall ? .callBypass(app: callApp ?? "Call") : .off
            return
        }
        let exclusions = ExclusionRules.tapExclusions(roots: excludedApps, processes: processes)
        if let graph, graph.device == device, graph.excludedBundleIDs == exclusions { return }
        teardown()
        do {
            graph = try TapGraph(device: device, excludedBundleIDs: exclusions, engine: engine)
            publish()
            status = .running
            log.notice("Running on \(device.name, privacy: .public), \(exclusions.count) excluded bundle IDs")
        } catch {
            log.error("Start failed: \(String(describing: error), privacy: .public)")
            status = .failed(String(describing: error))
        }
    }

    private func teardown() {
        graph?.destroy()
        graph = nil
        latencyMilliseconds = nil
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
        rebuild(reason: "tap delivers silence while apps play")
    }

    static func appName(for process: AudioProcessInfo) -> String {
        if let app = NSRunningApplication(processIdentifier: process.pid), let name = app.localizedName { return name }
        if process.bundleID.hasPrefix("com.microsoft.teams") { return "Microsoft Teams" }
        if process.bundleID.hasPrefix("us.zoom") { return "Zoom" }
        return process.bundleID.split(separator: ".").last.map(String.init) ?? "Call"
    }
}
