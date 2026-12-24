//
//  HistoryViewModel.swift
//  Main window module: Manages transcript and recording history.
//

import Foundation
import Observation

/// Copies one stored utterance back to the pasteboard — shared by
/// Home's Recent rows and the History tab so the copy path lives in
/// exactly one place.
@MainActor
struct RecentCopying {

    /// The utterance store rows come from.
    let stats: any StatsRecording
    /// The pasteboard writes go to.
    let clipboard: any PasteboardAccessing

    /// Writes the utterance's text to the pasteboard; unknown ids no-op.
    func copy(id: UUID) {
        guard let utterance = stats.recent.first(where: { $0.id == id }) else { return }
        clipboard.write(text: utterance.text)
    }

}

/// All decision logic for the History tab (`docs/ui.md` "History"):
/// every stored utterance (the store keeps 10), newest first, each with
/// a Copy action. A thin shell over `stats` + `clipboard`.
@MainActor
@Observable
public final class HistoryViewModel {

    private let feed: StatsFeed
    /// Drives the 1.2 s "Copied" flash — never `Task.sleep`.
    private let clock: any Clocking
    private let stats: any StatsRecording
    private let recordings: any RecordingStoring
    private let dictation: any DictationCoordinating
    private let revealer: any FileRevealing

    /// Creates the view model over the shared stats feed.
    public init(
        feed: StatsFeed, clock: any Clocking,
        stats: any StatsRecording,
        recordings: any RecordingStoring,
        dictation: any DictationCoordinating,
        revealer: any FileRevealing
    ) {
        self.feed = feed
        self.clock = clock
        self.stats = stats
        self.recordings = recordings
        self.dictation = dictation
        self.revealer = revealer
    }

    /// The row whose copy flash is showing (`docs/ui.md` "History").
    public private(set) var copiedID: UUID?
    /// The audio row currently transcribing.
    public private(set) var transcribingID: UUID?
    /// The audio row whose retry just landed ("Transcribed" flash).
    public private(set) var transcribedID: UUID?
    /// Audio rows whose retry failed ("Transcribe failed" caption).
    public private(set) var failedIDs: Set<UUID> = []

    /// Retries a kept take — `transcribeKept` fills the History row.
    public func transcribe(id: UUID) {
        transcribingID = id
        Task { [self] in
            let ok = await dictation.transcribeKept(id: id)
            transcribingID = nil
            if ok {
                transcribedID = id
                failedIDs.remove(id)
            } else {
                failedIDs.insert(id)
            }
            feed.refresh()
        }
    }

    /// Reveals the take's WAV in Finder.
    public func showInFinder(id: UUID) {
        guard let url = recordings.fileURL(id: id) else { return }
        revealer.reveal(url: url)
    }

    /// Deletes the take — the file and its History row.
    public func delete(id: UUID) {
        try? recordings.delete(id: id)
        stats.remove(id: id)
        feed.refresh()
    }

    /// The stats block Home shows too (`StatsSection`).
    public var statsSummary: StatsSummary {
        feed.summary
    }

    /// Every stored utterance, newest first.
    public var utterances: [Utterance] {
        feed.recent
    }

    /// True for the empty state ("Nothing dictated yet.").
    public var isEmpty: Bool {
        utterances.isEmpty
    }

    /// Copies one row's transcript — the feed's single copy path — and
    /// flashes "Copied" on that row for 1.2 s (`docs/flows.md`).
    public func copy(id: UUID) {
        feed.copy(id: id)
        copiedID = id
        Task { [clock] in
            try? await clock.sleep(for: .milliseconds(1200))
            if copiedID == id {
                copiedID = nil
            }
        }
    }

    /// "Clear History" — empties Recent; totals are kept
    /// (`docs/flows.md`).
    public func clearHistory() {
        feed.clearRecent()
    }

    /// "Reset" on the Stats header — zeroes the counts, keeps history.
    public func resetStats() {
        feed.resetStats()
    }

}
