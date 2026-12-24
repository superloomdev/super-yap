//
//  RecordingReconcilerTests.swift
//  Recordings tests: the launch reconcile plan.
//

import Foundation
@testable import SuperYap
import Testing

/// `RecordingReconciler` plan cases (`docs/flows.md` recordings).
@Suite("Recording reconciler")
struct RecordingReconcilerTests {

    private func stored(_ id: UUID) -> StoredRecording {
        StoredRecording(
            id: id, date: Date(),
            fileURL: URL(fileURLWithPath: "/tmp/x.wav"), duration: .seconds(2)
        )
    }

    @Test("a matched pair needs nothing")
    func matchNeedsNothing() {
        let id = UUID()
        let plan = RecordingReconciler.reconcile(
            recordings: [stored(id)],
            history: [Utterance(id: id, text: "", wordCount: 0, date: Date(), audio: .failed)]
        )
        #expect(plan.recover.isEmpty)
        #expect(plan.removeEntries.isEmpty)
    }

    @Test("a file with no History entry is recovered")
    func orphanFileRecovered() {
        let item = stored(UUID())
        let plan = RecordingReconciler.reconcile(recordings: [item], history: [])
        #expect(plan.recover == [item])
        #expect(plan.removeEntries.isEmpty)
    }

    @Test("an audio entry with no file is removed")
    func orphanEntryRemoved() {
        let id = UUID()
        let plan = RecordingReconciler.reconcile(
            recordings: [],
            history: [Utterance(id: id, text: "", wordCount: 0, date: Date(), audio: .failed)]
        )
        #expect(plan.recover.isEmpty)
        #expect(plan.removeEntries == [id])
    }

    @Test("plain text entries are untouched")
    func plainEntries() {
        let plan = RecordingReconciler.reconcile(
            recordings: [],
            history: [Utterance(text: "hi", wordCount: 1, date: Date())]
        )
        #expect(plan.recover.isEmpty)
        #expect(plan.removeEntries.isEmpty)
    }

}
