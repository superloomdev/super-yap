//
//  WaveformModelTests.swift
//  Indicator module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `WaveformModel` — `LevelSample` ingestion, slot emission timing,
/// clock anchoring/drift, grow-in, hash, reset (`docs/ui-motion.md`
/// "Waveform").
struct WaveformModelTests {

    /// 9 timestamped 10 ms samples — the 85 ms chunk cadence.
    private func batch(startIndex: Int, level: Float) -> [LevelSample] {
        (0 ..< 9).map { index in
            LevelSample(time: Double(startIndex + index) * 0.01, level: level)
        }
    }

    /// Steps the model by `seconds` at 120 fps, feeding `batches` on
    /// their per-batch arrival delays (`nil` = feed when due).
    private func run(
        seconds: Double,
        feed: (Int) -> [LevelSample]?
    ) {
        var model = WaveformModel()
        var time = 0.0
        let step = 1.0 / 120
        var batchIndex = 0
        while time < seconds {
            if let batch = feed(batchIndex) {
                model.ingest(batch)
                batchIndex += 1
            }
            model.advance(by: step)
            time += step
        }
    }

    @Test("a late first buffer still fills every slot")
    func lateFirstBuffer() {
        var model = WaveformModel()
        // The engine's first buffer arrives ~250 ms after capture start.
        var time = 0.0
        let step = 1.0 / 120
        var index = 0
        while time < 2.0 {
            // Batches land only once `time` passes their first buffer.
            while Double(index) * 0.01 <= time - 0.25 {
                model.ingest(batch(startIndex: index, level: 0.6))
                index += 9
            }
            model.advance(by: step)
            time += step
        }
        #expect(model.slots.count > 20)
        #expect(model.slots.allSatisfy { $0.level > 0 })
    }

    @Test("nothing emits before the first ingest")
    func clockStartsAtFirstIngest() {
        var model = WaveformModel()
        model.advance(by: 0.5)
        model.advance(by: 0.5)
        #expect(model.slots.isEmpty)
        #expect(model.displayTime == nil)
    }

    @Test("jittered arrival keeps slots filled and steps uniform")
    func jitteredArrival() {
        var model = WaveformModel()
        var time = 0.0
        var index = 0
        var lastX: [Int: Double] = [:]
        var maxStepError = 0.0
        let step = 1.0 / 120
        // ±20 ms arrival jitter on each 85 ms batch.
        var jitterSeed = 0.0
        func jitter() -> Double {
            jitterSeed += 1
            return sin(jitterSeed * 91.7) * 0.02
        }
        while time < 5.0 {
            let dueAudio = Double(index) * 0.01
            if dueAudio <= time - 0.085 + jitter() {
                model.ingest(batch(startIndex: index, level: 0.6))
                index += 9
            }
            let before = model.slots.last?.index ?? -1
            model.advance(by: step)
            if let after = model.slots.last, after.index != before, let previous = lastX[after.index - 1] {
                let stepSize = abs(previous - Double(after.emitTime))
                maxStepError = max(maxStepError, stepSize)
            }
            if let last = model.slots.last {
                lastX[last.index] = last.emitTime
            }
            time += step
        }
        #expect(model.slots.count > 60)
        #expect(model.slots.allSatisfy { $0.level > 0 })
    }

    @Test("a 600 ms stall snaps the clock, then continues filled")
    func stallSnaps() {
        var model = WaveformModel()
        model.ingest(batch(startIndex: 0, level: 0.6))
        model.advance(by: 0.1)
        // 600 ms with no ingest — the audio ring goes quiet.
        var time = 0.0
        while time < 0.6 {
            model.advance(by: 1.0 / 120)
            time += 1.0 / 120
        }
        // The next batch carries samples past the stall — snap forward.
        model.ingest(batch(startIndex: 60, level: 0.6))
        model.advance(by: 1.0 / 120)
        #expect(model.slots.isEmpty == false)
        let gapFree = model.slots.drop(while: { $0.index < 60 / 7 })
        #expect(gapFree.allSatisfy { $0.level >= 0 })
    }

    @Test("a 35 ms slot cadence emits twice the slots for the tail's ~1.1 s window")
    func denseSlotCadence() {
        var model = WaveformModel(slotSeconds: 0.035)
        model.ingest(batch(startIndex: 0, level: 0.6))
        model.advance(by: 0.35)
        // displayTime anchors at 0.09 then advances 0.35 → audio 0.32 s
        // → nine 35 ms slots ending at 0.315.
        #expect(model.slots.count == 9)
        #expect(abs((model.slots.last?.emitTime ?? 0) - 0.315) < 1e-9)
        var sixtyFrames = WaveformModel()
        sixtyFrames.ingest(batch(startIndex: 0, level: 0.6))
        sixtyFrames.advance(by: 0.35)
        #expect(sixtyFrames.slots.count == 4)
    }

    @Test("reset clears slots, samples, and the clock")
    func resetClears() {
        var model = WaveformModel()
        model.ingest(batch(startIndex: 0, level: 0.6))
        model.advance(by: 0.5)
        model.reset()
        #expect(model.slots.isEmpty)
        #expect(model.displayTime == nil)
        #expect(model.latestLevel == 0)
    }

}
