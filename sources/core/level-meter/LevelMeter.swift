//
//  LevelMeter.swift
//  Level meter module: One 10 ms block's level with its audio timestamp.
//

import Foundation

/// One 10 ms block's level with its audio timestamp — what the
/// waveform's slot engine ingests (`docs/ui-motion.md` "Waveform").
public struct LevelSample: Equatable, Sendable {

    /// Seconds of audio since recording start (cumulative frame count).
    public let time: Double
    /// `sqrt(peak |sample|)` of the block, clamped 0…1.
    public let level: Float

    /// Creates a sample.
    public init(time: Double, level: Float) {
        self.time = time
        self.level = level
    }

}

/// Turns raw RMS levels into normalized 0…1 bar heights for the waveform.
///
/// Pure value type — no system APIs, no clock. Each `push(rms:)` folds one
/// captured level into an envelope follower (fast attack, slow decay) and
/// appends it to a rolling window of `barCount` bars, newest last.
/// `WaveformView` draws `bars` directly.
public struct LevelMeter: Sendable {

    /// Number of bars kept in the rolling window (`ui.md` draws ~20).
    public let barCount: Int

    /// Multiplier applied to RMS before clamping to 0…1. Speech RMS is
    /// Fraction of the gap to a rising level closed per push (0…1).
    public let attack: Float

    /// Fraction of the gap above a falling level retained per push (0…1).
    public let decay: Float

    /// Slower decay used by `peak` so recent loud moments linger visibly.
    public let peakDecay: Float

    /// Rolling window of smoothed bar heights, each in 0…1, newest last.
    /// Empty until the first `push`.
    public private(set) var bars: [Float] = []

    /// Highest normalized level seen recently, decaying with `peakDecay`.
    public private(set) var peak: Float = 0

    /// Current smoothed level in 0…1 — the value appended by `push`.
    public private(set) var level: Float = 0

    /// Creates a meter with the given response curve.
    /// - Parameters:
    ///   - barCount: bars kept in the window (default 48 per `ui.md` —
    ///     enough to fill the widest waveform strip).
    ///   - attack: rise speed per push (default 0.8 — nearly instant).
    ///   - decay: fall speed per push (default 0.85 — smooth fade).
    ///   - peakDecay: peak hold decay (default 0.95 — lingers).
    public init(
        barCount: Int = 48,
        attack: Float = 0.8,
        decay: Float = 0.85,
        peakDecay: Float = 0.95
    ) {
        self.barCount = barCount
        self.attack = attack
        self.decay = decay
        self.peakDecay = peakDecay
    }

    /// Folds one RMS value into the envelope and returns the bar window.
    ///
    /// `rms` maps through a dB curve: −50 dB or lower is silence (0),
    /// −10 dB or higher is full scale (1). A 0.45 power lift then
    /// pushes normal speech up the visible range well — silence and peaks
    /// keep their endpoints (founder review: bars read too small at
    /// a normal voice). Rising levels chase the input at `attack`
    /// speed; falling levels ease toward it at `decay` speed.
    public mutating func push(rms: Float) -> [Float] {
        let decibels = 20 * log10(max(rms, 1e-5))
        let linear = min(max((decibels + 50) / 40, 0), 1)
        let normalized = pow(linear, 0.45)
        if normalized > level {
            level += (normalized - level) * attack
        } else {
            level = normalized + (level - normalized) * decay
        }
        peak = max(normalized, peak * peakDecay)
        bars.append(level)
        if bars.count > barCount {
            bars.removeFirst(bars.count - barCount)
        }
        return bars
    }

    /// Returns the meter to silence.
    public mutating func reset() {
        bars.removeAll()
        level = 0
        peak = 0
    }

    /// Root-mean-square of `samples` — the level `push` expects.
    /// Empty input is silence.
    public static func rms(_ samples: [Float]) -> Float {
        guard samples.isEmpty == false else { return 0 }
        var sum: Float = 0
        for sample in samples {
            sum += sample * sample
        }
        return (sum / Float(samples.count)).squareRoot()
    }

    /// Splits `chunk` into 10 ms blocks (`sampleRate / 100` frames)
    /// and emits one `LevelSample` per block — `sqrt(peak |sample|)`
    /// clamped 0…1, timestamped from `sinceFrames` cumulative audio
    /// (`docs/ui-motion.md` "Waveform").
    ///
    /// The last partial block is emitted too (it still carries audio);
    /// a zero-length tail emits nothing.
    public static func samples(
        from chunk: AudioChunk,
        sinceFrames: Int,
        sampleRate: Int = AudioConstants.sampleRate
    ) -> [LevelSample] {
        let block = sampleRate / 100
        guard block > 0, chunk.samples.isEmpty == false else { return [] }
        var out: [LevelSample] = []
        var offset = 0
        while offset < chunk.samples.count {
            let end = min(offset + block, chunk.samples.count)
            var peak: Float = 0
            for sample in chunk.samples[offset ..< end] {
                peak = max(peak, abs(sample))
            }
            out.append(LevelSample(
                time: Double(sinceFrames + offset) / Double(sampleRate),
                level: min(1, max(0, peak.squareRoot()))
            ))
            offset = end
        }
        return out
    }

}
