//
//  DictationCoordinatorFailureTests.swift
//  Dictation module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// Dictation coordinator failure surfaces — every failure path lands on a
/// notice state and returns to idle (`docs/ui.md` state machine).
@MainActor
@Suite("Dictation coordinator failure paths")
struct DictationCoordinatorFailureTests {

    @Test("a denied microphone shows the error notice without recording")
    func microphoneDenied() async {
        let rig = CoordinatorTestRig.make()
        rig.permissions.microphone = .denied
        rig.permissions.requestResult = false
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(message: DictationCoordinator.microphoneNeededMessage))
        #expect(rig.capture.calls.isEmpty)
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(1500))
        await rig.waitForState(.idle)
        #expect(rig.coordinator.state == .idle)
    }

    @Test("a missing model shows the error notice without recording")
    func modelMissing() async {
        let rig = CoordinatorTestRig.make()
        rig.engine.status = .notDownloaded
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(message: DictationCoordinator.noModelMessage))
        #expect(rig.capture.calls.isEmpty)
    }

    @Test("an unprepared model blocks the press without recording")
    func modelPreparing() async {
        let rig = CoordinatorTestRig.make()
        rig.engine.status = .preparing
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(message: "Preparing speech recognition"))
        #expect(rig.capture.calls.isEmpty)
    }

    @Test("a failed preparation names the Settings retry path")
    func modelPreparationFailed() async {
        let rig = CoordinatorTestRig.make()
        rig.engine.status = .preparationFailed
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(
            message: "Open Settings to retry model preparation"
        ))
        #expect(rig.capture.calls.isEmpty)
    }

    @Test("untrusted accessibility names the fix without recording")
    func accessibilityUntrusted() async {
        let rig = CoordinatorTestRig.make()
        rig.permissions.accessibility = .notTrusted
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(
            message: "Allow Accessibility in Settings to dictate"
        ))
        #expect(rig.capture.calls.isEmpty)
    }

    @Test("readiness recovering lets the next press record")
    func readinessRecovery() async {
        let rig = CoordinatorTestRig.make()
        rig.engine.status = .preparing
        await rig.startDictation()
        #expect(rig.capture.calls.isEmpty)

        // The error notice dwells before returning to idle.
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(1500))
        await rig.waitForState(.idle)
        rig.engine.status = .downloaded
        await rig.startDictation()
        #expect(rig.capture.calls == [.start])
    }

    @Test("a capture failure shows the error notice")
    func captureFails() async {
        let rig = CoordinatorTestRig.make()
        rig.capture.startError = AudioCaptureError.alreadyRunning
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(message: DictationCoordinator.captureFailedMessage))
    }

    @Test("a missing input device names the fix")
    func captureNoInputDevice() async {
        let rig = CoordinatorTestRig.make()
        rig.capture.startError = AudioCaptureError.noInputDevice
        await rig.startDictation()

        #expect(rig.coordinator.state == .error(
            message: "No microphone input device. Check Sound settings."
        ))
    }

    @Test("a changed paste target shows the recovery copy")
    func targetChangedNotice() async {
        let rig = CoordinatorTestRig.make()
        rig.inserter.results = [.failed(.targetChanged)]
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()

        #expect(rig.coordinator.state == .error(
            message: "Paste target changed. Copy the text from History."
        ))
    }

    @Test("an engine failure shows the error notice")
    func engineFails() async {
        let rig = CoordinatorTestRig.make()
        rig.engine.defaultResult = .failure(TranscriptionError.notPrepared)
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await rig.waitForState(
            .error(message: DictationCoordinator.transcriptionFailedMessage)
        )

        #expect(rig.coordinator.state == .error(message: DictationCoordinator.transcriptionFailedMessage))
        #expect(rig.stats.recorded.isEmpty)
    }

    @Test("an insertion failure shows its reason")
    func insertionFails() async {
        let rig = CoordinatorTestRig.make()
        rig.inserter.results = [.failed(.eventCreationFailed)]
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()

        #expect(rig.coordinator.state == .error(
            message: "Couldn't send paste. Copy the text from History."
        ))
    }

    @Test("a copy-only insert without accessibility shows no permission")
    func copiedOnlyWithoutAccessibility() async {
        let rig = CoordinatorTestRig.make()
        rig.inserter.results = [.copiedOnly]
        await rig.startDictation()
        // Revoked *after* capture started — the begin gate needs AX,
        // so the copy-only fallback only exists post-revocation.
        rig.permissions.accessibility = .notTrusted
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()

        #expect(rig.coordinator.state == .noPermission)
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .seconds(30))
        await rig.waitForState(.idle)
        #expect(rig.coordinator.state == .idle)
    }

    @Test("a copy-only insert while trusted shows copied")
    func copiedOnlyWhileTrusted() async {
        let rig = CoordinatorTestRig.make()
        rig.inserter.results = [.copiedOnly]
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()

        #expect(rig.coordinator.state == .copied)
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(2400))
        await rig.waitForState(.idle)
        #expect(rig.coordinator.state == .idle)
    }

    @Test("dismiss clears a notice early")
    func dismissClearsNotice() async {
        let rig = CoordinatorTestRig.make()
        rig.inserter.results = [.copiedOnly]
        await rig.startDictation()
        // Revoked *after* capture started — the begin gate needs AX,
        // so the copy-only fallback only exists post-revocation.
        rig.permissions.accessibility = .notTrusted
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()
        #expect(rig.coordinator.state == .noPermission)

        rig.coordinator.dismiss()
        #expect(rig.coordinator.state == .idle)
    }

}
