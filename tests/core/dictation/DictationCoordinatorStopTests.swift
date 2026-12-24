//
//  DictationCoordinatorStopTests.swift
//  Dictation tests: post-roll, sleep stop, secure-input notice.
//

import Foundation
@testable import SuperYap
import Testing

/// Stop paths — post-roll, system sleep, secure input
/// (`docs/flows.md`).
@MainActor
struct DictationCoordinatorStopTests {

    @Test("a user stop keeps capturing 250 ms more, then works")
    func stopPostRoll() async {
        let rig = CoordinatorTestRig.make(postRoll: .milliseconds(250))
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(1))
        await rig.clock.waitForSleepers()
        await rig.press()
        #expect(rig.coordinator.state == .listening)
        #expect(rig.capture.isRunning)
        await rig.passPostRoll()
        #expect(rig.coordinator.state == .working)
        #expect(rig.capture.isRunning == false)
        rig.hotkey.emitPress()
        await Task.megaYield()
        #expect(rig.coordinator.state == .working)
    }

    @Test("a cancel during post-roll stops at once")
    func cancelSkipsPostRoll() async {
        let rig = CoordinatorTestRig.make(postRoll: .milliseconds(250))
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        rig.coordinator.requestCancel()
        #expect(rig.coordinator.state == .idle)
        #expect(rig.capture.isRunning == false)
    }

    @Test("the safety stop skips post-roll")
    func safetySkipsPostRoll() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(3600))
        await rig.clock.waitForSleepers()
        #expect(rig.coordinator.state == .working)
        #expect(rig.capture.isRunning == false)
    }

    @Test("system sleep stops recording without post-roll")
    func sleepStops() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.coordinator.stopForSystemSleep()
        #expect(rig.coordinator.state == .working)
        #expect(rig.capture.isRunning == false)
    }

    @Test("system sleep while idle does nothing")
    func sleepIdle() {
        let rig = CoordinatorTestRig.make()
        rig.coordinator.stopForSystemSleep()
        #expect(rig.coordinator.state == .idle)
        #expect(rig.capture.calls.isEmpty)
    }

    @Test("secure input shows the notice and never fires Return")
    func secureInputNotice() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.pressReturnAfterPaste = true
        rig.inserter.results = [.secureInput]
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(1))
        await rig.clock.waitForSleepers()
        await rig.press()
        await rig.passPostRoll()
        for _ in 0 ..< 20 where rig.inserter.insertedTexts.isEmpty {
            await Task.megaYield()
        }
        // Step the clock through the working dwell until the notice
        // lands; one fixed advance can run before the dwell sleeps.
        for _ in 0 ..< 100 where rig.coordinator.state == .working {
            rig.clock.advance(by: .milliseconds(100))
            await Task.megaYield()
        }
        #expect(rig.coordinator.state == .secureInput)
        #expect(rig.inserter.pressReturnCalls == 0)
    }

}
