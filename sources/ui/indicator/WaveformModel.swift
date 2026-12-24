//
//  WaveformModel.swift
//  Indicator module: The waveform's pure state — `LevelSample`s bucketed into scrolling slots.
//

import Foundation

/// The waveform's pure state — `LevelSample`s (10 ms audio blocks) in,
/// 70 ms bar slots out (`docs/ui-motion.md` "Waveform").
///
/// No clocks or sleeps — `advance(by:)` takes the view's clamped
/// frame dt; the model owns the display clock. The clock starts at the
/// first `ingest` (audio time 0 = the first captured frame, which the
/// audio engine delivers late) and self-corrects toward the newest
/// sample (`docs/ui-motion.md` "Waveform").
public struct WaveformModel: Sendable {

    /// Ring capacity — 96 slots (≈ 6.7 s at 70 ms, ≈ 3.4 s at 35 ms).
    public static let capacity = 96
    /// Default slot cadence — a new bar slot every 70 ms of audio.
    public static let defaultSlotSeconds = 0.070
    /// The fixed display latency — samples are drawn this far behind
    /// real time so a slot's samples always arrive before it emits.
    public static let latency = 0.12

    /// Audio seconds per emitted bar slot — injectable so a denser
    /// history (the 35 ms tail) reuses the same clock/drift pipeline.
    public let slotSeconds: Double

    /// Creates an empty model emitting one slot per `slotSeconds`.
    public init(slotSeconds: Double = WaveformModel.defaultSlotSeconds) {
        self.slotSeconds = slotSeconds
    }

    /// One emitted bar: its slot index (stable across scroll-out),
    /// its level, and the audio time it finished collecting.
    public struct Slot: Equatable, Sendable {

        public let index: Int
        public let level: Float
        /// `displayTime` at which this slot emits — `(index + 1) ·
        /// slotSeconds` after `latency` is applied.
        public let emitTime: Double

    }

    /// Emitted slots, oldest first.
    public private(set) var slots: [Slot] = []

    /// Seconds on the waveform's own clock — `nil` until the first
    /// ingest anchors it to the newest sample.
    public private(set) var displayTime: Double?

    /// Samples ingested so far, newest last — pruned once older than
    /// every pending slot needs.
    private var samples: [LevelSample] = []

    /// The newest sample's level — the strip's "is it alive" value.
    public var latestLevel: Float {
        samples.last?.level ?? 0
    }

    /// Ingests a batch of timestamped samples (appended per chunk). The
    /// first batch anchors the clock at the newest sample's end, so the
    /// strip is always `latency` behind real audio — the engine's
    /// first-buffer delay never emits empty slots.
    public mutating func ingest(_ batch: [LevelSample]) {
        guard batch.isEmpty == false else { return }
        samples.append(contentsOf: batch)
        if displayTime == nil {
            displayTime = newestSampleEnd
        }
    }

    /// The newest ingested sample's end time (`time + 10 ms`).
    private var newestSampleEnd: Double {
        (samples.last?.time ?? 0) + 0.01
    }

    /// Advances the display clock by a clamped frame `dt`, correcting
    /// drift toward the newest sample end: `dt · (1 + error·0.5)`
    /// clamped to ±10%, a >0.5 s stall snaps to `newestSampleEnd`.
    /// Nothing emits before the first `ingest`.
    public mutating func advance(by delta: Double) {
        guard var time = displayTime else { return }
        let error = newestSampleEnd - time
        if error > 0.5 {
            time = newestSampleEnd
        } else {
            time += delta * (1 + min(0.1, max(-0.1, error * 0.5)))
        }
        displayTime = time
        emitDueSlots()
    }

    /// Emits every slot whose end time the clock has passed — slot k
    /// covers audio `[k·slotSeconds, (k+1)·slotSeconds)` and carries the
    /// max of its samples, or 0 when empty.
    private mutating func emitDueSlots() {
        let audioTime = (displayTime ?? 0) - Self.latency
        guard audioTime >= 0 else { return }
        let nextIndex = (slots.last?.index ?? -1) + 1
        var index = nextIndex
        while Double(index + 1) * slotSeconds <= audioTime {
            let start = Double(index) * slotSeconds
            let end = start + slotSeconds
            var level: Float = 0
            for sample in samples {
                if sample.time >= start, sample.time < end {
                    level = max(level, sample.level)
                }
            }
            slots.append(Slot(index: index, level: level, emitTime: end))
            index += 1
        }
        if slots.count > Self.capacity {
            slots.removeFirst(slots.count - Self.capacity)
        }
        let pruneBefore = Double(index) * slotSeconds
        samples.removeAll { $0.time < pruneBefore }
    }

    /// Grow-in factor for a bar `age` seconds old — 0.06 s ease-out.
    public static func growIn(age: Double) -> Double {
        let fraction = max(0, min(1, age / 0.06))
        return 1 - (1 - fraction) * (1 - fraction)
    }

    /// Per-slot height jitter — deterministic hash, stable per index.
    public static func slotJitter(_ slotIndex: Int) -> Double {
        let seed = sin(Double(slotIndex) * 12.9898) * 43758.5453
        return seed - seed.rounded(.down)
    }

    /// Clears slots, samples, and the clock — recording start.
    public mutating func reset() {
        slots = []
        samples = []
        displayTime = nil
    }

}
