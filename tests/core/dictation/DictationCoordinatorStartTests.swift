//
//  DictationCoordinatorStartTests.swift
//  Dictation module tests: the direct `requestStart` entry point.
//

import Foundation
@testable import SuperYap
import Testing

/// Direct starts (`docs/flows.md` "Floating Mic Button") — the same
/// gating path a hotkey press takes, with no synthesized key events.
@MainActor
struct DictationCoordinatorStartTests {

    @Test("a direct start from idle begins one take")
    func directStartBegins() async {
        let rig = CoordinatorTestRig.make()
        await rig.coordinator.requestStart()
        await rig.clock.waitForSleepers()
        await Task.megaYield()
        #expect(rig.capture.calls == [.start])
        #expect(rig.coordinator.state == .listening || rig.coordinator.state == .starting)
    }

    @Test("repeat direct starts during a take do not stop or restart it")
    func repeatStartsAreNoOps() async {
        let rig = CoordinatorTestRig.make()
        await rig.coordinator.requestStart()
        await rig.coordinator.requestStart()
        await rig.clock.waitForSleepers()
        await Task.megaYield()
        await rig.coordinator.requestStart()
        await Task.megaYield()
        #expect(rig.capture.calls == [.start])
        // The take is still live — the normal stop route works.
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.coordinator.requestStop()
        await rig.passPostRoll()
        #expect(rig.coordinator.state == .working)
    }

    @Test("a direct start without Accessibility cannot capture")
    func missingAccessibilityBlocks() async {
        let rig = CoordinatorTestRig.make()
        rig.permissions.accessibility = .notTrusted
        await rig.coordinator.requestStart()
        await Task.megaYield()
        #expect(rig.capture.calls.isEmpty)
        #expect(rig.coordinator.state == .error(
            message: "Allow Accessibility in Settings to dictate"
        ))
    }

    @Test("a direct start before the model is ready cannot capture")
    func unreadyModelBlocks() async {
        let rig = CoordinatorTestRig.make()
        rig.engine.status = .preparing
        await rig.coordinator.requestStart()
        await Task.megaYield()
        #expect(rig.capture.calls.isEmpty)
    }

    @Test("the recording shortcut starts capture without inserting text")
    func hotkeyStartDoesNotInsert() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        #expect(rig.capture.calls == [.start])
        #expect(rig.inserter.insertedTexts.isEmpty)
        rig.coordinator.requestCancel()
    }

}
