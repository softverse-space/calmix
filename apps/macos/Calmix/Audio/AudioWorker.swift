import CalmixCore
import CoreAudio
import Dispatch
import Foundation

/// Runs every Core Audio call on one serial queue, away from the main thread.
/// When `coreaudiod` does not answer, a call can block for minutes (spike 2 incident).
/// Then only this queue waits. The menu-bar UI stays responsive.
actor AudioWorker {
    private let queue = DispatchSerialQueue(label: "sk.softverse.Calmix.audio-worker", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var graph: TapGraph?
    private var listening = false
    private var processCache: [AudioObjectID: (pid: pid_t, bundleID: String)] = [:]

    struct Snapshot: Sendable {
        var device: OutputDevice?
        var processes: [AudioProcessInfo]
        /// Filled only when asked, because it reads every device.
        var outputDevices: [OutputDevice]?
    }

    struct GraphInfo: Sendable {
        var device: OutputDevice
        var excluded: TapTarget
        var appTaps: [TapTarget]
        var isProbe: Bool
        var sampleRate: Double
    }

    /// Adds the listener for the default output device once. The handler runs on the main actor.
    func installListener(_ handler: @escaping @Sendable () -> Void) {
        guard !listening else { return }
        listening = true
        var addr = CoreAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(CoreAudio.system, &addr, queue) { _, _ in handler() }
    }

    func snapshot(includeDevices: Bool) -> Snapshot {
        Snapshot(device: CoreAudio.defaultOutputDevice().flatMap(OutputDevice.init(id:)),
                 processes: CoreAudio.audioProcesses(cache: &processCache),
                 outputDevices: includeDevices ? Self.outputDevices() : nil)
    }

    /// Real output devices. Calmix's own aggregate devices are not in the list.
    private static func outputDevices() -> [OutputDevice] {
        CoreAudio.array(CoreAudio.system, kAudioHardwarePropertyDevices, of: AudioObjectID.self)
            .filter { !CoreAudio.array($0, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput, of: AudioStreamID.self).isEmpty }
            .compactMap(OutputDevice.init(id:))
            .filter { !$0.uid.hasPrefix("sk.softverse.") && $0.transportType != kAudioDeviceTransportTypeAggregate }
    }

    /// Changes the macOS default output. Only after a user click.
    func setDefaultOutput(_ device: OutputDevice) {
        var id = device.id
        var addr = CoreAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectSetPropertyData(CoreAudio.system, &addr, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id)
    }

    var currentGraph: GraphInfo? {
        graph.map { GraphInfo(device: $0.device, excluded: $0.excluded, appTaps: $0.appTaps, isProbe: $0.isProbe, sampleRate: $0.sampleRate) }
    }

    /// Nominal sample rate of the device now, to detect a format change.
    func sampleRate(of device: OutputDevice) -> Double? {
        try? CoreAudio.value(device.id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0))
    }

    func start(device: OutputDevice, excluded: TapTarget, appTaps: [TapTarget], probe: Bool,
               engine: RealtimeEngine) throws -> GraphInfo {
        stop()
        let g = try TapGraph(device: device, excluded: excluded, appTaps: appTaps, probe: probe, engine: engine)
        graph = g
        return GraphInfo(device: device, excluded: excluded, appTaps: g.appTaps, isProbe: probe, sampleRate: g.sampleRate)
    }

    func stop() {
        graph?.destroy()
        graph = nil
    }
}
