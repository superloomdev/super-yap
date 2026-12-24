//
//  FakeEngine.swift
//  Test support: Recorded-call `TranscriptionEngine` with queued results and errors.
//

import Foundation
@testable import SuperYap

/// Recorded-call `TranscriptionEngine`: queued transcript results/errors,
/// recorded `prepare`/`transcribe` calls, and a settable `status` — what
/// coordinator and selector tests drive.
///
/// `@unchecked Sendable` + `NSLock`: engines are called off the main
/// actor by design (long-running transcription), so the fake guards its
/// mutable state.
final class FakeEngine: TranscriptionEngine, @unchecked Sendable {

    /// Every call, in order. `transcribe` records the sample buffer so
    /// tests can assert the exact audio handed to the engine.
    enum Call: Equatable {

        case prepare
        case transcribe([Float])

    }

    /// The engine id reported to callers (e.g. `"parakeet-v3"`).
    let id: String
    /// The display name reported to callers.
    var displayName: String

    private let lock = NSLock()
    private var _calls: [Call] = []
    /// Every call, in order.
    var calls: [Call] {
        lock.withLock { _calls }
    }

    /// Download/health state reported by `status`. Settable.
    var status: ModelStatus = .downloaded

    /// Loaded-in-memory state reported by `isLoaded`. Settable.
    var isLoaded = false

    /// Progress values `prepare` emits, in order, before returning.
    var prepareProgress: [Double] = []

    /// Error `prepare` throws when set (after emitting progress).
    var prepareError: TranscriptionError?

    /// Errors/results returned by `transcribe`, consumed in order; when
    /// the queue empties, `defaultResult` is used.
    var queuedResults: [Result<Transcript, TranscriptionError>] = []

    /// Fallback `transcribe` result once `queuedResults` is drained.
    var defaultResult: Result<Transcript, TranscriptionError> = .success(Transcript(text: ""))

    /// Optional suspension point ahead of `transcribe` returning —
    /// tests holding a dictation "in flight" gate it here.
    var transcribeBlocker: (() async -> Void)?

    /// Creates a fake engine with the given identity.
    init(id: String = "fake-engine", displayName: String = "Fake Engine") {
        self.id = id
        self.displayName = displayName
    }

    func prepare(progress: @Sendable (Double) -> Void) async throws(TranscriptionError) {
        let (steps, error) = lock.withLock {
            _calls.append(.prepare)
            return (prepareProgress, prepareError)
        }
        for step in steps {
            progress(step)
        }
        if let error {
            throw error
        }
    }

    /// Inject a session to make the engine look streaming-capable.
    var preview: FakePreview?

    func makePreview() async -> (any EnginePreviewing)? {
        preview
    }

    func transcribe(_ samples: [Float]) async throws(TranscriptionError) -> Transcript {
        let result: Result<Transcript, TranscriptionError> = lock.withLock {
            _calls.append(.transcribe(samples))
            if !queuedResults.isEmpty {
                return queuedResults.removeFirst()
            }
            return defaultResult
        }
        await transcribeBlocker?()
        return try result.get()
    }

}

/// Lock-protected progress sink for tests — `progress` callbacks are
/// `@Sendable` and may run off the calling actor, so a plain `var`
/// cannot capture them.
final class ProgressRecorder: @unchecked Sendable {

    private let lock = NSLock()
    private var _values: [Double] = []

    /// Every progress value recorded, in order.
    var values: [Double] {
        lock.withLock { _values }
    }

    /// Records one progress report.
    func record(_ value: Double) {
        lock.withLock { _values.append(value) }
    }

}

/// A controllable preview session — tests yield updates by hand and
/// inspect the coordinator's committed/interim props.
final class FakePreview: EnginePreviewing, @unchecked Sendable {

    private(set) var updates: AsyncStream<PreviewUpdate>
    private let continuation: AsyncStream<PreviewUpdate>.Continuation
    private(set) var fedSamples: [Float] = []

    init() {
        let (stream, continuation) = AsyncStream<PreviewUpdate>.makeStream()
        updates = stream
        self.continuation = continuation
    }

    func feed(_ samples: [Float]) async {
        fedSamples.append(contentsOf: samples)
    }

    /// Pushes one update to subscribers.
    func yield(_ update: PreviewUpdate) {
        continuation.yield(update)
    }

}
