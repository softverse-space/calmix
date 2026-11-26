import CalmixCore
import CoreAudio
import Foundation
import Synchronization

/// All state that the Core Audio IO thread touches.
///
/// Rules (AGENTS.md "Audio thread"): `process` never allocates, locks, logs or calls Objective-C.
/// The main thread publishes EQ settings through a triple buffer. The IO thread publishes
/// statistics through atomics and the spectrum through a ring buffer.
final class RealtimeEngine: @unchecked Sendable {
    /// Biquad stages, not bands: a steep cut filter uses up to 4 stages.
    static let maxBands = 40
    /// Tap 0 is the global tap. Taps 1… are per-app taps (mixer volume).
    static let maxTaps = 24
    private static let headerSize = 4   // band count, preamp (linear), bypass, tap count
    private static let gainsOffset = headerSize
    private static let coefficientsOffset = headerSize + maxTaps
    private static let slotSize = coefficientsOffset + maxBands * 5
    static let spectrumCapacity = 8_192
    private static let maxFrames = 8_192

    // Main → IO
    private let slots = UnsafeMutablePointer<Double>.allocate(capacity: 3 * slotSize)
    private let index = TripleBufferIndex()
    /// Index of the first tap buffer in the aggregate input. Set before the IOProc starts.
    private let tapBufferIndex = Atomic<Int>(0)
    private let tapCount = Atomic<Int>(1)
    let visualizationEnabled = Atomic<Bool>(false)

    // IO → main
    let callbackCount = Atomic<UInt64>(0)
    let consecutiveSilentCallbacks = Atomic<UInt64>(0)
    /// True after the first non-zero sample since the graph started.
    let hasSignal = Atomic<Bool>(false)
    /// Probe mode: read the taps, write silence. The probe tap does not mute apps (see ADR-0014).
    let outputMuted = Atomic<Bool>(false)
    private let peakBits = Atomic<UInt32>(0)
    private let delayFrames = Atomic<Int64>(-1)
    private let spectrum = UnsafeMutablePointer<Float>.allocate(capacity: spectrumCapacity)
    private let spectrumWrite = Atomic<Int>(0)

    /// Peak per tap before its gain (the UI draws level × volume). Written by the IO thread, read and reset by the main thread.
    /// Aligned 32-bit loads and stores are single-copy atomic on arm64 and x86_64. A lost update only
    /// changes one meter frame, so the meters use plain memory instead of 24 atomics.
    private let tapPeaks = UnsafeMutablePointer<Float>.allocate(capacity: maxTaps)

    // IO thread only
    private let state = UnsafeMutablePointer<Double>.allocate(capacity: maxBands * 4)
    private let mix = UnsafeMutablePointer<Double>.allocate(capacity: maxFrames * 2)

    init() {
        slots.initialize(repeating: 0, count: 3 * Self.slotSize)
        for s in 0..<3 { slots[s * Self.slotSize + 1] = 1 }   // preamp 1.0
        spectrum.initialize(repeating: 0, count: Self.spectrumCapacity)
        state.initialize(repeating: 0, count: Self.maxBands * 4)
        mix.initialize(repeating: 0, count: Self.maxFrames * 2)
        tapPeaks.initialize(repeating: 0, count: Self.maxTaps)
        for s in 0..<3 { slots[s * Self.slotSize + 3] = 1; slots[s * Self.slotSize + Self.gainsOffset] = 1 }
    }

    deinit {
        slots.deallocate()
        spectrum.deallocate()
        state.deallocate()
        mix.deallocate()
        tapPeaks.deallocate()
    }

    // MARK: Main thread

    /// Publishes new EQ settings. Main thread only.
    /// `tapGains[0]` is the global tap (normally 1). The others follow the per-app taps of the graph.
    func publish(coefficients: [BiquadCoefficients], preampDB: Double, bypass: Bool, tapGains: [Double]) {
        let base = slots + index.writeSlot * Self.slotSize
        let count = min(coefficients.count, Self.maxBands)
        base[0] = Double(count)
        base[1] = pow(10, preampDB / 20)
        base[2] = bypass ? 1 : 0
        let taps = min(max(tapGains.count, 1), Self.maxTaps)
        base[3] = Double(taps)
        for t in 0..<taps { base[Self.gainsOffset + t] = t < tapGains.count ? tapGains[t] : 1 }
        for (i, c) in coefficients.prefix(count).enumerated() {
            let p = base + Self.coefficientsOffset + i * 5
            p[0] = c.b0; p[1] = c.b1; p[2] = c.b2; p[3] = c.a1; p[4] = c.a2
        }
        index.publish()
    }

    /// Call only while no IOProc runs.
    func prepareForNewGraph(tapBufferIndex: Int, tapCount: Int) {
        self.tapBufferIndex.store(tapBufferIndex, ordering: .relaxed)
        self.tapCount.store(min(max(tapCount, 1), Self.maxTaps), ordering: .relaxed)
        tapPeaks.update(repeating: 0, count: Self.maxTaps)
        state.update(repeating: 0, count: Self.maxBands * 4)
        consecutiveSilentCallbacks.store(0, ordering: .relaxed)
        hasSignal.store(false, ordering: .relaxed)
    }

    func takePeak() -> Float { Float(bitPattern: peakBits.exchange(0, ordering: .relaxed)) }

    /// Peak of each tap since the last call (0 … 1+), then resets them.
    func takeTapPeaks(count: Int) -> [Float] {
        (0..<min(count, Self.maxTaps)).map { t in
            let v = tapPeaks[t]
            tapPeaks[t] = 0
            return v
        }
    }

    var latencyFrames: Int64 { delayFrames.load(ordering: .relaxed) }

    /// Copies the newest `count` mono samples (post EQ) in time order.
    func copySpectrumSamples(into buffer: UnsafeMutablePointer<Float>, count: Int) {
        let end = spectrumWrite.load(ordering: .acquiring)
        for i in 0..<count {
            buffer[i] = spectrum[(end - count + i + Self.spectrumCapacity * 4) % Self.spectrumCapacity]
        }
    }

    // MARK: IO thread

    @inline(__always)
    private static func softClip(_ x: Double) -> Double {
        let knee = 0.891 // −1 dBFS
        let m = abs(x)
        guard m > knee else { return x }
        let y = knee + (1 - knee) * tanh((m - knee) / (1 - knee))
        return x < 0 ? -y : y
    }

    func process(_ inData: UnsafePointer<AudioBufferList>, _ inTime: UnsafePointer<AudioTimeStamp>,
                 _ outData: UnsafeMutablePointer<AudioBufferList>, _ outTime: UnsafePointer<AudioTimeStamp>) {
        callbackCount.add(1, ordering: .relaxed)
        let inABL = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
        let outABL = UnsafeMutableAudioBufferListPointer(outData)
        for i in 0..<outABL.count where outABL[i].mData != nil {
            memset(outABL[i].mData, 0, Int(outABL[i].mDataByteSize))
        }
        guard outABL.count > 0, let out0 = outABL[0].mData?.assumingMemoryBound(to: Float.self) else { return }
        let outChannels = max(Int(outABL[0].mNumberChannels), 1)
        let outFrames = Int(outABL[0].mDataByteSize) / (4 * outChannels)
        let outRight: UnsafeMutablePointer<Float>? = outChannels >= 2 ? nil
            : (outABL.count > 1 ? outABL[1].mData?.assumingMemoryBound(to: Float.self) : nil)

        if inTime.pointee.mFlags.contains(.sampleTimeValid), outTime.pointee.mFlags.contains(.sampleTimeValid) {
            delayFrames.store(Int64(outTime.pointee.mSampleTime - inTime.pointee.mSampleTime), ordering: .relaxed)
        }

        let firstTap = tapBufferIndex.load(ordering: .relaxed)
        let slot = slots + index.acquireReadSlot() * Self.slotSize
        let bandCount = Int(slot[0])
        let preamp = slot[1]
        let bypass = slot[2] != 0
        let gains = slot + Self.gainsOffset
        let coefficients = slot + Self.coefficientsOffset
        let taps = min(tapCount.load(ordering: .relaxed), Int(slot[3]), inABL.count - firstTap)
        guard taps > 0 else { return }
        let frames = min(outFrames, Self.maxFrames)
        mix.update(repeating: 0, count: frames * 2)

        // 1. Mix the taps, each with its app volume.
        var signal = false
        for t in 0..<taps {
            let buffer = inABL[firstTap + t]
            guard let input = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let channels = max(Int(buffer.mNumberChannels), 1)
            let n = min(frames, Int(buffer.mDataByteSize) / (4 * channels))
            let g = gains[t]
            var tapPeak: Float = 0
            for f in 0..<n {
                let l = Double(input[f * channels])
                let r = channels > 1 ? Double(input[f * channels + 1]) : l
                if l != 0 || r != 0 { signal = true }
                mix[f * 2] += l * g
                mix[f * 2 + 1] += r * g
                tapPeak = max(tapPeak, Float(abs(l)), Float(abs(r)))
            }
            if tapPeak > tapPeaks[t] { tapPeaks[t] = tapPeak }
        }

        if signal {
            consecutiveSilentCallbacks.store(0, ordering: .relaxed)
            if !hasSignal.load(ordering: .relaxed) { hasSignal.store(true, ordering: .relaxed) }
        } else {
            consecutiveSilentCallbacks.add(1, ordering: .relaxed)
        }
        if outputMuted.load(ordering: .relaxed) { return }

        let visualize = visualizationEnabled.load(ordering: .relaxed)
        var write = spectrumWrite.load(ordering: .relaxed)
        var peak: Float = 0

        // 2. EQ, soft clip, output.
        for f in 0..<frames {
            var l = mix[f * 2], r = mix[f * 2 + 1]
            if !bypass {
                l *= preamp; r *= preamp
                for b in 0..<bandCount {
                    let c = coefficients + b * 5
                    let z = state + b * 4
                    let yl = c[0] * l + z[0]
                    z[0] = c[1] * l - c[3] * yl + z[1]
                    z[1] = c[2] * l - c[4] * yl
                    let yr = c[0] * r + z[2]
                    z[2] = c[1] * r - c[3] * yr + z[3]
                    z[3] = c[2] * r - c[4] * yr
                    l = yl; r = yr
                }
            }
            l = Self.softClip(l); r = Self.softClip(r)
            let fl = Float(l), fr = Float(r)
            peak = max(peak, abs(fl), abs(fr))
            if outChannels >= 2 {
                out0[f * outChannels] = fl; out0[f * outChannels + 1] = fr
            } else if let outRight {
                out0[f] = fl; outRight[f] = fr
            } else {
                out0[f] = (fl + fr) * 0.5
            }
            if visualize {
                spectrum[write] = (fl + fr) * 0.5
                write = write + 1 == Self.spectrumCapacity ? 0 : write + 1
            }
        }
        if visualize { spectrumWrite.store(write, ordering: .releasing) }

        var current = peakBits.load(ordering: .relaxed)
        while peak > Float(bitPattern: current) {
            let (done, original) = peakBits.compareExchange(expected: current, desired: peak.bitPattern, ordering: .relaxed)
            if done { break }
            current = original
        }
    }
}
