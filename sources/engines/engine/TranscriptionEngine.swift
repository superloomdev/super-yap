//
//  TranscriptionEngine.swift
//  Engine module: What an engine hands back for one utterance (SPEC §4).
//

import Foundation

/// What an engine hands back for one utterance (SPEC §4).
///
/// `init(text:)` owns the only post-processing v1 allows: a single
/// leading/trailing whitespace trim. Engines must return raw model output
/// so trimming lives in exactly one place (DRY), and `wordCount` is
/// derived from the trimmed text as whitespace-separated tokens.
public struct Transcript: Equatable, Sendable {

    /// The transcribed text, trimmed of leading/trailing whitespace.
    public let text: String
    /// Word count of `text` — whitespace-separated tokens containing
    /// at least one letter or digit, so a stray "—" or "." never counts.
    public let wordCount: Int

    /// Creates a transcript from raw engine output, applying the trim.
    public init(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.text = trimmed
        wordCount = trimmed.split(whereSeparator: { $0.isWhitespace })
            .count { token in
                token.contains { $0.isLetter || $0.isNumber }
            }
    }

}

/// Errors thrown by `TranscriptionEngine` implementations.
public enum TranscriptionError: Error, Equatable, Sendable {

    /// `transcribe`/`prepare` was called before `prepare` completed
    /// successfully.
    case notPrepared
    /// The engine cannot run on this machine or build (missing
    /// dependency, engine not yet shipped). The `reason` is
    /// user-presentable.
    case engineUnavailable(reason: String)
    /// The inference call itself failed mid-transcription. The
    /// associated value describes the underlying failure
    /// (`String(describing:)` of the thrown error).
    case transcriptionFailed(reason: String)

}

/// One speech-to-text engine (SPEC §4, `docs/architecture.md` "Engine
/// boundary").
///
/// Conformers: `engine-parakeet` (FluidAudio) is the only engine in v1
/// (decision 0005); tests use `FakeEngine`. A network engine (v2)
/// conforms to the same protocol without touching the pipeline.
///
/// `prepare` is expected to be idempotent: a second call while loading
/// returns the in-flight task (`docs/architecture.md` concurrency model).
public protocol TranscriptionEngine: Sendable {

    /// Stable engine id, matching the catalog model id — `"parakeet-v3"`.
    var id: String { get }
    /// Human-readable engine name for UI and diagnostics.
    var displayName: String { get }
    /// Download/health state of the backing model (from `models/catalog`).
    var status: ModelStatus { get }
    /// True once `prepare` has loaded the model into memory — About's
    /// "while the model is loaded" qualifier (`docs/ui.md` "This Mac").
    var isLoaded: Bool { get async }
    /// Loads the model into memory, reporting 0…1 progress where the
    /// engine can measure it.
    /// - Throws: `TranscriptionError` when the model is missing or
    ///   unloadable.
    func prepare(progress: @Sendable (Double) -> Void) async throws(TranscriptionError)
    /// Transcribes one utterance of 16 kHz mono `Float32` samples.
    /// - Throws: `TranscriptionError.notPrepared` when called before
    ///   `prepare` finished.
    func transcribe(_ samples: [Float]) async throws(TranscriptionError) -> Transcript

    /// Builds a live-preview session for the next dictation — `nil`
    /// when the engine has no streaming path.
    func makePreview() async -> (any EnginePreviewing)?

}

public extension TranscriptionEngine {

    /// Default: no streaming path — `nil` preview, tail keeps drawing.
    func makePreview() async -> (any EnginePreviewing)? {
        nil
    }

}

/// One live-preview snapshot — the confirmed tail plus the volatile
/// head of the in-flight transcript (`docs/ui.md` "Live transcript
/// preview"). `committed` only grows inside a session.
public struct PreviewUpdate: Equatable, Sendable {

    /// Confirmed words so far — stable, never shrinks.
    public let committed: String
    /// Latest volatile words at the head — may revise freely.
    public let interim: String

    /// Creates an update.
    public init(committed: String, interim: String) {
        self.committed = committed
        self.interim = interim
    }

}

/// A live-preview session for one dictation — feed captured samples,
/// read partial text. Engines without a streaming path return `nil`
/// from `makePreview()` and the tail keeps drawing instead
/// (`docs/architecture.md`).
public protocol EnginePreviewing: Sendable {

    /// Live snapshots while the session runs — ends when the session
    /// is released.
    var updates: AsyncStream<PreviewUpdate> { get }

    /// Feeds one captured chunk of samples (16 kHz mono float32) into
    /// the stream.
    func feed(_ samples: [Float]) async

    /// The take is done — cancel any in-flight decode and close the
    /// stream. The pasted text comes from `transcribe`, not this.
    func end() async

}

public extension EnginePreviewing {

    /// Default: nothing to close.
    func end() async {}

}
