//
//  StatsStore.swift
//  Stats module: `StatsRecording` persisted as human-readable `stats.json` + `history.json`.
//

import Foundation

/// `stats.json` keys — top-level because `CodingKeys` nested two deep
/// trips the nesting limit.
private enum StatsFileCodingKeys: String, CodingKey {

    case recent, totals, dailyWords

}

/// `StatsRecording` persisted as human-readable JSON files.
/// On-disk shape (SPEC §6): `stats.json` keeps the counts — `totals`
/// (all-time words) and `dailyWords` (`yyyy-MM-dd` → that local day's
/// words, so Today / Last 7 days compute at read time) — while
/// `history.json` keeps the `recent` utterance records (text, words,
/// date, audio refs — the History rows need all three). `StatsFiles`
/// owns the split writes, the one-time migration of a legacy combined
/// `stats.json`, and the journal covering interrupted writes. A
/// missing or corrupt file loads as empty stats.
public final class StatsStore: StatsRecording, @unchecked Sendable {

    /// All-time counters in `stats.json`.
    struct Totals: Codable, Equatable {

        var words: Int

    }

    /// Serialized file shape.
    struct File: Codable {

        var recent: [Utterance]
        var totals: Totals
        var dailyWords: [String: Int]

        init(recent: [Utterance], totals: Totals, dailyWords: [String: Int]) {
            self.recent = recent
            self.totals = totals
            self.dailyWords = dailyWords
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: StatsFileCodingKeys.self)
            recent = try container.decodeIfPresent([Utterance].self, forKey: .recent) ?? []
            totals = try container.decodeIfPresent(Totals.self, forKey: .totals) ?? Totals(words: 0)
            dailyWords = try container.decodeIfPresent([String: Int].self, forKey: .dailyWords) ?? [:]
        }

    }

    /// Maximum entries kept in `recent` (the whole history UI).
    public static let recentLimit = 10

    private let files: StatsFiles
    private let clock: any StatsClock
    private let calendar: Calendar
    private let lock = NSLock()
    private var state: File

    /// Last 10 utterances, newest first.
    public var recent: [Utterance] {
        lock.withLock { state.recent }
    }

    /// Opens (or initializes) the stats files inside `directory`.
    /// - Parameters:
    ///   - directory: app-support directory; created if missing.
    ///   - clock: wall-clock source for timestamps and period boundaries.
    ///   - calendar: period boundaries; tests inject a fixed-locale calendar.
    public init(directory: URL, clock: any StatsClock, calendar: Calendar = .current) {
        let files = StatsFiles(directory: directory)
        self.files = files
        self.clock = clock
        self.calendar = calendar
        state = files.load()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Appends an utterance stamped with the store's clock and persists.
    public func record(text: String, wordCount: Int) {
        record(Utterance(text: text, wordCount: wordCount, date: clock.now()))
    }

    /// Appends a fully-stamped utterance.
    ///
    /// Also `public` so tests (and any future importer) can write entries
    /// with explicit dates without touching the clock.
    public func record(_ utterance: Utterance) {
        lock.withLock {
            state.recent.insert(utterance, at: 0)
            if state.recent.count > Self.recentLimit {
                state.recent.removeLast(state.recent.count - Self.recentLimit)
            }
            state.totals.words += utterance.wordCount
            let key = Self.dayKey(for: utterance.date, calendar: calendar)
            state.dailyWords[key, default: 0] += utterance.wordCount
            pruneDailyWords()
            try? files.save(state)
        }
    }

    /// Inserts an audio entry — the returned ids are the audio-marked
    /// rows trimmed past `recentLimit` (their recordings can be reaped).
    @discardableResult
    private func insertAudio(_ utterance: Utterance) -> [UUID] {
        lock.withLock {
            state.recent.insert(utterance, at: 0)
            let evicted = state.recent
                .dropFirst(Self.recentLimit)
                .filter { $0.audio != nil }.map(\.id)
            if state.recent.count > Self.recentLimit {
                state.recent.removeLast(state.recent.count - Self.recentLimit)
            }
            try? files.save(state)
            return evicted
        }
    }

    public func recordFailed(id: UUID, date: Date, duration: Duration) -> [UUID] {
        insertAudio(Utterance(
            id: id, text: "", wordCount: 0, date: date,
            audio: .failed, duration: duration
        ))
    }

    public func recordRecovered(id: UUID, date: Date, duration: Duration) -> [UUID] {
        insertAudio(Utterance(
            id: id, text: "", wordCount: 0, date: date,
            audio: .recovered, duration: duration
        ))
    }

    public func complete(id: UUID, text: String, wordCount: Int) {
        lock.withLock {
            guard let index = state.recent.firstIndex(where: { $0.id == id }) else { return }
            let entry = state.recent[index]
            state.recent[index] = Utterance(
                id: entry.id, text: text, wordCount: wordCount,
                date: entry.date, audio: nil, duration: entry.duration
            )
            state.totals.words += wordCount
            let key = Self.dayKey(for: entry.date, calendar: calendar)
            state.dailyWords[key, default: 0] += wordCount
            pruneDailyWords()
            try? files.save(state)
        }
    }

    public func remove(id: UUID) {
        lock.withLock {
            state.recent.removeAll { $0.id == id }
            try? files.save(state)
        }
    }

    /// Empties `recent` and persists — totals stay.
    public func clearRecent() {
        lock.withLock {
            state.recent = []
            try? files.save(state)
        }
    }

    /// Zeroes `totals` and `dailyWords` and persists — `recent` stays.
    public func resetStats() {
        lock.withLock {
            state.totals = Totals(words: 0)
            state.dailyWords = [:]
            try? files.save(state)
        }
    }

    /// Word counts computed from `dailyWords` against `clock.now()` —
    /// the 7-day sum is filtered at read time so days older than the
    /// window can never leak back in.
    public func summary() -> StatsSummary {
        lock.withLock {
            let now = clock.now()
            var last7Days = 0
            if let cutoff = calendar.date(byAdding: .day, value: -6, to: now) {
                let cutoffKey = Self.dayKey(for: cutoff, calendar: calendar)
                last7Days = state.dailyWords
                    .filter { $0.key >= cutoffKey }
                    .values.reduce(0, +)
            }
            return StatsSummary(
                todayWords: state.dailyWords[Self.dayKey(for: now, calendar: calendar)] ?? 0,
                last7DaysWords: last7Days,
                totalWords: state.totals.words
            )
        }
    }

    /// Keeps only the last 7 local days (today + the previous 6) —
    /// runs on every record so the map can never grow without bound.
    /// `yyyy-MM-dd` keys compare chronologically as strings.
    private func pruneDailyWords() {
        guard let cutoff = calendar.date(byAdding: .day, value: -6, to: clock.now())
        else { return }
        let cutoffKey = Self.dayKey(for: cutoff, calendar: calendar)
        state.dailyWords = state.dailyWords.filter { $0.key >= cutoffKey }
    }

    /// `yyyy-MM-dd` key built from date components — locale- and
    /// formatter-free so keys are stable across calendars.
    static func dayKey(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

}
