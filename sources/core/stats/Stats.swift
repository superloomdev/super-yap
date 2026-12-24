//
//  Stats.swift
//  Stats module: One completed dictation: the transcript plus when it was produced.
//

import Foundation

/// One completed dictation: the transcript plus when it was produced.
/// Kept-take audio next to a history entry (`docs/architecture.md`).
public enum UtteranceAudio: String, Codable, Sendable {

    /// Transcription failed — the audio is kept for retry.
    case failed
    /// Transcribed after a retry — audio can be reaped.
    case recovered

}

public struct Utterance: Codable, Equatable, Sendable {

    /// Unique id for de-duplication in lists.
    public let id: UUID
    /// The transcript as the engine produced it (whitespace-trimmed).
    public let text: String
    /// Number of whitespace-separated words, for the stats strip and menu.
    public let wordCount: Int
    /// When the dictation completed.
    public let date: Date
    /// Kept-take audio state, when the recording was stored.
    public let audio: UtteranceAudio?
    /// Take length in seconds, when known.
    public let duration: Duration?

    /// Creates an utterance record.
    public init(
        id: UUID = UUID(), text: String, wordCount: Int, date: Date,
        audio: UtteranceAudio? = nil, duration: Duration? = nil
    ) {
        self.id = id
        self.text = text
        self.wordCount = wordCount
        self.date = date
        self.audio = audio
        self.duration = duration
    }

    private enum CodingKeys: String, CodingKey {

        case id, text, wordCount, date, audio, duration

    }

    /// Tolerant decode: old records lack `audio`/`duration`, and
    /// `duration` is stored as seconds (Double).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        wordCount = try container.decode(Int.self, forKey: .wordCount)
        date = try container.decode(Date.self, forKey: .date)
        audio = try container.decodeIfPresent(UtteranceAudio.self, forKey: .audio)
        let seconds = try container.decodeIfPresent(Double.self, forKey: .duration)
        duration = seconds.map { .seconds($0) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(wordCount, forKey: .wordCount)
        try container.encode(date, forKey: .date)
        try container.encodeIfPresent(audio, forKey: .audio)
        if let duration {
            try container.encode(Double(duration.components.seconds), forKey: .duration)
        }
    }

}

/// Wall-clock source for period math and utterance timestamps.
///
/// Distinct from `Clocking` (which measures monotonic intervals): this
/// answers "what day is it" so `StatsStore` can bucket utterances into
/// today/week/month. Tests inject a fixed date.
public protocol StatsClock: Sendable {

    /// The current wall-clock date.
    func now() -> Date

}

/// Production `StatsClock`.
public struct SystemStatsClock: StatsClock {

    /// Creates the wall-clock provider.
    public init() {}
    /// The real current date.
    public func now() -> Date {
        Date()
    }

}

/// Usage counts shown on the History tab's stats strip — three
/// numbers, all words (`docs/ui.md` "History").
public struct StatsSummary: Equatable, Sendable {

    /// Words recorded on the local calendar day containing `now`.
    public var todayWords = 0
    /// Words recorded over the last 7 local days — today plus the
    /// previous 6.
    public var last7DaysWords = 0
    /// Words transcribed since the stats file began.
    public var totalWords = 0

    /// Creates a summary (used by tests and fakes; the store computes these).
    public init(
        todayWords: Int = 0,
        last7DaysWords: Int = 0,
        totalWords: Int = 0
    ) {
        self.todayWords = todayWords
        self.last7DaysWords = last7DaysWords
        self.totalWords = totalWords
    }

}

/// Append-only usage log powering Recent lists and the stats strip.
///
/// Implementations persist to `stats.json` + `history.json` inside the
/// app-support directory;
/// a missing or corrupt file must yield empty stats, never a crash.
public protocol StatsRecording: Sendable {

    /// Last 10 utterances, newest first.
    var recent: [Utterance] { get }

    /// Appends a completed dictation, stamped with the store's clock.
    func record(text: String, wordCount: Int)

    /// Keeps a take whose transcription failed — returns the evicted
    /// audio entries' ids when the insert trimmed past the limit.
    @discardableResult
    func recordFailed(id: UUID, date: Date, duration: Duration) -> [UUID]

    /// Keeps a take that transcribed after a retry.
    @discardableResult
    func recordRecovered(id: UUID, date: Date, duration: Duration) -> [UUID]

    /// Fills a kept entry's text after transcription lands: clears the
    /// audio marker and counts the words like `record` does.
    func complete(id: UUID, text: String, wordCount: Int)

    /// Drops one entry (audio reaped or the user deleted it).
    func remove(id: UUID)

    /// Word counts computed at read time from the per-day totals.
    func summary() -> StatsSummary

    /// Removes every entry from `recent` — totals are untouched
    /// (`docs/flows.md` "Clear history").
    func clearRecent()

    /// Zeroes the period + all-time counts; `recent` is kept
    /// (`docs/flows.md` "Reset stats").
    func resetStats()

}
