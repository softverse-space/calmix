// Spike 1 – Core Audio process tap + private aggregate device passthrough.
// Throwaway code. It answers the questions in docs/spikes/01-tap-passthrough.md.
// References: Apple "Capturing system audio with Core Audio taps", CoreAudio headers
// (AudioHardware.h, CATapDescription.h), W3C Audio EQ Cookbook (RBJ biquads).

import AudioToolbox
import CoreAudio
import Foundation
import Synchronization

// MARK: - Options

struct Options {
    var seconds: Double = 0          // 0 = run until SIGINT / SIGTERM
    var bassDB: Double = 0           // low shelf at 100 Hz, 0 = off
    var gainDB: Double = 0           // output gain
    var exclude: [String] = []       // bundle IDs to exclude (macOS 26+)
    var muted = true                 // false = capture only (.unmuted), for comparison
    var disableDeviceInputs = true   // switch off input streams of the real device in the aggregate
    var bufferFrames: UInt32 = 0     // 0 = keep the device default
    var callGuard = false            // remove the tap while any process uses audio input

    static func parse() -> Options {
        var o = Options()
        var it = CommandLine.arguments.dropFirst().makeIterator()
        while let a = it.next() {
            switch a {
            case "--seconds": o.seconds = Double(it.next() ?? "") ?? 0
            case "--bass": o.bassDB = Double(it.next() ?? "") ?? 0
            case "--gain": o.gainDB = Double(it.next() ?? "") ?? 0
            case "--exclude": o.exclude.append(it.next() ?? "")
            case "--unmuted": o.muted = false
            case "--keep-device-inputs": o.disableDeviceInputs = false
            case "--call-guard": o.callGuard = true
            case "--call-apps":
                o.exclude += ["com.microsoft.teams2", "com.microsoft.teams", "us.zoom.xos", "com.apple.FaceTime",
                              "com.cisco.webexmeetingsapp", "com.webex.meetingmanager", "com.tinyspeck.slackmacgap"]
            case "--buffer": o.bufferFrames = UInt32(it.next() ?? "") ?? 0
            default: log("Unknown option \(a)")
            }
        }
        return o
    }
}

let startTime = Date()

func log(_ s: String) {
    print(String(format: "[%7.3f] ", Date().timeIntervalSince(startTime)) + s)
    fflush(stdout)
}

// MARK: - Core Audio property helpers

struct CAError: Error, CustomStringConvertible {
    let what: String
    let status: OSStatus
    var description: String { "\(what) failed: \(status) (\(fourCC(UInt32(bitPattern: status))))" }
}

func check(_ status: OSStatus, _ what: String) throws {
    guard status == noErr else { throw CAError(what: what, status: status) }
}

func fourCC(_ v: UInt32) -> String {
    let bytes = [24, 16, 8, 0].map { UInt8((v >> UInt32($0)) & 0xFF) }
    if bytes.allSatisfy({ $0 >= 32 && $0 < 127 }) { return String(decoding: bytes, as: UTF8.self) }
    return String(v)
}

func address(_ selector: AudioObjectPropertySelector,
             _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func getValue<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                 _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, initial: T) throws -> T {
    var addr = address(selector, scope)
    var size = UInt32(MemoryLayout<T>.size)
    var value = initial
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value), "get \(fourCC(selector))")
    return value
}

func getString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String {
    var addr = address(selector)
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var ref: Unmanaged<CFString>?
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &ref), "get \(fourCC(selector))")
    return ref?.takeRetainedValue() as String? ?? ""
}

func getArray<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                 _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, of: T.Type) -> [T] {
    var addr = address(selector, scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
    let count = Int(size) / MemoryLayout<T>.stride
    let buffer = UnsafeMutablePointer<T>.allocate(capacity: count)
    defer { buffer.deallocate() }
    guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, buffer) == noErr else { return [] }
    return Array(UnsafeBufferPointer(start: buffer, count: count))
}

let systemObject = AudioObjectID(kAudioObjectSystemObject)

func defaultOutputDevice() throws -> AudioObjectID {
    try getValue(systemObject, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0))
}

func processObject(for pid: pid_t) throws -> AudioObjectID {
    var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
    var pid = pid
    var object = AudioObjectID(0)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    try check(AudioObjectGetPropertyData(systemObject, &addr, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object),
              "translate PID to process object")
    return object
}

struct DeviceInfo {
    let id: AudioObjectID
    let uid: String
    let name: String
    let transport: String
    let sampleRate: Double
    let bufferFrames: UInt32
    let outputLatency: UInt32
    let outputSafety: UInt32
    let outputStreamLatency: UInt32
    let inputStreams: Int
    let outputStreams: Int

    init(_ id: AudioObjectID) throws {
        self.id = id
        uid = try getString(id, kAudioDevicePropertyDeviceUID)
        name = (try? getString(id, kAudioObjectPropertyName)) ?? "?"
        transport = fourCC((try? getValue(id, kAudioDevicePropertyTransportType, initial: UInt32(0))) ?? 0)
        sampleRate = (try? getValue(id, kAudioDevicePropertyNominalSampleRate, initial: Float64(0))) ?? 0
        bufferFrames = (try? getValue(id, kAudioDevicePropertyBufferFrameSize, initial: UInt32(0))) ?? 0
        outputLatency = (try? getValue(id, kAudioDevicePropertyLatency, kAudioObjectPropertyScopeOutput, initial: UInt32(0))) ?? 0
        outputSafety = (try? getValue(id, kAudioDevicePropertySafetyOffset, kAudioObjectPropertyScopeOutput, initial: UInt32(0))) ?? 0
        let outStreams = getArray(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput, of: AudioStreamID.self)
        outputStreams = outStreams.count
        outputStreamLatency = outStreams.first.flatMap { try? getValue($0, kAudioStreamPropertyLatency, initial: UInt32(0)) } ?? 0
        inputStreams = getArray(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput, of: AudioStreamID.self).count
    }

    var summary: String {
        "\"\(name)\" uid=\(uid) transport=\(transport) rate=\(Int(sampleRate)) buffer=\(bufferFrames) "
            + "outLatency=\(outputLatency) outSafety=\(outputSafety) outStreamLatency=\(outputStreamLatency) "
            + "streams in/out=\(inputStreams)/\(outputStreams)"
    }
}

// MARK: - Realtime engine

/// Owns all state that the IO thread touches. No allocation, no locks, no logging in `process`.
final class Engine: @unchecked Sendable {
    let bypass = Atomic<Bool>(false)
    let callbacks = Atomic<UInt64>(0)
    let zeroCallbacks = Atomic<UInt64>(0)
    let consecutiveZero = Atomic<UInt64>(0)
    let peakBits = Atomic<UInt32>(0)
    let delayFrames = Atomic<Int64>(-1)
    let inputLayout = Atomic<UInt64>(0)   // buffers << 32 | channels of first tap buffer
    let outputLayout = Atomic<UInt64>(0)

    let tapBufferStart: Int
    let gain: Double
    let eqOn: Bool
    let b0, b1, b2, a1, a2: Double
    let state = UnsafeMutablePointer<Double>.allocate(capacity: 4)

    init(sampleRate: Double, bassDB: Double, gainDB: Double, tapBufferStart: Int) {
        self.tapBufferStart = tapBufferStart
        gain = pow(10, gainDB / 20)
        eqOn = bassDB != 0
        // RBJ low shelf, f0 = 100 Hz, S = 1.
        let a = pow(10, bassDB / 40)
        let w0 = 2 * Double.pi * 100 / sampleRate
        let cosw = cos(w0), sinw = sin(w0)
        let alpha = sinw / 2 * sqrt((a + 1 / a) * (1 / 1.0 - 1) + 2)
        let sa = 2 * sqrt(a) * alpha
        let a0 = (a + 1) + (a - 1) * cosw + sa
        b0 = a * ((a + 1) - (a - 1) * cosw + sa) / a0
        b1 = 2 * a * ((a - 1) - (a + 1) * cosw) / a0
        b2 = a * ((a + 1) - (a - 1) * cosw - sa) / a0
        a1 = -2 * ((a - 1) + (a + 1) * cosw) / a0
        a2 = ((a + 1) + (a - 1) * cosw - sa) / a0
        state.initialize(repeating: 0, count: 4)
    }

    deinit { state.deallocate() }

    @inline(__always)
    private func biquad(_ x: Double, _ ch: Int) -> Double {
        let z = state + ch * 2
        let y = b0 * x + z[0]
        z[0] = b1 * x - a1 * y + z[1]
        z[1] = b2 * x - a2 * y
        return y
    }

    /// Zero-latency soft clipper: linear up to −1 dBFS, then a tanh knee that never exceeds 0 dBFS.
    @inline(__always)
    private func softClip(_ x: Double) -> Double {
        let knee = 0.891 // −1 dBFS
        let m = abs(x)
        guard m > knee else { return x }
        let y = knee + (1 - knee) * tanh((m - knee) / (1 - knee))
        return x < 0 ? -y : y
    }

    func process(_ inData: UnsafePointer<AudioBufferList>, _ inTime: UnsafePointer<AudioTimeStamp>,
                 _ outData: UnsafeMutablePointer<AudioBufferList>, _ outTime: UnsafePointer<AudioTimeStamp>) {
        callbacks.add(1, ordering: .relaxed)
        let inABL = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
        let outABL = UnsafeMutableAudioBufferListPointer(outData)

        // Silence every output buffer first.
        for i in 0..<outABL.count where outABL[i].mData != nil {
            memset(outABL[i].mData, 0, Int(outABL[i].mDataByteSize))
        }
        guard outABL.count > 0, let outPtr = outABL[0].mData?.assumingMemoryBound(to: Float.self) else { return }
        let outCh = max(Int(outABL[0].mNumberChannels), 1)
        let frames = Int(outABL[0].mDataByteSize) / (4 * outCh)

        if inputLayout.load(ordering: .relaxed) == 0 {
            let first = tapBufferStart < inABL.count ? UInt64(inABL[tapBufferStart].mNumberChannels) : 0
            inputLayout.store(UInt64(inABL.count) << 32 | first, ordering: .relaxed)
            outputLayout.store(UInt64(outABL.count) << 32 | UInt64(outCh), ordering: .relaxed)
        }
        if inTime.pointee.mFlags.contains(.sampleTimeValid), outTime.pointee.mFlags.contains(.sampleTimeValid) {
            delayFrames.store(Int64(outTime.pointee.mSampleTime - inTime.pointee.mSampleTime), ordering: .relaxed)
        }
        guard tapBufferStart < inABL.count, let inL = inABL[tapBufferStart].mData?.assumingMemoryBound(to: Float.self) else {
            return
        }
        let inCh = Int(inABL[tapBufferStart].mNumberChannels)
        let interleavedIn = inCh >= 2
        let inR: UnsafeMutablePointer<Float>? = interleavedIn ? nil
            : (tapBufferStart + 1 < inABL.count ? inABL[tapBufferStart + 1].mData?.assumingMemoryBound(to: Float.self) : nil)
        let inFrames = Int(inABL[tapBufferStart].mDataByteSize) / (4 * max(inCh, 1))
        let n = min(frames, inFrames)

        let outR: UnsafeMutablePointer<Float>? = outCh >= 2 ? nil
            : (outABL.count > 1 ? outABL[1].mData?.assumingMemoryBound(to: Float.self) : nil)
        let bypassed = bypass.load(ordering: .relaxed)
        var peak: Float = 0
        var anySignal = false

        for f in 0..<n {
            var l: Double, r: Double
            if interleavedIn {
                l = Double(inL[f * inCh]); r = Double(inL[f * inCh + 1])
            } else {
                l = Double(inL[f]); r = inR.map { Double($0[f]) } ?? l
            }
            if l != 0 || r != 0 { anySignal = true }
            if !bypassed {
                if eqOn { l = biquad(l, 0); r = biquad(r, 1) }
                l *= gain; r *= gain
            }
            if !bypassed { l = softClip(l); r = softClip(r) }
            let fl = Float(l), fr = Float(r)
            peak = max(peak, abs(fl), abs(fr))
            if outCh >= 2 {
                outPtr[f * outCh] = fl; outPtr[f * outCh + 1] = fr
            } else if let outR {
                outPtr[f] = fl; outR[f] = fr
            } else {
                outPtr[f] = (fl + fr) * 0.5
            }
        }

        if anySignal {
            consecutiveZero.store(0, ordering: .relaxed)
        } else {
            zeroCallbacks.add(1, ordering: .relaxed)
            consecutiveZero.add(1, ordering: .relaxed)
        }
        var current = peakBits.load(ordering: .relaxed)
        while peak > Float(bitPattern: current) {
            let (exchanged, original) = peakBits.compareExchange(expected: current, desired: peak.bitPattern, ordering: .relaxed)
            if exchanged { break }
            current = original
        }
    }
}

// MARK: - Session: tap + aggregate + IOProc

@MainActor
final class Session {
    let options: Options
    var tapID = AudioObjectID(kAudioObjectUnknown)
    var aggregateID = AudioObjectID(kAudioObjectUnknown)
    var procID: AudioDeviceIOProcID?
    var engine: Engine?
    var output: DeviceInfo?

    init(options: Options) { self.options = options }

    func start() throws {
        let t0 = Date()
        let out = try DeviceInfo(defaultOutputDevice())
        output = out
        log("Output device: \(out.summary)")

        // 1. Tap: all processes except this one.
        let me = try processObject(for: getpid())
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [me])
        description.uuid = UUID()
        description.name = "Calmix Spike Tap"
        description.muteBehavior = options.muted ? .mutedWhenTapped : .unmuted
        description.isPrivate = true
        if !options.exclude.isEmpty {
            description.bundleIDs = options.exclude
        }
        var tap = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateProcessTap(description, &tap), "AudioHardwareCreateProcessTap")
        tapID = tap
        let format = try getValue(tap, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription())
        log("Tap \(tap) created. Format: \(Int(format.mSampleRate)) Hz, \(format.mChannelsPerFrame) ch, "
            + "\(format.mBitsPerChannel) bit, flags=0x\(String(format.mFormatFlags, radix: 16))")
        log("Tap excludes process objects \(description.processes), bundle IDs \(description.bundleIDs)")

        // 2. Private aggregate device: real output device (clock) + tap.
        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Calmix Spike Aggregate",
            kAudioAggregateDeviceUIDKey: "sk.softverse.calmix.spike.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: out.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: out.uid]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true,
                                               kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &aggregate),
                  "AudioHardwareCreateAggregateDevice")
        aggregateID = aggregate
        let agg = try DeviceInfo(aggregate)
        let aggInLatency = (try? getValue(aggregate, kAudioDevicePropertyLatency, kAudioObjectPropertyScopeInput, initial: UInt32(0))) ?? 0
        let aggInSafety = (try? getValue(aggregate, kAudioDevicePropertySafetyOffset, kAudioObjectPropertyScopeInput, initial: UInt32(0))) ?? 0
        log("Aggregate \(aggregate): \(agg.summary) inLatency=\(aggInLatency) inSafety=\(aggInSafety)")

        if options.bufferFrames > 0 {
            var frames = options.bufferFrames
            var addr = address(kAudioDevicePropertyBufferFrameSize)
            let status = AudioObjectSetPropertyData(aggregate, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)
            let now = (try? getValue(aggregate, kAudioDevicePropertyBufferFrameSize, initial: UInt32(0))) ?? 0
            log("Set aggregate buffer to \(options.bufferFrames) frames: status \(status), now \(now)")
        }

        // 3. IOProc on the real-time thread.
        let t1 = Date()
        let tapBufferStart = out.inputStreams
        let engine = Engine(sampleRate: agg.sampleRate > 0 ? agg.sampleRate : out.sampleRate,
                            bassDB: options.bassDB, gainDB: options.gainDB, tapBufferStart: tapBufferStart)
        self.engine = engine
        var proc: AudioDeviceIOProcID?
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil, Session.makeIOBlock(engine)),
                  "AudioDeviceCreateIOProcIDWithBlock")
        procID = proc

        // The real device may have its own input streams (USB DAC with mic). Switch them off, so we never open a mic.
        if out.inputStreams > 0, options.disableDeviceInputs, let proc {
            setInputStreamUsage(aggregate: aggregate, proc: proc, total: agg.inputStreams, offCount: out.inputStreams)
        }

        let t2 = Date()
        try check(AudioDeviceStart(aggregate, proc), "AudioDeviceStart")
        log(String(format: "Create IOProc %.0f ms, AudioDeviceStart %.0f ms", t2.timeIntervalSince(t1) * 1000, Date().timeIntervalSince(t2) * 1000))
        log(String(format: "Running. Setup took %.0f ms. EQ: bass %+.1f dB, gain %+.1f dB, muted=%@",
                   Date().timeIntervalSince(t0) * 1000, options.bassDB, options.gainDB, options.muted ? "yes" : "no"))
    }

    /// The IO block must be created outside the main actor. A closure written inside a `@MainActor`
    /// method inherits the isolation, and Swift 6 traps on the IO thread (`dispatch_assert_queue`).
    nonisolated static func makeIOBlock(_ engine: Engine) -> AudioDeviceIOBlock {
        { _, inData, inTime, outData, outTime in engine.process(inData, inTime, outData, outTime) }
    }

    func setInputStreamUsage(aggregate: AudioObjectID, proc: AudioDeviceIOProcID, total: Int, offCount: Int) {
        let offset = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn) ?? 12
        let size = offset + MemoryLayout<UInt32>.size * max(total, 1)
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { raw.deallocate() }
        let usage = raw.bindMemory(to: AudioHardwareIOProcStreamUsage.self, capacity: 1)
        usage.pointee.mIOProc = unsafeBitCast(proc, to: UnsafeMutableRawPointer.self)
        usage.pointee.mNumberStreams = UInt32(total)
        let flags = (raw + offset).bindMemory(to: UInt32.self, capacity: total)
        for i in 0..<total { flags[i] = i < offCount ? 0 : 1 }
        var addr = address(kAudioDevicePropertyIOProcStreamUsage, kAudioObjectPropertyScopeInput)
        let status = AudioObjectSetPropertyData(aggregate, &addr, 0, nil, UInt32(size), raw)
        log("Switched off \(offCount) of \(total) aggregate input streams (device inputs): status \(status)")
    }

    func stop() {
        let t0 = Date()
        if aggregateID != kAudioObjectUnknown, let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
        engine = nil
        log(String(format: "Stopped. Teardown took %.1f ms", Date().timeIntervalSince(t0) * 1000))
    }

    func restart(reason: String) {
        log("Rebuild: \(reason)")
        let t0 = Date()
        stop()
        do { try start() } catch { log("Rebuild failed: \(error)") }
        log(String(format: "Rebuild gap: %.0f ms", Date().timeIntervalSince(t0) * 1000))
    }

    func report() {
        guard let engine else { return }
        let peak = Float(bitPattern: engine.peakBits.exchange(0, ordering: .relaxed))
        let peakDB = peak > 0 ? 20 * log10(peak) : -.infinity
        let delay = engine.delayFrames.load(ordering: .relaxed)
        let rate = output?.sampleRate ?? 48000
        let inLayout = engine.inputLayout.load(ordering: .relaxed)
        let outLayout = engine.outputLayout.load(ordering: .relaxed)
        log(String(format: "cb=%llu zeroCb=%llu consecutiveZero=%llu peak=%.1f dBFS inOutDelay=%lld fr (%.1f ms) "
                   + "in=%llu buf/%llu ch out=%llu buf/%llu ch bypass=%@",
                   engine.callbacks.load(ordering: .relaxed), engine.zeroCallbacks.load(ordering: .relaxed),
                   engine.consecutiveZero.load(ordering: .relaxed), peakDB, delay, Double(delay) / rate * 1000,
                   inLayout >> 32, inLayout & 0xFFFF_FFFF, outLayout >> 32, outLayout & 0xFFFF_FFFF,
                   engine.bypass.load(ordering: .relaxed) ? "yes" : "no"))
    }
}

// MARK: - Audio processes

struct AudioProcess: Hashable {
    let id: AudioObjectID
    let pid: pid_t
    let bundleID: String
    let input: Bool
    let output: Bool

    var label: String { "\(bundleID.isEmpty ? "?" : bundleID)[\(pid)]" }
}

func audioProcesses() -> [AudioProcess] {
    getArray(systemObject, kAudioHardwarePropertyProcessObjectList, of: AudioObjectID.self).map { id in
        AudioProcess(
            id: id,
            pid: (try? getValue(id, kAudioProcessPropertyPID, initial: pid_t(0))) ?? 0,
            bundleID: (try? getString(id, kAudioProcessPropertyBundleID)) ?? "",
            input: ((try? getValue(id, kAudioProcessPropertyIsRunningInput, initial: UInt32(0))) ?? 0) != 0,
            output: ((try? getValue(id, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0))) ?? 0) != 0)
    }
}

// MARK: - Main

let options = Options.parse()
let session = Session(options: options)
do {
    try session.start()
} catch {
    log("Start failed: \(error)")
    exit(1)
}

// Rebuild when the default output device changes.
var defaultOutputAddress = address(kAudioHardwarePropertyDefaultOutputDevice)
AudioObjectAddPropertyListenerBlock(systemObject, &defaultOutputAddress, DispatchQueue.main) { _, _ in
    MainActor.assumeIsolated {
        guard session.aggregateID != kAudioObjectUnknown else {
            log("Default output device changed while the tap is off. No rebuild.")
            return
        }
        session.restart(reason: "default output device changed")
    }
}

// Process monitor and call guard (spike 2). Polls every 250 ms.
@MainActor final class CallGuard {
    var lastInput: Set<String> = []
    var lastOutput: Set<String> = []
    var guarded = false
    var quietSince: Date?

    func poll() {
        let me = getpid()
        let processes = audioProcesses().filter { $0.pid != me }
        let input = Set(processes.filter(\.input).map(\.label))
        let output = Set(processes.filter(\.output).map(\.label))
        if input != lastInput { log("Input processes: \(input.sorted())"); lastInput = input }
        if output != lastOutput { log("Output processes: \(output.sorted())"); lastOutput = output }
        guard options.callGuard else { return }
        // System services keep audio input open all the time (Siri wake word, media remote). They are not calls.
        let ignoredPrefixes = ["com.apple.CoreSpeech", "com.apple.corespeech", "com.apple.MediaRemoteUIService",
                               "com.apple.siri", "com.apple.assistant", "com.apple.accessibility"]
        let callInput = processes.filter { p in p.input && !ignoredPrefixes.contains { p.bundleID.hasPrefix($0) } }
            .map(\.label)
        if !callInput.isEmpty {
            quietSince = nil
            if !guarded {
                guarded = true
                let t0 = Date()
                session.stop()
                log(String(format: "CALL GUARD ON: %@ uses input. Tap removed in %.0f ms.",
                           callInput.sorted().joined(separator: ", "), Date().timeIntervalSince(t0) * 1000))
            }
        } else if guarded {
            if quietSince == nil { quietSince = Date() }
            if let quietSince, Date().timeIntervalSince(quietSince) >= 2 {
                guarded = false
                self.quietSince = nil
                log("CALL GUARD OFF: no input for 2 s. Rebuild.")
                do { try session.start() } catch { log("Rebuild failed: \(error)") }
            }
        }
    }
}
let callGuard = CallGuard()
let guardTimer = DispatchSource.makeTimerSource(queue: .main)
guardTimer.schedule(deadline: .now(), repeating: 0.25)
guardTimer.setEventHandler { MainActor.assumeIsolated { callGuard.poll() } }
guardTimer.resume()

// SIGUSR1 toggles bypass. SIGINT / SIGTERM tear down and quit.
signal(SIGUSR1, SIG_IGN)
signal(SIGINT, SIG_IGN)
signal(SIGTERM, SIG_IGN)
let usr1 = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
usr1.setEventHandler {
    MainActor.assumeIsolated {
        guard let engine = session.engine else { return }
        let new = !engine.bypass.load(ordering: .relaxed)
        engine.bypass.store(new, ordering: .relaxed)
        log("Bypass \(new ? "on" : "off")")
    }
}
usr1.resume()
var quitSources: [DispatchSourceSignal] = []
for sig in [SIGINT, SIGTERM] {
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler {
        MainActor.assumeIsolated {
            log("Signal \(sig). Quit.")
            session.stop()
            exit(0)
        }
    }
    source.resume()
    quitSources.append(source)
}

let timer = DispatchSource.makeTimerSource(queue: .main)
timer.schedule(deadline: .now() + 5, repeating: 5)
timer.setEventHandler { MainActor.assumeIsolated { session.report() } }
timer.resume()

if options.seconds > 0 {
    DispatchQueue.main.asyncAfter(deadline: .now() + options.seconds) {
        MainActor.assumeIsolated {
            session.stop()
            exit(0)
        }
    }
}

dispatchMain()
