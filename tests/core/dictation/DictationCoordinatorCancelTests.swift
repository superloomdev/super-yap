//
//  DictationCoordinatorCancelTests.swift
//  Dictation tests: Esc/× keeps the take in History, never pastes.
//

import Foundation
@testable import SuperYap
import Testing

/// Cancelling a session never loses the dictation (`docs/flows.md`
/// Esc/×): the take is transcribed and filed in History, the
/// clipboard and the target app stay untouched.
@MainActor
struct DictationCoordinatorCancelTests {

    @Test("escape during listening files the take in History, no paste")
    func escapeCancels() async {
        let rig = CoordinatorTestRig.make(transcript: "the quick fox")
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(1))
        await Task.megaYield()
        rig.hotkey.emitEscape()
        for _ in 0 ..< 20 where rig.stats.recorded.isEmpty {
            await Task.megaYield()
        }

        #expect(rig.coordinator.state == .idle)
        #expect(rig.capture.calls == [.start, .stop])
        #expect(rig.engine.calls.contains(.transcribe(CoordinatorTestRig.enoughSamples)))
        #expect(rig.stats.recorded.first?.text == "the quick fox")
        #expect(rig.inserter.insertedTexts.isEmpty)
    }

    @Test("the cancel button keeps the take in History like escape")
    func cancelButtonCancels() async {
        let rig = CoordinatorTestRig.make(transcript: "the quick fox")
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.coordinator.requestCancel()
        for _ in 0 ..< 20 where rig.stats.recorded.isEmpty {
            await Task.megaYield()
        }
        #expect(rig.coordinator.state == .idle)
        #expect(rig.engine.calls.contains(.transcribe(CoordinatorTestRig.enoughSamples)))
        #expect(rig.stats.recorded.first?.text == "the quick fox")
        #expect(rig.inserter.insertedTexts.isEmpty)
    }

    @Test("a cancel under the minimum duration transcribes nothing")
    func cancelTooShort() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed([Float](repeating: 0.1, count: 4000), rms: 0.5)
        rig.coordinator.requestCancel()
        await Task.megaYield()
        #expect(rig.coordinator.state == .idle)
        #expect(rig.engine.calls.isEmpty)
        #expect(rig.stats.recorded.isEmpty)
    }

    @Test("Esc during transcribing files the take, never pastes")
    func escapeDuringWorking() async {
        let rig = CoordinatorTestRig.make(transcript: "the quick fox")
        let gate = AsyncStream<Void>.makeStream()
        rig.engine.transcribeBlocker = {
            var iterator = gate.stream.makeAsyncIterator()
            _ = await iterator.next()
        }
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        #expect(rig.coordinator.state == .working)
        rig.hotkey.emitEscape()
        await Task.megaYield()
        gate.continuation.yield()
        await Task.megaYield()
        await rig.clock.waitForSleepers()
        #expect(rig.coordinator.state == .idle)
        #expect(rig.inserter.insertedTexts.isEmpty)
        #expect(rig.stats.recorded.first?.text == "the quick fox")
    }

}
