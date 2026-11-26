import Accelerate
import Foundation

/// FFT of the post-EQ signal for the graph. Runs on the main thread only while the popover is open.
///
/// Each frame: take the newest 4096 samples, window them, run the FFT, map the power to log-spaced bins,
/// smooth across bins, then smooth over time (fast attack, exponential release) and keep a peak hold.
@MainActor
final class SpectrumAnalyzer {
    static let binCount = 128
    /// Level of silence. Levels and peaks are in dB relative to a full-scale sine.
    static let floorDB: Float = -110
    private static let log2n: vDSP_Length = 12
    private static let size = 1 << 12
    private static let half = size / 2
    /// Display tilt around 1 kHz. Music falls about 3 dB per octave, so a tilt makes the highs readable.
    private static let tiltPerOctave: Float = 3
    private static let peakHoldTime: Float = 0.8
    private static let peakFallPerSecond: Float = 22

    /// Centre frequency of each bin, log-spaced from 20 Hz to 20 kHz.
    static let binFrequencies: [Double] = (0..<binCount).map { b in
        pow(10, log10(20.0) + 3 * (Double(b) + 0.5) / Double(binCount))
    }

    /// Smoothed level of each bin in dB.
    private(set) var levels = [Float](repeating: floorDB, count: binCount)
    /// Peak-hold level of each bin in dB.
    private(set) var peaks = [Float](repeating: floorDB, count: binCount)

    private var holds = [Float](repeating: 0, count: binCount)
    private var lastUpdate: TimeInterval?
    private var raw = [Float](repeating: floorDB, count: binCount)
    private var smoothed = [Float](repeating: floorDB, count: binCount)

    private let fft = vDSP.FFT(log2n: log2n, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                                     count: size, isHalfWindow: false)
    private var samples = [Float](repeating: 0, count: size)
    private var real = [Float](repeating: 0, count: half)
    private var imag = [Float](repeating: 0, count: half)
    private var power = [Float](repeating: 0, count: half)

    /// Reads new samples and advances the smoothing by the time since the last call.
    func update(from engine: RealtimeEngine, sampleRate: Double, now: TimeInterval) {
        let dt = Float(min(max(now - (lastUpdate ?? now), 0), 0.25))
        lastUpdate = now
        samples.withUnsafeMutableBufferPointer { engine.copySpectrumSamples(into: $0.baseAddress!, count: Self.size) }
        computePower()
        mapToBins(sampleRate: sampleRate)
        advance(dt: dt)
    }

    func reset() {
        levels = [Float](repeating: Self.floorDB, count: Self.binCount)
        peaks = levels
        holds = [Float](repeating: 0, count: Self.binCount)
        lastUpdate = nil
    }

    /// Fills the bins with a typical music spectrum. Only the snapshot renderer uses it.
    func loadSample() {
        for (b, f) in Self.binFrequencies.enumerated() {
            let octave = Float(log2(f / 160))
            var db: Float = -40 - 2.2 * max(0, octave)
            if f < 45 { db -= Float(log2(45 / f)) * 11 }
            if f > 14_000 { db -= Float(log2(f / 14_000)) * 22 }
            db += 12 * Float(exp(-pow(log2(f / 58) / 0.8, 2)))
            db += 6 * Float(exp(-pow(log2(f / 1_100) / 0.4, 2))) + 5 * Float(exp(-pow(log2(f / 2_800) / 0.5, 2)))
            db += 1.2 * Float(sin(Double(b) * 0.7)) + 0.8 * Float(sin(Double(b) * 2.3))
            levels[b] = db
            peaks[b] = db + 2 + 1.5 * Float(abs(sin(Double(b) * 1.7)))
        }
    }

    // MARK: Steps

    private func computePower() {
        vDSP.multiply(samples, window, result: &samples)
        samples.withUnsafeBufferPointer { input in
            input.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: Self.half) { complex in
                real.withUnsafeMutableBufferPointer { r in
                    imag.withUnsafeMutableBufferPointer { i in
                        var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                        vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(Self.half))
                        fft.forward(input: split, output: &split)
                        power.withUnsafeMutableBufferPointer { p in
                            vDSP_zvmags(&split, 1, p.baseAddress!, 1, vDSP_Length(Self.half))
                        }
                    }
                }
            }
        }
    }

    /// Maps FFT power to the log bins. A wide log bin takes the strongest FFT bin inside it.
    /// A narrow log bin (the low end, where one FFT bin is 11.7 Hz wide) interpolates between the two
    /// nearest FFT bins, so the bass is a smooth line and not a staircase.
    private func mapToBins(sampleRate: Double) {
        // A full-scale sine with a Hann window gives power ≈ N² / 4 here (vDSP's forward FFT scales by 2).
        let reference = Float(Self.size * Self.size) / 4
        let halfWidth = log2(1_000) / Double(Self.binCount) / 2   // half a log bin, in octaves
        let binWidth = sampleRate / Double(Self.size)
        for b in 0..<Self.binCount {
            let fc = Self.binFrequencies[b]
            let f0 = fc * pow(2, -halfWidth)
            let f1 = fc * pow(2, halfWidth)
            let k0 = Int((f0 / binWidth).rounded(.up))
            let k1 = min(Self.half - 1, Int((f1 / binWidth).rounded(.down)))
            var p: Float
            if k1 >= k0, k0 >= 1 {
                p = 0
                for k in k0...k1 { p = max(p, power[k]) }
            } else {
                let x = min(max(fc / binWidth, 1), Double(Self.half - 2))
                let i = Int(x)
                let t = Float(x - Double(i))
                p = power[i] * (1 - t) + power[i + 1] * t
            }
            let tilt = Self.tiltPerOctave * Float(log2(fc / 1_000))
            raw[b] = max(10 * log10(max(p / reference, 1e-14)) + tilt, Self.floorDB)
        }
        // Smooth across neighbour bins with a 1-2-3-2-1 kernel.
        let n = Self.binCount
        for b in 0..<n {
            let a = raw[max(0, b - 2)], c = raw[max(0, b - 1)], d = raw[min(n - 1, b + 1)], e = raw[min(n - 1, b + 2)]
            smoothed[b] = (a + 2 * c + 3 * raw[b] + 2 * d + e) / 9
        }
    }

    /// Time smoothing that does not depend on the frame rate.
    private func advance(dt: Float) {
        let attack = 1 - pow(0.002, dt * 2)
        let release = 1 - pow(0.12, dt * 2)
        for b in 0..<Self.binCount {
            let target = smoothed[b]
            let k = target > levels[b] ? attack : release
            levels[b] += (target - levels[b]) * k
            if levels[b] >= peaks[b] {
                peaks[b] = levels[b]
                holds[b] = Self.peakHoldTime
            } else {
                holds[b] -= dt
                if holds[b] <= 0 { peaks[b] = max(levels[b], peaks[b] - Self.peakFallPerSecond * dt) }
            }
        }
    }
}
