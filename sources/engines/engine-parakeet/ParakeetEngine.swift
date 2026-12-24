//
//  ParakeetEngine.swift
//  Engine Parakeet module: Resolves the directory FluidAudio's `AsrModels` calls take.
//

import FluidAudio
import Foundation

/// Resolves the directory FluidAudio's `AsrModels` calls take.
///
/// `AsrModels.download(to:)`/`load(from:)`/`modelsExist(at:)` all resolve
/// the real repo path as `directory/../<repo folderName>` — they treat
/// the argument as a *child* of the directory holding the repo. Passing
/// the store's `models/parakeet/` directly would therefore leak the
/// `parakeet-tdt-0.6b-v3/` repo beside `parakeet/` instead of inside it
/// (docs/models.md layout). Appending the repo folder name keeps every
/// artifact under `models/parakeet/`.
func parakeetRepositoryDirectory(for modelDirectory: URL) -> URL {
    modelDirectory.appendingPathComponent(Repo.parakeetV3.folderName, isDirectory: true)
}

/// FluidAudio's own completeness check for the v3 int8 bundle under a
/// `models/parakeet/` directory.
func parakeetModelInstalled(at modelDirectory: URL) -> Bool {
    AsrModels.modelsExist(
        at: parakeetRepositoryDirectory(for: modelDirectory),
        version: .v3,
        encoderPrecision: .int8
    )
}

/// FluidAudio Parakeet v3 — the only engine (SPEC §4, decision 0005).
///
/// The actor *is* the serialization strategy (`docs/architecture.md`
/// concurrency model): `prepare` dedups behind `isPreparing` +
/// `prepareWaiters` so a second call shares the in-flight outcome, and
/// `transcribe` runs one utterance at a time.
public actor ParakeetEngine: TranscriptionEngine {

    /// `ModelCatalog.parakeetV3.id`. `nonisolated let` —
    /// `TranscriptionEngine`'s `get` requirement is nonisolated, and
    /// explicit beats relying on implicit `let` nonisolation.
    public nonisolated let id: String
    /// `ModelCatalog.parakeetV3.displayName` — see `id`.
    public nonisolated let displayName: String

    /// The store-managed `models/parakeet/` install directory.
    /// `nonisolated` — immutable, read by `status` off the actor.
    nonisolated let modelDirectory: URL
    /// The `…/parakeet/<repo folderName>` path handed to `AsrModels`
    /// calls — see `parakeetRepositoryDirectory(for:)`. `nonisolated`
    /// — immutable, read by `status` off the actor.
    nonisolated let repositoryDirectory: URL

    /// The loaded ASR manager; `nil` until `prepare` succeeds.
    private var manager: AsrManager?

    /// The loaded model set — kept so live-preview sessions share the
    /// weights instead of reloading.
    private var models: AsrModels?

    /// True once `prepare` has an `AsrManager` in memory — About's
    /// "while the model is loaded" qualifier.
    public var isLoaded: Bool {
        manager != nil
    }

    /// `true` while the first `prepare` runs — concurrent callers
    /// wait on `prepareWaiters` instead of starting a second
    /// download/load.
    private var isPreparing = false
    /// Continuations of `prepare` calls that arrived mid-flight;
    /// resumed with the shared outcome when the first finishes —
    /// the same dedup semantics as awaiting an in-flight `Task`,
    /// which can't be used here because `progress` is non-escaping
    /// per `TranscriptionEngine`.
    private var prepareWaiters: [CheckedContinuation<Void, TranscriptionError>] = []

    /// Creates the engine over an explicit `models/parakeet/` directory.
    public init(modelDirectory: URL) {
        id = ModelCatalog.parakeetV3.id
        displayName = ModelCatalog.parakeetV3.displayName
        self.modelDirectory = modelDirectory
        repositoryDirectory = parakeetRepositoryDirectory(for: modelDirectory)
    }

    /// Creates the engine, resolving the install directory through the
    /// injected store. `ModelManaging` is `@MainActor`, so this
    /// convenience init is too (the selector that calls it is
    /// `@MainActor` as well).
    @MainActor
    public init(store: any ModelManaging) {
        self.init(modelDirectory: store.fileURL(for: ModelCatalog.parakeetV3))
    }

    /// `.downloaded` when the v3 bundle exists on disk, else
    /// `.notDownloaded`. `nonisolated` because the `TranscriptionEngine`
    /// requirement is a synchronous `get` and everything it reads is
    /// immutable state plus FluidAudio's pure existence check.
    public nonisolated var status: ModelStatus {
        parakeetModelInstalled(at: modelDirectory) ? .downloaded : .notDownloaded
    }

    /// Loads the already-installed v3 models into an `AsrManager` —
    /// strictly local (`AsrModels.loadLocal` never reaches the
    /// network); the install itself is the store's job. A second call
    /// while a prepare is in-flight suspends until it finishes and
    /// shares its outcome; after a failure the next call retries.
    /// `progress(1)` reports the one measurable milestone — the load
    /// is synchronous and indivisible.
    /// - Throws: a generic `.engineUnavailable` on load failure —
    ///   paths and SDK internals never reach app notices.
    public func prepare(progress: @Sendable (Double) -> Void) async throws(TranscriptionError) {
        if manager != nil {
            return
        }
        if isPreparing {
            // Await the in-flight prepare's shared outcome: its
            // error propagates here exactly like awaiting a failed
            // task would; success leaves `manager` set. This
            // caller's `progress` never fires — same semantics as
            // `ModelStore.download`'s dedup.
            try await withCheckedThrowingContinuation { continuation in
                prepareWaiters.append(continuation)
            }
            return
        }
        isPreparing = true
        do {
            // The synchronous Core ML load runs on this actor — off
            // the main actor, serialized with `transcribe`.
            let models = try AsrModels.loadLocal(
                from: repositoryDirectory,
                version: .v3,
                encoderPrecision: .int8
            )
            self.models = models
            manager = AsrManager(models: models)
            isPreparing = false
            progress(1)
            let waiters = prepareWaiters
            prepareWaiters = []
            for waiter in waiters {
                waiter.resume()
            }
        } catch {
            isPreparing = false
            let waiters = prepareWaiters
            prepareWaiters = []
            let mapped = error as? TranscriptionError
                ?? .engineUnavailable(reason: "model load failed")
            for waiter in waiters {
                waiter.resume(throwing: mapped)
            }
            throw mapped
        }
    }

    /// Transcribes one utterance with a fresh `TdtDecoderState` —
    /// decoder state never leaks across utterances — and `language:
    /// nil` (auto-detect; the model has no language input, so the app
    /// has no language setting, decision 0005 §4).
    /// - Throws: `.notPrepared` before `prepare` completes.
    public func transcribe(_ samples: [Float]) async throws(TranscriptionError) -> Transcript {
        guard let manager else {
            throw TranscriptionError.notPrepared
        }
        var decoderState = TdtDecoderState.make()
        do {
            let result = try await manager.transcribe(samples, decoderState: &decoderState)
            return Transcript(text: result.text)
        } catch {
            throw TranscriptionError.transcriptionFailed(reason: String(describing: error))
        }
    }

    /// A fresh decode-ahead preview over the shared model set — `nil`
    /// before `prepare` (the tail keeps drawing either way).
    public func makePreview() async -> (any EnginePreviewing)? {
        guard let models else { return nil }
        return ParakeetPreview(models: models)
    }

}
