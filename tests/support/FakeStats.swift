//
//  FakeStats.swift
//  Test support: `StatsClock` fixed at a chosen date; `advance` moves it.
//

import Foundation
@testable import SuperYap

/// `StatsClock` fixed at a chosen date; `advance` moves it for tests that
/// need time to pass.
final class FakeStatsClock: StatsClock, @unchecked Sendable {

    private var date: Date

    /// Creates a clock frozen at `date`.
    init(_ date: Date) {
        self.date = date
    }

    /// Moves the clock forward.
    func advance(by interval: TimeInterval) {
        date.addTimeInterval(interval)
    }

    func now() -> Date {
        date
    }

}

/// Recorded-call `StatsRecording`: captured `record` arguments and a canned
/// `summary`/`recent`, for modules that write stats without needing a store.
final class FakeStats: StatsRecording, @unchecked Sendable {

    /// Every `(text, wordCount)` passed to `record`, in order.
    private(set) var recorded: [(text: String, wordCount: Int)] = []

    /// Value returned by `summary()`.
    var summaryResult = StatsSummary()

    /// Value returned by `recent`.
    var recentResult: [Utterance] = []

    var recent: [Utterance] {
        recentResult
    }

    /// Audio entries recorded via the kept-take paths, in order.
    private(set) var audioEntries: [Utterance] = []

    @discardableResult
    func recordFailed(id: UUID, date: Date, duration: Duration) -> [UUID] {
        let entry = Utterance(id: id, text: "", wordCount: 0, date: date, audio: .failed, duration: duration)
        audioEntries.append(entry)
        return []
    }

    @discardableResult
    func recordRecovered(id: UUID, date: Date, duration: Duration) -> [UUID] {
        let entry = Utterance(id: id, text: "", wordCount: 0, date: date, audio: .recovered, duration: duration)
        audioEntries.append(entry)
        return []
    }

    /// `complete` calls, in order.
    private(set) var completed: [UUID] = []
    /// `remove` calls, in order.
    private(set) var removed: [UUID] = []

    func complete(id: UUID, text _: String, wordCount _: Int) {
        completed.append(id)
    }

    func remove(id: UUID) {
        removed.append(id)
        recentResult.removeAll { $0.id == id }
    }

    func record(text: String, wordCount: Int) {
        recorded.append((text, wordCount))
    }

    func summary() -> StatsSummary {
        summaryResult
    }

    func clearRecent() {
        recentResult = []
    }

    func resetStats() {
        summaryResult = StatsSummary()
    }

}
