import Foundation

/// Normalized biquad coefficients (a0 = 1). Transposed direct form II on the audio thread.
public struct BiquadCoefficients: Hashable, Sendable {
    public var b0, b1, b2, a1, a2: Double

    public static let identity = BiquadCoefficients(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0)

    public init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    /// RBJ Audio EQ Cookbook (https://www.w3.org/TR/audio-eq-cookbook/).
    /// For shelves, Q is the cookbook Q (0.707 = slope S of 1).
    public init(band: EQBand, sampleRate: Double) {
        let band = band.clamped()
        guard band.isEnabled, sampleRate > 0 else { self = .identity; return }
        // Keep the frequency below Nyquist.
        let f0 = min(band.frequency, sampleRate * 0.49)
        let w0 = 2 * Double.pi * f0 / sampleRate
        let cosw = cos(w0)
        let alpha = sin(w0) / (2 * band.q)
        let a = pow(10, band.gain / 40)

        var b0 = 1.0, b1 = 0.0, b2 = 0.0, a0 = 1.0, a1 = 0.0, a2 = 0.0
        switch band.type {
        case .bell:
            b0 = 1 + alpha * a; b1 = -2 * cosw; b2 = 1 - alpha * a
            a0 = 1 + alpha / a; a1 = -2 * cosw; a2 = 1 - alpha / a
        case .lowShelf:
            let s = 2 * sqrt(a) * alpha
            b0 = a * ((a + 1) - (a - 1) * cosw + s)
            b1 = 2 * a * ((a - 1) - (a + 1) * cosw)
            b2 = a * ((a + 1) - (a - 1) * cosw - s)
            a0 = (a + 1) + (a - 1) * cosw + s
            a1 = -2 * ((a - 1) + (a + 1) * cosw)
            a2 = (a + 1) + (a - 1) * cosw - s
        case .highShelf:
            let s = 2 * sqrt(a) * alpha
            b0 = a * ((a + 1) + (a - 1) * cosw + s)
            b1 = -2 * a * ((a - 1) + (a + 1) * cosw)
            b2 = a * ((a + 1) + (a - 1) * cosw - s)
            a0 = (a + 1) - (a - 1) * cosw + s
            a1 = 2 * ((a - 1) - (a + 1) * cosw)
            a2 = (a + 1) - (a - 1) * cosw - s
        case .lowCut:
            b0 = (1 + cosw) / 2; b1 = -(1 + cosw); b2 = (1 + cosw) / 2
            a0 = 1 + alpha; a1 = -2 * cosw; a2 = 1 - alpha
        case .highCut:
            b0 = (1 - cosw) / 2; b1 = 1 - cosw; b2 = (1 - cosw) / 2
            a0 = 1 + alpha; a1 = -2 * cosw; a2 = 1 - alpha
        }
        self.init(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }

    /// All biquad stages of a band. A cut filter with more than one stage is a Butterworth cascade
    /// (order 2n, Q_k = 1 / (2 cos((2k − 1)π / 4n))). The band's Q is used only for a single stage.
    public static func stages(for band: EQBand, sampleRate: Double) -> [BiquadCoefficients] {
        let band = band.clamped()
        guard band.isEnabled else { return [] }
        guard !band.type.hasGain, band.cutStages > 1 else { return [BiquadCoefficients(band: band, sampleRate: sampleRate)] }
        let n = Double(band.cutStages)
        return (1...band.cutStages).map { k in
            var stage = band
            stage.cutStages = 1
            stage.q = 1 / (2 * cos((2 * Double(k) - 1) * Double.pi / (4 * n)))
            return BiquadCoefficients(band: stage, sampleRate: sampleRate)
        }
    }

    /// Magnitude response in dB at a frequency.
    public func magnitudeDB(at frequency: Double, sampleRate: Double) -> Double {
        let w = 2 * Double.pi * frequency / sampleRate
        let c1 = cos(w), s1 = sin(w), c2 = cos(2 * w), s2 = sin(2 * w)
        let nr = b0 + b1 * c1 + b2 * c2, ni = -(b1 * s1 + b2 * s2)
        let dr = 1 + a1 * c1 + a2 * c2, di = -(a1 * s1 + a2 * s2)
        let mag2 = (nr * nr + ni * ni) / max(dr * dr + di * di, 1e-30)
        return 10 * log10(max(mag2, 1e-30))
    }
}

/// The total EQ response, for the graph and for automatic headroom.
public enum EQResponse {
    /// Log-spaced frequencies from 20 Hz to 20 kHz.
    public static func logFrequencies(count: Int, from low: Double = 20, to high: Double = 20_000) -> [Double] {
        guard count > 1 else { return [low] }
        let l = log10(low), h = log10(high)
        return (0..<count).map { pow(10, l + (h - l) * Double($0) / Double(count - 1)) }
    }

    public static func magnitudeDB(bands: [EQBand], at frequencies: [Double], sampleRate: Double = 48_000) -> [Double] {
        let coefficients = bands.flatMap { BiquadCoefficients.stages(for: $0, sampleRate: sampleRate) }
        return frequencies.map { f in coefficients.reduce(0) { $0 + $1.magnitudeDB(at: f, sampleRate: sampleRate) } }
    }

    /// Negative gain that keeps the highest boost of the curve at 0 dB. Never positive.
    public static func automaticHeadroom(bands: [EQBand], sampleRate: Double = 48_000) -> Double {
        let response = magnitudeDB(bands: bands, at: logFrequencies(count: 256), sampleRate: sampleRate)
        return -max(response.max() ?? 0, 0)
    }
}
