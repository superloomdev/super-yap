//
//  LevelMeterTests.swift
//  Level meter module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `LevelMeter` is pure math: normalization, envelope smoothing, peak hold,
/// and the rolling bar window. Values are asserted exactly where the math
/// is deterministic and by property where it is asymptotic.
struct LevelMeterTests {

    @Test("silence produces an all-zero window")
    func silence() {
        var meter = LevelMeter()
        let bars = meter.push(rms: 0)
        #expect(bars == [0])
        #expect(meter.level == 0)
        #expect(meter.peak == 0)
    }

    @Test("rms of an empty buffer is silence")
    func emptyRms() {
        #expect(LevelMeter.rms([]) == 0)
    }

    @Test("rms of a constant signal is its amplitude")
    func constantRms() {
        #expect(LevelMeter.rms([0.5, 0.5, -0.5, -0.5]) == 0.5)
    }

    @Test("rms of a full-scale square wave is 1")
    func fullScaleRms() {
        #expect(LevelMeter.rms([1, -1, 1, -1]) == 1)
    }

    @Test("the window never exceeds the bar count")
    func windowCapped() {
        var meter = LevelMeter(barCount: 5)
        for _ in 0 ..< 10 {
            _ = meter.push(rms: 0.1)
        }
        #expect(meter.bars.count == 5)
    }

    @Test("a full-scale input drives the level toward 1 and clamps it")
    func fullScaleConverges() {
        var meter = LevelMeter()
        var bars: [Float] = []
        for _ in 0 ..< 50 {
            bars = meter.push(rms: 1)
        }
        #expect(bars.last == 1)
        #expect(meter.bars.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    @Test("levels map through the dB curve: -50 dB silence to -10 dB full")
    func decibelMapping() {
        var meter = LevelMeter(attack: 1)
        // −20 dB (rms 0.1) maps to 0.75 linear, lifted by the 0.45
        // power curve to ≈0.88 — normal speech reads bigger.
        let bars = meter.push(rms: 0.1)
        let value = bars.last ?? -1
        #expect(value > 0.87 && value < 0.89)
        meter.reset()
        // −50 dB and below reads silence.
        #expect(meter.push(rms: 0.00316).last == 0)
        meter.reset()
        // −10 dB and above is full scale.
        #expect(meter.push(rms: 0.5).last == 1)
    }

    @Test("clipping input still clamps bars to 1")
    func clippingClamps() {
        var meter = LevelMeter()
        let bars = meter.push(rms: 100)
        #expect(bars.allSatisfy { $0 <= 1 })
    }

    @Test("rising signal attacks faster than a falling signal decays")
    func attackFasterThanDecay() {
        var meter = LevelMeter(attack: 0.8, decay: 0.5)
        _ = meter.push(rms: 1) // level: 0 → 0.8
        let risen = meter.level
        _ = meter.push(rms: 0) // level: 0.8 → 0.4 (decay keeps half the gap)
        #expect(risen == 0.8)
        #expect(meter.level == 0.4)
    }

    @Test("peak holds the loudest level while the signal decays")
    func peakHold() {
        var meter = LevelMeter()
        _ = meter.push(rms: 1)
        let loudPeak = meter.peak
        _ = meter.push(rms: 0)
        _ = meter.push(rms: 0)
        #expect(meter.peak > meter.level)
        #expect(meter.peak <= loudPeak)
    }

    @Test("reset returns the meter to silence")
    func resetClears() {
        var meter = LevelMeter()
        _ = meter.push(rms: 1)
        meter.reset()
        #expect(meter.bars.isEmpty)
        #expect(meter.level == 0)
        #expect(meter.peak == 0)
    }

}
