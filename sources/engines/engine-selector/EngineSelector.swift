//
//  EngineSelector.swift
//  Engine selector module: Maps catalog models to `TranscriptionEngine` instances.
//

import Foundation

/// Maps catalog models to `TranscriptionEngine` instances. There is
/// exactly one answer — Parakeet v3 (decision 0005); the protocol
/// boundary exists for a v2 remote engine, not for user choice.
///
/// `@MainActor`: selection reads `ModelManaging.activeModel` and is
/// consumed by the main-actor coordinator.
@MainActor
public protocol EngineSelecting: AnyObject {

    /// The engine backing `model`. Engines are cached per model id so
    /// repeated requests share the loaded instance.
    /// - Throws: `TranscriptionError.engineUnavailable` when the factory
    ///   cannot produce an engine.
    func engine(for model: ModelDescriptor) throws -> any TranscriptionEngine

    /// The model the selector transcribes with by default: the store's
    /// active selection, else the catalog default.
    func defaultModel() -> ModelDescriptor

    /// Store-backed readiness for `model` — the shared ready fact every
    /// surface reads (`docs/models.md`): `.downloaded` only when the
    /// install is verified *and* the engine load succeeded.
    func readiness(of model: ModelDescriptor) -> ModelStatus

}

public extension EngineSelecting {

    /// Default for fakes and samples without a store: the engine's own
    /// on-disk status.
    func readiness(of model: ModelDescriptor) -> ModelStatus {
        (try? engine(for: model))?.status ?? .notDownloaded
    }

}
