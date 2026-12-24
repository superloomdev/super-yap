//
//  StatsFeed.swift
//  Main window module: The one observable owner of the stats surface — the lock-based.
//

import AppKit
import Foundation

/// The one observable owner of the stats surface — the lock-based
/// `StatsStore` is not `@Observable`, so Home, History, and the menu
/// bar read through this feed instead. It refreshes when a dictation
/// records an utterance and whenever a window activates
/// (`docs/architecture.md` module rules).
@MainActor @Observable
public final class StatsFeed {

    private let stats: any StatsRecording
    private let clipboard: any PasteboardAccessing
    private let dictation: any DictationCoordinating

    /// Period + all-time counts — refreshed after every mutation.
    public private(set) var summary = StatsSummary()
    /// Last 10 utterances, newest first.
    public private(set) var recent: [Utterance] = []

    private var observing = false
    private var activationToken: NSObjectProtocol?

    /// Creates the feed and starts observing dictation results +
    /// window activation.
    public init(
        stats: any StatsRecording,
        clipboard: any PasteboardAccessing,
        dictation: any DictationCoordinating
    ) {
        self.stats = stats
        self.clipboard = clipboard
        self.dictation = dictation
        refresh()
        observe()
    }

    /// Re-reads the store into the observable snapshot.
    public func refresh() {
        summary = stats.summary()
        recent = stats.recent
    }

    /// "Clear History" — empties Recent; totals stay (`docs/flows.md`).
    public func clearRecent() {
        stats.clearRecent()
        refresh()
    }

    /// "Reset Stats" — zeroes the counts; history stays.
    public func resetStats() {
        stats.resetStats()
        refresh()
    }

    /// Copies one utterance's transcript — the single copy path.
    public func copy(id: UUID) {
        guard let utterance = recent.first(where: { $0.id == id }) else { return }
        clipboard.write(text: utterance.text)
    }

    // MARK: - refresh triggers

    private func observe() {
        guard observing == false else { return }
        observing = true
        track()
        activationToken = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    /// `withObservationTracking` chain — a result state means the
    /// coordinator just recorded an utterance.
    private func track() {
        withObservationTracking {
            _ = dictation.state
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                switch self.dictation.state {
                case .pasted, .copied, .noPermission, .secureInput:
                    self.refresh()
                default:
                    break
                }
                self.track()
            }
        }
    }

}
