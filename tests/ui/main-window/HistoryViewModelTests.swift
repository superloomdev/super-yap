//
//  HistoryViewModelTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `HistoryViewModel` — the click-to-copy flash (`docs/ui.md`
/// "History").
@MainActor
struct HistoryViewModelTests {

    private let stats = FakeStats()
    private let clock = TestClock()

    private func makeViewModel(
        stats: FakeStats = FakeStats(),
        recordings: FakeRecordingStore = FakeRecordingStore(),
        dictation: FakeDictation = FakeDictation(),
        revealer: FakeFileRevealer = FakeFileRevealer()
    ) -> HistoryViewModel {
        stats.recentResult = [
            Utterance(text: "newest", wordCount: 1, date: Date()),
            Utterance(text: "older", wordCount: 1, date: Date())
        ]
        let feed = StatsFeed(
            stats: stats, clipboard: FakePasteboard(),
            dictation: FakeDictation()
        )
        feed.refresh()
        return HistoryViewModel(
            feed: feed, clock: clock, stats: stats,
            recordings: recordings, dictation: dictation, revealer: revealer
        )
    }

    @Test("transcribe success completes the entry")
    func transcribeSuccess() async {
        let stats = FakeStats()
        let dictation = FakeDictation()
        let id = UUID()
        let viewModel = makeViewModel(stats: stats, dictation: dictation)
        viewModel.transcribe(id: id)
        for _ in 0 ..< 10 where viewModel.transcribingID == id {
            await Task.megaYield()
        }
        #expect(viewModel.transcribedID == id)
        #expect(viewModel.failedIDs.isEmpty)
    }

    @Test("transcribe failure marks the row")
    func transcribeFailure() async {
        let dictation = FakeDictation()
        dictation.keptResult = false
        let id = UUID()
        let viewModel = makeViewModel(dictation: dictation)
        viewModel.transcribe(id: id)
        for _ in 0 ..< 10 where viewModel.transcribingID == id {
            await Task.megaYield()
        }
        #expect(viewModel.failedIDs.contains(id))
        #expect(viewModel.transcribedID == nil)
    }

    @Test("delete removes the entry and the file")
    func deleteRemoves() {
        let stats = FakeStats()
        let recordings = FakeRecordingStore()
        let id = UUID()
        stats.recentResult = [
            Utterance(id: id, text: "", wordCount: 0, date: Date(), audio: .failed)
        ]
        let viewModel = makeViewModel(stats: stats, recordings: recordings)
        viewModel.delete(id: id)
        #expect(recordings.deleted == [id])
        #expect(stats.removed == [id])
    }

    @Test("show in Finder hands the file URL to the revealer")
    func finderReveals() {
        let recordings = FakeRecordingStore()
        let revealer = FakeFileRevealer()
        let id = UUID()
        let url = URL(fileURLWithPath: "/tmp/kept.wav")
        recordings.fileURLs = [id: url]
        let viewModel = makeViewModel(recordings: recordings, revealer: revealer)
        viewModel.showInFinder(id: id)
        #expect(revealer.revealed == [url])
    }

    @Test("copying a row flashes its copied state for 1.2 s")
    func copiedFlash() async {
        let viewModel = makeViewModel()
        let id = viewModel.utterances[0].id
        viewModel.copy(id: id)
        #expect(viewModel.copiedID == id)
        await clock.waitForSleepers()
        clock.advance(by: .milliseconds(1200))
        for _ in 0 ..< 2000 where viewModel.copiedID != nil {
            await Task.yield()
        }
        #expect(viewModel.copiedID == nil)
    }

    @Test("copying another row moves the flash")
    func flashMoves() {
        let viewModel = makeViewModel()
        let first = viewModel.utterances[0].id
        let second = viewModel.utterances[1].id
        viewModel.copy(id: first)
        #expect(viewModel.copiedID == first)
        viewModel.copy(id: second)
        #expect(viewModel.copiedID == second)
    }

}
