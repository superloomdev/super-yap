//
//  EngineSelectorService.swift
//  Engine selector module: `EngineSelecting` over the catalog and an injected engine factory.
//

import Foundation

/// `EngineSelecting` over the catalog and an injected engine factory.
///
/// The `factory` closure is the seam where the real engine plugs in:
/// the default builds `ParakeetEngine`; tests inject their own to record
/// calls or substitute fakes.
@MainActor
public final class EngineSelector: EngineSelecting {

    /// Builds the engine instance for a catalog model. `@MainActor`
    /// because the real engine resolves its model path through
    /// `ModelManaging`, which is main-actor.
    public typealias Factory = @MainActor @Sendable (ModelDescriptor) throws -> any TranscriptionEngine

    private let store: any ModelManaging
    private let factory: Factory
    private var cache: [String: any TranscriptionEngine] = [:]

    /// Creates the selector.
    /// - Parameters:
    ///   - store: model manager supplying the active selection.
    ///   - factory: engine builder; defaults to the real `ParakeetEngine`.
    public init(
        store: any ModelManaging,
        factory: Factory? = nil
    ) {
        self.store = store
        self.factory = factory ?? { _ in ParakeetEngine(store: store) }
    }

    /// The engine backing `model`, cached per model id.
    public func engine(for model: ModelDescriptor) throws -> any TranscriptionEngine {
        if let cached = cache[model.id] {
            return cached
        }
        let engine = try factory(model)
        cache[model.id] = engine
        return engine
    }

    /// The store's active model, else the catalog default.
    public func defaultModel() -> ModelDescriptor {
        store.activeModel ?? ModelCatalog.defaultModel
    }

    /// The store's readiness — the single source of "ready to dictate":
    /// verified on disk *and* prepared, never merely present.
    public func readiness(of model: ModelDescriptor) -> ModelStatus {
        store.status(of: model)
    }

    /// Drops the cached engine for `model` — called by the store's
    /// preparation hook on removal, replacement, or a scan that turned
    /// a ready install missing/corrupt.
    func invalidate(_ model: ModelDescriptor) {
        cache[model.id] = nil
    }

}
