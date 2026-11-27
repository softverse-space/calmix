import AudioToolbox
import CoreAudio
import Foundation

/// What one tap holds: process objects that run now, plus bundle IDs for processes that start later.
/// `bundleIDs` alone does not match helper processes such as "Google Chrome Helper" (ADR-0015).
struct TapTarget: Equatable, Sendable {
    var bundleIDs: [String]
    var processes: [AudioObjectID]
}

/// One running audio path: global process tap → private aggregate device → IOProc → real output device.
/// Created and destroyed only on the `AudioWorker` queue, never on the main thread (ADR-0003, ADR-0011).
/// See docs/spikes/01-tap-passthrough.md.
final class TapGraph {
    let device: OutputDevice
    let excluded: TapTarget
    /// Per-app taps, in aggregate order after the global tap.
    let appTaps: [TapTarget]
    /// Probe: the tap does not mute apps and the IOProc writes silence. Used to test the permission safely.
    let isProbe: Bool
    private(set) var sampleRate: Double = 48_000
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var appTapIDs: [AudioObjectID] = []
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?

    /// IO buffer size. 128 frames ≈ 8 ms added latency (spike 1). Bluetooth gets more.
    private var bufferFrames: UInt32 { device.isBluetooth ? 512 : 128 }

    init(device: OutputDevice, excluded: TapTarget, appTaps: [TapTarget], probe: Bool = false,
         engine: RealtimeEngine) throws {
        self.device = device
        self.excluded = excluded
        self.appTaps = probe ? [] : Array(appTaps.prefix(RealtimeEngine.maxTaps - 1))
        isProbe = probe
        do {
            try build(engine: engine)
        } catch {
            destroy()
            throw error
        }
    }

    private func build(engine: RealtimeEngine) throws {
        // 1. Tap: every process except Calmix and the excluded apps. Audio of tapped processes is muted
        //    only while Calmix reads the tap, so a crash or quit gives the sound back at once.
        let me = try CoreAudio.processObject(pid: getpid())
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses:
            [me] + excluded.processes + appTaps.flatMap(\.processes))
        description.uuid = UUID()
        description.name = "Calmix"
        description.muteBehavior = isProbe ? .unmuted : .mutedWhenTapped
        description.isPrivate = true
        // Apps with an own tap are not in the global tap.
        description.bundleIDs = excluded.bundleIDs + appTaps.flatMap(\.bundleIDs)
        var tap = AudioObjectID(kAudioObjectUnknown)
        try CoreAudio.check(AudioHardwareCreateProcessTap(description, &tap), "create process tap")
        tapID = tap

        // 1b. One tap per mixer app, so the app gets its own volume and meter.
        //     `processRestoreEnabled` keeps the app in its tap when it restarts.
        var tapUIDs = [description.uuid.uuidString]
        for target in appTaps {
            let app = CATapDescription(stereoMixdownOfProcesses: target.processes)
            app.uuid = UUID()
            app.name = "Calmix app"
            app.bundleIDs = target.bundleIDs
            app.isProcessRestoreEnabled = true
            app.muteBehavior = .mutedWhenTapped
            app.isPrivate = true
            var id = AudioObjectID(kAudioObjectUnknown)
            try CoreAudio.check(AudioHardwareCreateProcessTap(app, &id), "create app tap")
            appTapIDs.append(id)
            tapUIDs.append(app.uuid.uuidString)
        }

        // 2. Private aggregate device. The real device is the clock. Other apps cannot see it.
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Calmix",
            kAudioAggregateDeviceUIDKey: "sk.softverse.Calmix.aggregate.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: device.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: device.uid]],
            kAudioAggregateDeviceTapListKey: tapUIDs.map { [kAudioSubTapDriftCompensationKey: true,
                                                             kAudioSubTapUIDKey: $0] },
        ]
        var aggregateDevice = AudioObjectID(kAudioObjectUnknown)
        try CoreAudio.check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateDevice),
                            "create aggregate device")
        aggregateID = aggregateDevice
        sampleRate = (try? CoreAudio.value(aggregateDevice, kAudioDevicePropertyNominalSampleRate,
                                           initial: Float64(device.sampleRate))) ?? device.sampleRate

        var frames = bufferFrames
        var addr = CoreAudio.address(kAudioDevicePropertyBufferFrameSize)
        AudioObjectSetPropertyData(aggregateDevice, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)

        // 3. IOProc. The device's own input streams come first in the aggregate input; the tap follows.
        engine.prepareForNewGraph(tapBufferIndex: device.inputStreamCount, tapCount: tapUIDs.count)
        engine.outputMuted.store(isProbe, ordering: .relaxed)
        var proc: AudioDeviceIOProcID?
        try CoreAudio.check(AudioDeviceCreateIOProcIDWithBlock(&proc, aggregateDevice, nil, Self.ioBlock(engine)),
                            "create IOProc")
        procID = proc
        if device.inputStreamCount > 0, let proc {
            switchOffDeviceInputs(aggregate: aggregateDevice, proc: proc)
        }
        try CoreAudio.check(AudioDeviceStart(aggregateDevice, proc), "start aggregate device")
    }

    /// The IO block is created outside any actor. A closure inside an isolated method
    /// inherits the isolation, and Swift 6 traps on the IO thread (spike 1).
    nonisolated private static func ioBlock(_ engine: RealtimeEngine) -> AudioDeviceIOBlock {
        { _, inData, inTime, outData, outTime in engine.process(inData, inTime, outData, outTime) }
    }

    /// A USB DAC or headset can have a microphone. Calmix never opens a microphone (ADR-0004).
    private func switchOffDeviceInputs(aggregate: AudioObjectID, proc: AudioDeviceIOProcID) {
        let total = CoreAudio.array(aggregate, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput,
                                    of: AudioStreamID.self).count
        guard total > 0 else { return }
        let offset = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn) ?? 12
        let size = offset + MemoryLayout<UInt32>.size * total
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { raw.deallocate() }
        let usage = raw.bindMemory(to: AudioHardwareIOProcStreamUsage.self, capacity: 1)
        usage.pointee.mIOProc = unsafeBitCast(proc, to: UnsafeMutableRawPointer.self)
        usage.pointee.mNumberStreams = UInt32(total)
        let flags = (raw + offset).bindMemory(to: UInt32.self, capacity: total)
        for i in 0..<total { flags[i] = i < device.inputStreamCount ? 0 : 1 }
        var addr = CoreAudio.address(kAudioDevicePropertyIOProcStreamUsage, kAudioObjectPropertyScopeInput)
        AudioObjectSetPropertyData(aggregate, &addr, 0, nil, UInt32(size), raw)
    }

    func destroy() {
        if aggregateID != kAudioObjectUnknown, let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
        appTapIDs.forEach { AudioHardwareDestroyProcessTap($0) }
        appTapIDs = []
    }
}
