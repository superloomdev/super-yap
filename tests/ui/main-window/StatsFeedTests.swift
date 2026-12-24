//
//  StatsFeedTests.swift
//  Main window module tests.
//

import AppKit
import Foundation
@testable import SuperYap
import Testing

/// `StatsFeed` — the observable owner in front of the lock-based
/// store: mutations refresh the snapshot and fire observation;
/// dictation results refresh it too (`docs/architecture.md`).
/// Tiny sendable flag for `onChange` captures.
private final class Flag: @unchecked Sendable {

    var value = false

}

@MainActor
struct StatsFeedTests {

    private let stats = FakeStats()
    private let clipboard = FakePasteboard()
    private let dictation = FakeDictation()

    private func makeFeed() -> StatsFeed {
        StatsFeed(stats: stats, clipboard: clipboard, dictation: dictation)
    }

    @Test("reset zeroes the summary and fires observation")
    func resetRefreshes() async {
        let feed = makeFeed()
        stats.summaryResult = StatsSummary(
            todayWords: 4, last7DaysWords: 40, totalWords: 400
        )
        feed.refresh()
        let fired = Flag()
        withObservationTracking {
            _ = feed.summary
        } onChange: {
            fired.value = true
        }
        feed.resetStats()
        #expect(feed.summary == StatsSummary())
        await Task.yield()
        #expect(fired.value)
    }

    @Test("clear recent empties history and fires observation")
    func clearRefreshes() async {
        let feed = makeFeed()
        stats.recentResult = [
            Utterance(text: "hi there", wordCount: 2, date: Date())
        ]
        feed.refresh()
        let fired = Flag()
        withObservationTracking {
            _ = feed.recent
        } onChange: {
            fired.value = true
        }
        feed.clearRecent()
        #expect(feed.recent.isEmpty)
        await Task.yield()
        #expect(fired.value)
    }

    @Test("a dictation result refreshes the snapshot")
    func resultRefreshes() async {
        let feed = makeFeed()
        #expect(feed.recent.isEmpty)
        stats.recentResult = [
            Utterance(text: "just dictated", wordCount: 2, date: Date())
        ]
        dictation.state = .pasted(wordCount: 2)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(feed.recent.count == 1)
    }

    @Test("copy writes the utterance text to the clipboard")
    func copyWrites() {
        let utterance = Utterance(text: "copy me", wordCount: 2, date: Date())
        stats.recentResult = [utterance]
        let feed = makeFeed()
        feed.copy(id: utterance.id)
        #expect(clipboard.writtenText == "copy me")
    }

}
