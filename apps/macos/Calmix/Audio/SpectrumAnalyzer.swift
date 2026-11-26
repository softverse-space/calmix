import Accelerate
import Foundation

/// FFT of the post-EQ signal for the graph. Runs on the main thread only while the popover is open.
@MainActor
final class SpectrumAnalyzer {
    static let binCount = 120
    private static let log2n: vDSP_Length = 12
    private static let size = 1 << 12
    private static let half = size / 2
    private static let floorDB: Float = -90

    /// Smoothed levels, 0 (−90 dBFS) … 1 (0 dBFS), log-spaced from 20 Hz to 20 kHz.
    private(set) var levels = [Float](repeating: 0, count: binCount)

    private let fft = vDSP.FFT(log2n: log2n, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                                     count: size, isHalfWindow: false)
    private var samples = [Float](repeating: 0, count: size)
    private var real = [Float](repeating: 0, count: half)
    private var imag = [Float](repeating: 0, count: half)
    private var power = [Float](repeating: 0, count: half)

    func update(from engine: RealtimeEngine, sampleRate: Double) {
        samples.withUnsafeMutableBufferPointer { engine.copySpectrumSamples(into: $0.baseAddress!, count: Self.size) }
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

        // A full-scale sine with a Hann window gives power ≈ N² / 4 here.
        let reference = Float(Self.size * Self.size) / 4
        let binWidth = sampleRate / Double(Self.size)
        let lowLog = log10(20.0), highLog = log10(20_000.0)
        for b in 0..<Self.binCount {
            let f0 = pow(10, lowLog + (highLog - lowLog) * Double(b) / Double(Self.binCount))
            let f1 = pow(10, lowLog + (highLog - lowLog) * Double(b + 1) / Double(Self.binCount))
            let k0 = max(1, Int(f0 / binWidth))
            let k1 = min(Self.half - 1, max(k0, Int(f1 / binWidth)))
            var peak: Float = 0
            for k in k0...k1 { peak = max(peak, power[k]) }
            let db = max(10 * log10(max(peak / reference, 1e-12)), Self.floorDB)
            let target = 1 - db / Self.floorDB
            // Fast attack, slow release.
            levels[b] = target > levels[b] ? target : max(target, levels[b] - 0.02)
        }
    }

    func reset() { levels = [Float](repeating: 0, count: Self.binCount) }
}
