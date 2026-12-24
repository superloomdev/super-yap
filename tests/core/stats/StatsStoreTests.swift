//
//  StatsStoreTests.swift
//  Stats module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `StatsStore` against a temp directory with a fixed Gregorian UTC
/// calendar and a fixed clock — so today/last-7-days boundaries are
/// asserted exactly, including midnight and week rollover.
struct StatsStoreTests {

    /// Fixed calendar: ISO-style Gregorian, UTC — so day boundaries in
    /// tests are unambiguous.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// `now`: Friday 2026-10-30 15:00 UTC.
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: 15)) ?? .distantPast
    }

    private func makeStore(
        at date: Date? = nil,
        directory: URL? = nil
    ) throws -> (StatsStore, URL) {
        let dir = directory ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-stats-\(UUID().uuidString)")
        let store = StatsStore(
            directory: dir,
            clock: FakeStatsClock(date ?? now),
            calendar: calendar
        )
        return (store, dir)
    }

    private func utterance(
        _ text: String = "hello",
        words: Int = 1,
        on day: DateComponents
    ) -> Utterance {
        Utterance(
            text: text,
            wordCount: words,
            date: calendar.date(from: day) ?? .distantPast
        )
    }

    @Test("a recorded utterance appears first in recent")
    func recordAppearsFirst() throws {
        let (store, _) = try makeStore()
        store.record(text: "newest", wordCount: 1)
        store.record(text: "older", wordCount: 1)
        #expect(store.recent.map(\.text) == ["older", "newest"])
    }

    @Test("recent keeps only the last ten utterances")
    func recentCappedAtTen() throws {
        let (store, _) = try makeStore()
        for index in 0 ..< 12 {
            store.record(text: "u\(index)", wordCount: 1)
        }
        #expect(store.recent.count == 10)
        #expect(store.recent.first?.text == "u11")
    }

    @Test("all-time words accumulate beyond the recent window")
    func allTimeAccumulates() throws {
        let (store, _) = try makeStore()
        for _ in 0 ..< 12 {
            store.record(text: "a b c", wordCount: 3)
        }
        #expect(store.summary().totalWords == 36)
    }

    @Test("records on different days land in different day buckets")
    func dayBucketing() throws {
        let (store, _) = try makeStore()
        store.record(utterance(words: 2, on: .init(year: 2026, month: 10, day: 30, hour: 9)))
        store.record(utterance(words: 3, on: .init(year: 2026, month: 10, day: 30, hour: 23)))
        store.record(utterance(words: 4, on: .init(year: 2026, month: 10, day: 29, hour: 12)))
        #expect(store.summary().todayWords == 5)
        #expect(store.summary().last7DaysWords == 9)
    }

    @Test("today's words respect the midnight boundary")
    func midnightBoundary() throws {
        let (store, _) = try makeStore()
        store.record(utterance(words: 2, on: .init(year: 2026, month: 10, day: 29, hour: 23, minute: 59)))
        store.record(utterance(words: 3, on: .init(year: 2026, month: 10, day: 30, hour: 0, minute: 1)))
        #expect(store.summary().todayWords == 3)
        #expect(store.summary().last7DaysWords == 5)
    }

    @Test("the last-7-days window excludes day eight and older")
    func sevenDayWindowExcludesDayEight() throws {
        let (store, _) = try makeStore() // now = Friday 2026-10-30
        store.record(utterance(words: 1, on: .init(year: 2026, month: 10, day: 30))) // today
        store.record(utterance(words: 2, on: .init(year: 2026, month: 10, day: 24))) // day -6, in window
        store.record(utterance(words: 4, on: .init(year: 2026, month: 10, day: 23))) // day -7, out
        store.record(utterance(words: 8, on: .init(year: 2026, month: 9, day: 1))) // older still
        #expect(store.summary().last7DaysWords == 3)
        #expect(store.summary().totalWords == 15)
    }

    @Test("daily words are pruned to the last seven days on record")
    func recordPrunesOldDays() throws {
        let (store, dir) = try makeStore()
        store.record(utterance(words: 9, on: .init(year: 2026, month: 9, day: 1)))
        store.record(utterance(words: 3, on: .init(year: 2026, month: 10, day: 23)))
        store.record(utterance(words: 1, on: .init(year: 2026, month: 10, day: 24)))
        let text = try String(
            contentsOf: dir.appendingPathComponent("stats.json"), encoding: .utf8
        )
        #expect(text.contains("\"2026-10-23\"") == false)
        #expect(text.contains("\"2026-09-01\"") == false)
        #expect(text.contains("\"2026-10-24\""))
    }

    @Test("state survives a reload through a second store instance")
    func persistenceRoundTrip() throws {
        let (store, dir) = try makeStore()
        store.record(text: "persist me", wordCount: 3)
        let (reloaded, _) = try makeStore(directory: dir)
        #expect(reloaded.recent.first?.text == "persist me")
        #expect(reloaded.summary().totalWords == 3)
    }

    @Test("a corrupt stats file loads as empty stats and keeps working")
    func corruptFileLoadsEmpty() throws {
        let (_, dir) = try makeStore()
        try Data("not json".utf8).write(to: dir.appendingPathComponent("stats.json"))
        let (reloaded, _) = try makeStore(directory: dir)
        #expect(reloaded.recent.isEmpty)
        reloaded.record(text: "fine now", wordCount: 2)
        #expect(reloaded.summary().totalWords == 2)
    }

    @Test("counts and history are written as separate readable JSON files")
    func fileWritten() throws {
        let (store, dir) = try makeStore()
        store.record(text: "on disk", wordCount: 2)
        let counts = try String(
            contentsOf: dir.appendingPathComponent("stats.json"), encoding: .utf8
        )
        #expect(counts.contains("\"dailyWords\""))
        #expect(counts.contains("\"totals\""))
        #expect(counts.contains("\"recent\"") == false)
        #expect(counts.contains("on disk") == false)
        let history = try String(
            contentsOf: dir.appendingPathComponent("history.json"), encoding: .utf8
        )
        #expect(history.contains("\"recent\""))
        #expect(history.contains("on disk"))
        #expect(history.contains("\"totals\"") == false)
        let journal = dir.appendingPathComponent(".stats-transaction.json")
        #expect(FileManager.default.fileExists(atPath: journal.path) == false)
    }

    @Test("a legacy combined stats.json migrates into the split files once")
    func legacyCombinedFileMigrates() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-stats-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let legacy = """
        {"recent":[{"id":"F37A0C2D-498E-4CDF-8095-A61405FE7FD3","text":"legacy transcript","wordCount":2,"date":"2026-10-30T14:00:00Z"}],
        "totals":{"words":42},"dailyWords":{"2026-10-30":12}}
        """
        try Data(legacy.utf8).write(to: dir.appendingPathComponent("stats.json"))

        let (migrated, _) = try makeStore(directory: dir)
        #expect(migrated.recent.map(\.text) == ["legacy transcript"])
        #expect(migrated.summary().totalWords == 42)
        #expect(migrated.summary().todayWords == 12)
        let counts = try String(
            contentsOf: dir.appendingPathComponent("stats.json"), encoding: .utf8
        )
        let history = try String(
            contentsOf: dir.appendingPathComponent("history.json"), encoding: .utf8
        )
        #expect(counts.contains("legacy transcript") == false)
        #expect(history.contains("legacy transcript"))

        // A second open reads the split files — no re-migration, no duplicates.
        let (reopened, _) = try makeStore(directory: dir)
        #expect(reopened.recent.map(\.text) == ["legacy transcript"])
        #expect(reopened.summary().totalWords == 42)
    }

    @Test("a leftover journal finishes the interrupted write once")
    func interruptedTransactionFinishes() throws {
        let (store, dir) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        store.record(text: "old", wordCount: 1)
        let journal = """
        {"recent":[{"id":"F37A0C2D-498E-4CDF-8095-A61405FE7FD3","text":"new snapshot","wordCount":2,"date":"2026-10-30T14:00:00Z"}],
        "totals":{"words":57},"dailyWords":{"2026-10-30":12}}
        """
        try Data(journal.utf8).write(
            to: dir.appendingPathComponent(".stats-transaction.json")
        )

        let (reopened, _) = try makeStore(directory: dir)
        #expect(reopened.recent.map(\.text) == ["new snapshot"])
        #expect(reopened.summary().totalWords == 57)
        #expect(reopened.summary().todayWords == 12)
        let journalURL = dir.appendingPathComponent(".stats-transaction.json")
        #expect(FileManager.default.fileExists(atPath: journalURL.path) == false)
        let counts = try String(
            contentsOf: dir.appendingPathComponent("stats.json"), encoding: .utf8
        )
        #expect(counts.contains("new snapshot") == false)

        // Reopening again loads the finished files, not a doubled replay.
        let (again, _) = try makeStore(directory: dir)
        #expect(again.recent.map(\.text) == ["new snapshot"])
        #expect(again.summary().totalWords == 57)
    }

    @Test("clear recent empties history but keeps the totals")
    func clearRecent() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = StatsStore(directory: dir, clock: FakeStatsClock(Date()))
        store.record(text: "one two", wordCount: 2)
        store.clearRecent()
        #expect(store.recent.isEmpty)
        #expect(store.summary().totalWords == 2)
        // And it persisted.
        let reopened = StatsStore(directory: dir, clock: FakeStatsClock(Date()))
        #expect(reopened.recent.isEmpty)
        #expect(reopened.summary().totalWords == 2)
    }

    @Test("reset stats zeroes the counts but keeps the history")
    func resetStats() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = StatsStore(directory: dir, clock: FakeStatsClock(Date()))
        store.record(text: "one two", wordCount: 2)
        store.resetStats()
        #expect(store.summary() == StatsSummary())
        #expect(store.recent.count == 1)
        let reopened = StatsStore(directory: dir, clock: FakeStatsClock(Date()))
        #expect(reopened.summary() == StatsSummary())
        #expect(reopened.recent.count == 1)
    }

}
