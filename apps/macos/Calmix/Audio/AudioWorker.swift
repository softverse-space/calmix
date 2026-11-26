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

    struct Snapshot: Sendable {
        var device: OutputDevice?
        var processes: [AudioProcessInfo]
    }

    struct GraphInfo: Sendable {
        var device: OutputDevice
        var excluded: [String]
        var sampleRate: Double
    }

    /// Adds the listener for the default output device once. The handler runs on the main actor.
    func installListener(_ handler: @escaping @Sendable () -> Void) {
        guard !listening else { return }
        listening = true
        var addr = CoreAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(CoreAudio.system, &addr, queue) { _, _ in handler() }
    }

    func snapshot() -> Snapshot {
        Snapshot(device: CoreAudio.defaultOutputDevice().flatMap(OutputDevice.init(id:)),
                 processes: CoreAudio.audioProcesses())
    }

    var currentGraph: GraphInfo? {
        graph.map { GraphInfo(device: $0.device, excluded: $0.excludedBundleIDs, sampleRate: $0.sampleRate) }
    }

    /// Nominal sample rate of the device now, to detect a format change.
    func sampleRate(of device: OutputDevice) -> Double? {
        try? CoreAudio.value(device.id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0))
    }

    func start(device: OutputDevice, excluded: [String], engine: RealtimeEngine) throws -> GraphInfo {
        stop()
        let g = try TapGraph(device: device, excludedBundleIDs: excluded, engine: engine)
        graph = g
        return GraphInfo(device: device, excluded: excluded, sampleRate: g.sampleRate)
    }

    func stop() {
        graph?.destroy()
        graph = nil
    }
}
