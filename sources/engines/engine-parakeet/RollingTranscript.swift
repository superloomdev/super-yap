//
//  RollingTranscript.swift
//  Engine-parakeet module: Time-anchored commit ledger for the live preview.
//

/// The live transcript's commit ledger (`docs/ui.md` "Live transcript
/// preview", `docs/ui.md`). Every word arrives
/// anchored to absolute audio time; a word commits only once three
/// consecutive hypotheses place the same normalized word at the same
/// start time and it ends outside the tail margin.
///
/// Invariant: `committed` only grows, and `interim` never contains a
/// word ending at or before `committedEnd`. Re-punctuated or re-cased
/// earlier words are filtered by time, never compared as strings, so
/// the commit can never freeze or echo finalized words in gray.
struct RollingTranscript: Equatable, Sendable {

    /// One recognized word on the absolute take timeline.
    struct Word: Equatable, Sendable {

        /// The recognized text.
        let text: String
        /// Absolute start, 16 kHz sample index.
        let start: Int
        /// Absolute end, 16 kHz sample index.
        let end: Int

    }

    /// An absolute 16 kHz sample range to re-decode.
    struct Window: Equatable, Sendable {

        /// Absolute start, 16 kHz sample index.
        let start: Int
        /// Absolute end, 16 kHz sample index.
        let end: Int

    }

    // MARK: - Constants

    /// Decode cadence — one window per 0.5 s of new audio.
    static let step = 8000
    /// Decodes start at 1 s of audio.
    static let firstDecode = 16000
    /// Window cap — 14 s, under Parakeet's 15 s single pass.
    static let maxWindow = 224_000
    /// Re-decode reaches 4 s back behind the committed frontier.
    static let leftContext = 64000
    /// Words ending within 1 s of the window edge never commit live —
    /// the take may have cut them mid-syllable.
    static let tailMargin = 16000
    /// Start-time match tolerance across hypotheses — 0.16 s.
    static let tolerance = 2560

    // MARK: - State

    /// Confirmed words — only grows.
    private(set) var committed = ""
    /// Volatile words past the committed frontier.
    private(set) var interim = ""
    /// Absolute sample index the committed text owns up to.
    private(set) var committedEnd = 0
    /// Normalized key of the last committed word — boundary-duplicate
    /// detection for a re-decode that straddles `committedEnd`.
    private var lastCommittedKey: String?
    /// The last two hypotheses' relevant words — agreement needs the
    /// current hypothesis plus both priors.
    private var history: [[Word]] = []
    /// Uncommitted words of the latest hypothesis — `interim` renders
    /// them; force-commit drains the ones leaving the window.
    private var latest: [Word] = []
    /// `end` of the most recently planned window — the cadence gate.
    private var lastDecodedEnd = 0

    // MARK: - Public API

    /// The next decode window, or `nil` before 1 s of audio and
    /// between 0.5 s steps. Force-commits `latest` words that would
    /// fall inside the left context of the window they are about to
    /// leave — they can never earn more agreement out there.
    mutating func nextWindow(end: Int) -> Window? {
        guard end >= Self.firstDecode, end - lastDecodedEnd >= Self.step
        else { return nil }

        // Force-commit the words the sliding window is abandoning.
        if end - Self.maxWindow > committedEnd - Self.leftContext {
            let cutoff = end - Self.maxWindow + Self.leftContext
            var split = 0
            while split < latest.count, latest[split].end <= cutoff {
                split += 1
            }
            if split > 0 {
                let nextStart = split < latest.count ? latest[split].start : nil
                commit(Array(latest.prefix(split)), nextStart: nextStart)
                latest.removeFirst(split)
                interim = latest.map(\.text).joined(separator: " ")
            }
        }

        let start = max(0, committedEnd - Self.leftContext, end - Self.maxWindow)
        lastDecodedEnd = end
        return Window(start: start, end: end)
    }

    /// One hypothesis — the words the decode of `window` produced,
    /// anchored to absolute sample indices.
    mutating func apply(_ words: [Word], window: Window) {
        // Keep only words past the committed frontier, then drop a
        // boundary duplicate of the last committed word.
        var relevant = words.filter { ($0.start + $0.end) / 2 > committedEnd }
        if let first = relevant.first, isBoundaryDuplicate(first) {
            relevant.removeFirst()
        }

        // The agreement prefix: each word ends outside the tail
        // margin and both prior hypotheses hold the same normalized
        // word at the same start time.
        var agreement = 0
        if history.count == 2 {
            for word in relevant {
                guard word.end <= window.end - Self.tailMargin else { break }
                let key = Self.key(for: word.text)
                guard history.allSatisfy({ hypothesis in
                    hypothesis.contains {
                        Self.key(for: $0.text) == key
                            && abs($0.start - word.start) <= Self.tolerance
                    }
                }) else { break }
                agreement += 1
            }
        }

        // Commit the agreed prefix; the frontier lands halfway to the
        // next word so a straddling re-decode can't reopen it.
        if agreement > 0 {
            let nextStart = agreement < relevant.count ? relevant[agreement].start : nil
            commit(Array(relevant.prefix(agreement)), nextStart: nextStart)
        }

        // The hypothesis joins the agreement window; the uncommitted
        // remainder is the new interim.
        history.append(relevant)
        if history.count > 2 {
            history.removeFirst()
        }
        latest = Array(relevant.dropFirst(agreement))
        interim = latest.map(\.text).joined(separator: " ")
    }

    /// The oldest sample index the transcript still re-decodes —
    /// audio before it is safe to drop.
    func retainedStart(end: Int) -> Int {
        max(0, committedEnd - Self.leftContext, end - Self.maxWindow)
    }

    // MARK: - Private helpers

    /// `true` when `word` is the last committed word re-decoded
    /// straddling the frontier — same normalized key, start inside
    /// the match tolerance.
    private func isBoundaryDuplicate(_ word: Word) -> Bool {
        word.start < committedEnd + Self.tolerance
            && Self.key(for: word.text) == lastCommittedKey
    }

    /// Appends `prefix` to `committed` and moves the frontier halfway
    /// toward `nextStart` (the following relevant word's start).
    private mutating func commit(_ prefix: [Word], nextStart: Int?) {
        guard let last = prefix.last else { return }
        for word in prefix {
            committed += committed.isEmpty ? word.text : " " + word.text
        }
        committedEnd = last.end + max(0, (nextStart ?? last.end) - last.end) / 2
        lastCommittedKey = Self.key(for: last.text)
    }

    /// Lowercased text with everything but letters and digits
    /// stripped — punctuation and casing never gate agreement.
    private static func key(for text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

}
