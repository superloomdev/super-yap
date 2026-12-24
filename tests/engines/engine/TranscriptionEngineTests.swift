//
//  TranscriptionEngineTests.swift
//  Engine module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `Transcript` trim/word-count rules (SPEC §4 — the single place
/// post-processing lives) plus `FakeEngine` mechanics used by later
/// coordinator/selector suites.
struct TranscriptionEngineTests {

    // MARK: - Transcript

    @Test("init trims leading and trailing whitespace once")
    func trimsWhitespace() {
        let transcript = Transcript(text: "  hello world  ")
        #expect(transcript.text == "hello world")
    }

    @Test("init trims leading and trailing newlines")
    func trimsNewlines() {
        let transcript = Transcript(text: "\n\nhello\n")
        #expect(transcript.text == "hello")
    }

    @Test("wordCount counts whitespace-separated tokens")
    func wordCountTokens() {
        #expect(Transcript(text: "hello world").wordCount == 2)
        #expect(Transcript(text: "one two three four").wordCount == 4)
    }

    @Test("wordCount collapses runs of interior whitespace")
    func wordCountCollapsesRuns() {
        #expect(Transcript(text: "a   b\tc\nd").wordCount == 4)
    }

    @Test("whitespace-only text yields empty text and zero words")
    func whitespaceOnly() {
        let transcript = Transcript(text: "   \n\t ")
        #expect(transcript.text == "")
        #expect(transcript.wordCount == 0)
    }

    @Test("wordCount ignores tokens without a letter or digit")
    func wordCountSkipsPunctuationOnlyTokens() {
        #expect(Transcript(text: "hello — world").wordCount == 2)
        #expect(Transcript(text: "yes . no").wordCount == 2)
        #expect(Transcript(text: "— —").wordCount == 0)
        #expect(Transcript(text: "e.g. works 123").wordCount == 3)
    }

    @Test("wordCount is computed from the trimmed text")
    func wordCountUsesTrimmedText() {
        #expect(Transcript(text: "  padded  ").wordCount == 1)
    }

    // MARK: - FakeEngine mechanics

    @Test("prepare records the call and emits configured progress")
    func prepareRecordsAndEmits() async throws {
        let engine = FakeEngine(id: "parakeet-v3")
        engine.prepareProgress = [0.5, 1]
        let emitted = ProgressRecorder()
        try await engine.prepare { emitted.record($0) }
        #expect(engine.calls == [.prepare])
        #expect(emitted.values == [0.5, 1])
    }

    @Test("prepare throws a configured error")
    func prepareThrows() async {
        let engine = FakeEngine()
        engine.prepareError = TranscriptionError.engineUnavailable(reason: "gone")
        await #expect(throws: TranscriptionError.self) {
            try await engine.prepare { _ in }
        }
    }

    @Test("transcribe returns queued results in order then falls back")
    func transcribeQueueOrder() async throws {
        let engine = FakeEngine()
        engine.queuedResults = [.success(Transcript(text: "first"))]
        engine.defaultResult = .success(Transcript(text: "rest"))
        let first = try await engine.transcribe([0.1])
        let second = try await engine.transcribe([0.2])
        #expect(first.text == "first")
        #expect(second.text == "rest")
        #expect(engine.calls == [.transcribe([0.1]), .transcribe([0.2])])
    }

    @Test("transcribe throws a queued error")
    func transcribeThrows() async {
        let engine = FakeEngine()
        engine.queuedResults = [.failure(TranscriptionError.notPrepared)]
        await #expect(throws: TranscriptionError.self) {
            _ = try await engine.transcribe([0.0])
        }
    }

    @Test("status is settable")
    func statusSettable() {
        let engine = FakeEngine()
        engine.status = .downloading(progress: 0.4)
        #expect(engine.status == .downloading(progress: 0.4))
    }

}
