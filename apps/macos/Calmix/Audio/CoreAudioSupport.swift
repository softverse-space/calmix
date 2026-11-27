import CalmixCore
import CoreAudio
import Foundation

/// Thin helpers over the Core Audio property API. Call them only on the `AudioWorker` queue:
/// a call can block for a long time when `coreaudiod` does not answer.
enum CoreAudio {
    struct Failure: Error, CustomStringConvertible {
        let what: String
        let status: OSStatus
        var description: String { "\(what) failed (\(status))" }
    }

    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func check(_ status: OSStatus, _ what: String) throws {
        guard status == noErr else { throw Failure(what: what, status: status) }
    }

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func value<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                          _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                          initial: T) throws -> T {
        var addr = address(selector, scope)
        var size = UInt32(MemoryLayout<T>.size)
        var result = initial
        try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &result), "get property \(selector)")
        return result
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = address(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var ref: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &ref) == noErr else { return nil }
        return ref?.takeRetainedValue() as String?
    }

    static func array<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                          _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                          of: T.Type) -> [T] {
        var addr = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<T>.stride
        return [T](unsafeUninitializedCapacity: count) { buffer, initialized in
            initialized = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, buffer.baseAddress!) == noErr
                ? Int(size) / MemoryLayout<T>.stride : 0
        }
    }

    static func defaultOutputDevice() -> AudioObjectID? {
        let id = (try? value(system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0))) ?? 0
        return id == kAudioObjectUnknown ? nil : id
    }

    static func processObject(pid: pid_t) throws -> AudioObjectID {
        var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var pid = pid
        var object = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(system, &addr, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object),
                  "translate PID")
        return object
    }

    /// Reads the process list. PID and bundle ID never change for a process object, so `cache` keeps them
    /// between calls. That halves the requests to `coreaudiod` at the 4 Hz poll.
    static func audioProcesses(cache: inout [AudioObjectID: (pid: pid_t, bundleID: String)]) -> [AudioProcessInfo] {
        let ids = array(system, kAudioHardwarePropertyProcessObjectList, of: AudioObjectID.self)
        let live = Set(ids)
        cache = cache.filter { live.contains($0.key) }
        return ids.map { id in
            let fixed = cache[id] ?? {
                let v = (pid: (try? value(id, kAudioProcessPropertyPID, initial: pid_t(0))) ?? 0,
                         bundleID: string(id, kAudioProcessPropertyBundleID) ?? "")
                if !v.bundleID.isEmpty { cache[id] = v }
                return v
            }()
            return AudioProcessInfo(
                pid: fixed.pid,
                bundleID: fixed.bundleID,
                isRunningInput: ((try? value(id, kAudioProcessPropertyIsRunningInput, initial: UInt32(0))) ?? 0) != 0,
                isRunningOutput: ((try? value(id, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0))) ?? 0) != 0,
                objectID: id)
        }
    }
}

/// An output device, read once.
struct OutputDevice: Equatable, Sendable {
    let id: AudioObjectID
    let uid: String
    let name: String
    let transportType: UInt32
    let sampleRate: Double
    let inputStreamCount: Int

    init?(id: AudioObjectID) {
        guard let uid = CoreAudio.string(id, kAudioDevicePropertyDeviceUID) else { return nil }
        self.id = id
        self.uid = uid
        name = CoreAudio.string(id, kAudioObjectPropertyName) ?? "Output"
        transportType = (try? CoreAudio.value(id, kAudioDevicePropertyTransportType, initial: UInt32(0))) ?? 0
        sampleRate = (try? CoreAudio.value(id, kAudioDevicePropertyNominalSampleRate, initial: Float64(48_000))) ?? 48_000
        inputStreamCount = CoreAudio.array(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput,
                                           of: AudioStreamID.self).count
    }

    var isBluetooth: Bool {
        transportType == kAudioDeviceTransportTypeBluetooth || transportType == kAudioDeviceTransportTypeBluetoothLE
    }

    var isVirtual: Bool { transportType == kAudioDeviceTransportTypeVirtual || uid.contains("eqMac") }

    var systemImage: String {
        switch transportType {
        case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "headphones"
        case kAudioDeviceTransportTypeAirPlay: "airplayaudio"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "display"
        case kAudioDeviceTransportTypeUSB: "hifispeaker"
        default: "speaker.wave.2"
        }
    }
}
