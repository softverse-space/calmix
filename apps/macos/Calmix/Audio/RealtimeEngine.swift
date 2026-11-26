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
    static let maxBands = EQPreset.maxBands
    private static let headerSize = 3   // band count, preamp (linear), bypass
    private static let slotSize = headerSize + maxBands * 5
    static let spectrumCapacity = 8_192

    // Main → IO
    private let slots = UnsafeMutablePointer<Double>.allocate(capacity: 3 * slotSize)
    private let index = TripleBufferIndex()
    /// Index of the first tap buffer in the aggregate input. Set before the IOProc starts.
    private let tapBufferIndex = Atomic<Int>(0)
    let visualizationEnabled = Atomic<Bool>(false)

    // IO → main
    let callbackCount = Atomic<UInt64>(0)
    let consecutiveSilentCallbacks = Atomic<UInt64>(0)
    private let peakBits = Atomic<UInt32>(0)
    private let delayFrames = Atomic<Int64>(-1)
    private let spectrum = UnsafeMutablePointer<Float>.allocate(capacity: spectrumCapacity)
    private let spectrumWrite = Atomic<Int>(0)

    // IO thread only
    private let state = UnsafeMutablePointer<Double>.allocate(capacity: maxBands * 4)

    init() {
        slots.initialize(repeating: 0, count: 3 * Self.slotSize)
        for s in 0..<3 { slots[s * Self.slotSize + 1] = 1 }   // preamp 1.0
        spectrum.initialize(repeating: 0, count: Self.spectrumCapacity)
        state.initialize(repeating: 0, count: Self.maxBands * 4)
    }

    deinit {
        slots.deallocate()
        spectrum.deallocate()
        state.deallocate()
    }

    // MARK: Main thread

    /// Publishes new EQ settings. Main thread only.
    func publish(coefficients: [BiquadCoefficients], preampDB: Double, bypass: Bool) {
        let base = slots + index.writeSlot * Self.slotSize
        let count = min(coefficients.count, Self.maxBands)
        base[0] = Double(count)
        base[1] = pow(10, preampDB / 20)
        base[2] = bypass ? 1 : 0
        for (i, c) in coefficients.prefix(count).enumerated() {
            let p = base + Self.headerSize + i * 5
            p[0] = c.b0; p[1] = c.b1; p[2] = c.b2; p[3] = c.a1; p[4] = c.a2
        }
        index.publish()
    }

    /// Call only while no IOProc runs.
    func prepareForNewGraph(tapBufferIndex: Int) {
        self.tapBufferIndex.store(tapBufferIndex, ordering: .relaxed)
        state.update(repeating: 0, count: Self.maxBands * 4)
        consecutiveSilentCallbacks.store(0, ordering: .relaxed)
    }

    func takePeak() -> Float { Float(bitPattern: peakBits.exchange(0, ordering: .relaxed)) }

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

        let tap = tapBufferIndex.load(ordering: .relaxed)
        guard tap < inABL.count, let in0 = inABL[tap].mData?.assumingMemoryBound(to: Float.self) else { return }
        let inChannels = Int(inABL[tap].mNumberChannels)
        let interleaved = inChannels >= 2
        let inRight: UnsafeMutablePointer<Float>? = interleaved ? nil
            : (tap + 1 < inABL.count ? inABL[tap + 1].mData?.assumingMemoryBound(to: Float.self) : nil)
        let frames = min(outFrames, Int(inABL[tap].mDataByteSize) / (4 * max(inChannels, 1)))

        let slot = slots + index.acquireReadSlot() * Self.slotSize
        let bandCount = Int(slot[0])
        let preamp = slot[1]
        let bypass = slot[2] != 0
        let coefficients = slot + Self.headerSize
        let visualize = visualizationEnabled.load(ordering: .relaxed)
        var write = spectrumWrite.load(ordering: .relaxed)

        var peak: Float = 0
        var signal = false
        for f in 0..<frames {
            var l: Double, r: Double
            if interleaved {
                l = Double(in0[f * inChannels]); r = Double(in0[f * inChannels + 1])
            } else {
                l = Double(in0[f]); r = inRight.map { Double($0[f]) } ?? l
            }
            if l != 0 || r != 0 { signal = true }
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
                l = Self.softClip(l); r = Self.softClip(r)
            }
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

        if signal {
            consecutiveSilentCallbacks.store(0, ordering: .relaxed)
        } else {
            consecutiveSilentCallbacks.add(1, ordering: .relaxed)
        }
        var current = peakBits.load(ordering: .relaxed)
        while peak > Float(bitPattern: current) {
            let (done, original) = peakBits.compareExchange(expected: current, desired: peak.bitPattern, ordering: .relaxed)
            if done { break }
            current = original
        }
    }
}
