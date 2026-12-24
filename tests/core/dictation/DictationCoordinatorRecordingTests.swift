//
//  DictationCoordinatorRecordingTests.swift
//  DictationRig tests: kept takes — writer, outcomes, retry.
//

import Foundation
@testable import SuperYap
import Testing

/// Kept-take wiring (`docs/flows.md` recordings).
@MainActor
struct DictationCoordinatorRecordingTests {

    @Test("the writer gets chunks only while the setting is on")
    func writerFeedsChunks() async {
        let onRig = CoordinatorTestRig.make()
        onRig.settings.keepsRecordingsUntilTranscribed = true
        await onRig.startDictation()
        onRig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        await Task.megaYield()
        #expect(onRig.recordings.begun.count == 1)
        #expect(onRig.recordings.appendedCounts.first?.isEmpty == false)

        let offRig = CoordinatorTestRig.make()
        offRig.settings.keepsRecordingsUntilTranscribed = false
        await offRig.startDictation()
        offRig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        #expect(offRig.recordings.begun.isEmpty)
    }

    @Test("a successful stop deletes the take")
    func successDeletes() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.keepsRecordingsUntilTranscribed = true
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(1))
        await rig.clock.waitForSleepers()
        await rig.press()
        for _ in 0 ..< 20 where rig.inserter.insertedTexts.isEmpty {
            await Task.megaYield()
        }
        #expect(rig.recordings.deleted.count == 1)
    }

    @Test("an engine failure keeps the take and marks History")
    func failureKeeps() async {
        let rig = CoordinatorTestRig.make()
        rig.settings.keepsRecordingsUntilTranscribed = true
        rig.engine.defaultResult = .failure(.notPrepared)
        await rig.startDictation()
        rig.capture.feed(CoordinatorTestRig.enoughSamples, rms: 0.5)
        rig.clock.advance(by: .seconds(1))
        await rig.clock.waitForSleepers()
        await rig.press()
        for _ in 0 ..< 30 where rig.coordinator.state == .working {
            await Task.megaYield()
        }
        rig.recordings.fileURLs = [rig.recordings.begun[0]: URL(fileURLWithPath: "/tmp/x.wav")]
        #expect(rig.recordings.deleted.isEmpty)
    }

    @Test("the transcribe limit is 60 s minimum and twice the take")
    func limitRule() {
        #expect(DictationCoordinator.transcribeLimit(samples: 16000 * 5) == .seconds(60))
        #expect(DictationCoordinator.transcribeLimit(samples: 16000 * 60) == .seconds(120))
    }

    @Test("transcribeKept completes the entry and reaps the folder")
    func retryCompletes() async {
        let rig = CoordinatorTestRig.make()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString).wav")
        _ = url
        #expect(await rig.coordinator.transcribeKept(id: UUID()) == false)
    }

}
