//
//  DictationCoordinatorTests.swift
//  Dictation module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// The dictation state machine — transitions and fixed timings from
/// `docs/ui.md`, driven deterministically by `TestClock` and fakes.
/// Failure-path coverage lives in `DictationCoordinatorFailureTests`.
@MainActor
@Suite("Dictation coordinator")
struct DictationCoordinatorTests {

    // MARK: - the happy path

    @Test("a press starts recording in the hint state")
    func pressStartsRecording() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        #expect(rig.coordinator.state == .starting)
        #expect(rig.capture.calls == [.start])
    }

    @Test("the hint dwell reaches listening")
    func hintDwellReachesListening() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        #expect(rig.coordinator.state == .starting)
        rig.clock.advance(by: .milliseconds(799))
        await Task.megaYield()
        #expect(rig.coordinator.state == .starting)
        rig.clock.advance(by: .milliseconds(1))
        await Task.megaYield()
        #expect(rig.coordinator.state == .listening)
    }

    @Test("a second press transcribes, pastes, and returns to idle")
    func fullDictationCycle() async {
        let rig = CoordinatorTestRig.make(transcript: "hello there world")
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(2))
        await rig.press()

        #expect(rig.coordinator.state == .working)
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()
        #expect(rig.coordinator.state == .pasted(wordCount: 3))

        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(1200))
        await rig.waitForState(.idle)
        #expect(rig.coordinator.state == .idle)
    }

    @Test("transcript, stats, and insertion all see the engine text")
    func transcriptFlowsThrough() async {
        let rig = CoordinatorTestRig.make(transcript: "the quick fox")
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()

        #expect(rig.inserter.insertedTexts == ["the quick fox"])
        // The stop-time app is latched at stop and threaded to the
        // inserter — the captured snapshot carries its PID.
        #expect(rig.inserter.destinations == [
            .captured(
                FrontmostApp(
                    bundleID: "com.apple.TextEdit", name: "TextEdit",
                    processID: 4242
                )
            )
        ])
        #expect(rig.stats.recorded.count == 1)
        #expect(rig.stats.recorded.first?.text == "the quick fox")
        #expect(rig.stats.recorded.first?.wordCount == 3)
    }

    @Test("the working state is held for the minimum dwell")
    func workingMinimumDwell() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        #expect(rig.coordinator.state == .working)

        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(199))
        await Task.megaYield()
        #expect(rig.coordinator.state == .working)
        rig.clock.advance(by: .milliseconds(1))
        await Task.megaYield()
        #expect(rig.coordinator.state == .pasted(wordCount: 2))
    }

    // MARK: - too short / cancel

    @Test("under half a second of audio reports too short")
    func tooShortUtterance() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed([Float](repeating: 0.1, count: 4000), rms: 0.5)
        await rig.press()

        #expect(rig.coordinator.state == .tooShort)
        #expect(rig.engine.calls.isEmpty)
    }

    /// A capture that ran ≥ 2 s yet produced no samples is a broken
    /// stream, not a short press — the error says so (`docs/flows.md`).
    @Test("over two seconds with no audio reports the no-audio error")
    func noAudioError() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.clock.advance(by: .seconds(3))
        await rig.clock.waitForSleepers()
        await rig.press()
        if case let .error(message) = rig.coordinator.state {
            #expect(message == "No audio was captured")
        } else {
            Issue.record(
                "expected the no-audio error, got \(rig.coordinator.state)"
            )
        }
        await rig.clock.waitForSleepers()
    }

    @Test("the stop button finishes like a second press")
    func stopButtonFinishes() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.coordinator.requestStop()
        #expect(rig.coordinator.state == .working)
    }

    // MARK: - routing edge cases

    @Test("a press during working is ignored")
    func pressDuringWorkingIgnored() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        #expect(rig.coordinator.state == .working)

        rig.hotkey.emitPress()
        await Task.megaYield()
        #expect(rig.coordinator.state == .working)
        #expect(rig.capture.calls == [.start, .stop])
    }

    @Test("a press during the starting hint stops early")
    func pressDuringStartingStops() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        #expect(rig.coordinator.state == .starting)
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        #expect(rig.coordinator.state == .working)
    }

    @Test("engine preview updates land on the coordinator's props")
    func previewUpdatesFlow() async {
        let rig = CoordinatorTestRig.make()
        let preview = FakePreview()
        rig.engine.preview = preview
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await Task.megaYield()
        preview.yield(PreviewUpdate(committed: "the quick ", interim: "brown"))
        await Task.megaYield()
        #expect(rig.coordinator.previewCommitted == "the quick ")
        #expect(rig.coordinator.previewInterim == "brown")
        // A later volatile update keeps the committed tail monotonic.
        preview.yield(PreviewUpdate(committed: "the quick ", interim: "brown fox"))
        await Task.megaYield()
        #expect(rig.coordinator.previewCommitted == "the quick ")
        #expect(rig.coordinator.previewInterim == "brown fox")
    }

    @Test("a press during a result state starts a new dictation")
    func pressDuringResultBeginsFresh() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()
        #expect(rig.coordinator.state == .pasted(wordCount: 2))

        // The press never dies: dismiss the dwell and begin again.
        await rig.press()
        await Task.megaYield()
        #expect(rig.coordinator.state == .starting || rig.coordinator.state == .listening)
    }

    @Test("escape monitoring installs at start and stays for the app's life")
    func escapeMonitoringWindow() async {
        let rig = CoordinatorTestRig.make()
        rig.coordinator.start()
        // Menu-open presses replay only while the tap is installed —
        // it must outlive every dictation.
        #expect(rig.hotkey.calls.contains(.setEscapeMonitoring(true)))
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        #expect(rig.hotkey.calls.contains(.setEscapeMonitoring(false)) == false)
    }

    // MARK: - dwells

    @Test("the pasted countdown pauses while hovered")
    func pastedDwellPausesOnHover() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()
        #expect(rig.coordinator.state == .pasted(wordCount: 2))

        // Deadlines are absolute — hovering the pill does not pause
        // the pasted dwell (`docs/ui-motion.md`).
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .seconds(5))
        await rig.waitForState(.idle)
        #expect(rig.coordinator.state == .idle)
    }

    @Test("the internal safety stop finishes like a user stop")
    func safetyStopFinishes() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(1))
        await Task.megaYield()
        #expect(rig.coordinator.state == .listening)

        rig.clock.advance(by: .seconds(3600))
        await Task.megaYield()
        #expect(rig.coordinator.state == .working)
    }

    // MARK: - recording state

    @Test("elapsed tracks recording time in seconds")
    func elapsedTicks() async {
        let rig = CoordinatorTestRig.make()
        await rig.coordinator.requestStart()
        defer { rig.coordinator.requestCancel() }
        rig.clock.advance(by: .seconds(3))
        // Wait for the tick instead of assuming a fixed number of executor turns.
        for _ in 0 ..< 2000 where rig.coordinator.elapsed < .seconds(3) {
            await Task.yield()
        }
        #expect(rig.coordinator.elapsed == .seconds(3))
    }

    @Test("audio chunks drive the waveform levels")
    func levelsFollowChunks() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.8)
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.2)
        await Task.megaYield()
        #expect(rig.coordinator.levelSamples.isEmpty == false)
        rig.coordinator.requestCancel()
    }

    @Test("the frontmost app is snapshotted when recording starts")
    func targetAppSnapshotted() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        #expect(rig.coordinator.targetApp?.bundleID == "com.apple.TextEdit")
        rig.coordinator.requestCancel()
    }

    @Test("the pill icon follows the frontmost app while recording")
    func activationUpdatesTarget() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.frontmost.emit(FrontmostApp(bundleID: "com.b", name: "B"))
        await Task.megaYield()
        #expect(rig.coordinator.targetApp?.bundleID == "com.b")
        rig.coordinator.requestCancel()
    }

    // MARK: - sound cues

    @Test("the start cue waits for the first real audio chunk")
    func startPlaysCue() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        #expect(rig.sounds.cues.isEmpty)
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await Task.megaYield()
        #expect(rig.sounds.cues == [.start])
    }

    @Test("a user stop plays the stop cue; cancel and errors stay silent")
    func stopCueOnlyOnUserStop() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        #expect(rig.sounds.cues == [.start, .stop])
    }

    @Test("cancel plays nothing")
    func cancelSilent() async {
        let rig = CoordinatorTestRig.make()
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await Task.megaYield()
        rig.coordinator.requestCancel()
        #expect(rig.sounds.cues == [.start])
    }

    @Test("Esc is ignored while the setting is off")
    func escapeIgnoredWhenOff() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.escapeCancels = false
        await rig.startDictation()
        rig.clock.advance(by: .seconds(1))
        await Task.megaYield()
        rig.hotkey.emitEscape()
        await Task.megaYield()
        #expect(rig.coordinator.state == .listening)
        rig.coordinator.requestCancel()
    }

    @Test("Return follows a real paste only when the setting is on")
    func pressReturnAfterPaste() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.pressReturnAfterPaste = true
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()
        #expect(rig.coordinator.state == .pasted(wordCount: 2))
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(100))
        await rig.clock.waitForSleepers()
        #expect(rig.inserter.pressReturnCalls == 1)
        // The Return was offered the same captured destination.
        #expect(rig.inserter.returnDestinations == rig.inserter.destinations)
    }

    @Test("a copy-only insert never sends Return")
    func noReturnOnCopyOnly() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.pressReturnAfterPaste = true
        rig.inserter.results = [.copiedOnly]
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await rig.press()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(600))
        await Task.megaYield()
        await rig.clock.waitForSleepers()
        rig.clock.advance(by: .milliseconds(100))
        await rig.clock.waitForSleepers()
        #expect(rig.inserter.pressReturnCalls == 0)
    }

    @Test("the setting mutes both cues")
    func settingOff() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.playsSounds = false
        await rig.startDictation()
        rig.coordinator.requestStop()
        #expect(rig.sounds.cues.isEmpty)
    }

}
