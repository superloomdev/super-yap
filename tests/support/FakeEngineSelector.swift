//
//  FakeEngineSelector.swift
//  Test support: Recorded-call `EngineSelecting` for consumers (coordinator, UI).
//

import Foundation
@testable import SuperYap

/// Recorded-call `EngineSelecting` for consumers (coordinator, UI).
@MainActor
final class FakeEngineSelector: EngineSelecting {

    /// Every call, in order.
    enum Call: Equatable {

        case engine(String)
        case defaultModel

    }

    private(set) var calls: [Call] = []

    /// Engine returned by `engine(for:)`; when `nil`, `engineError` is
    /// thrown instead.
    var engineResult: (any TranscriptionEngine)?

    /// Error thrown by `engine(for:)` when `engineResult` is `nil`;
    /// defaults to `.engineUnavailable`.
    var engineError: (any Error) = TranscriptionError.engineUnavailable(reason: "no fake engine")

    /// Returned by `defaultModel()`; defaults to the catalog default.
    var defaultResult: ModelDescriptor = ModelCatalog.parakeetV3

    func engine(for model: ModelDescriptor) throws -> any TranscriptionEngine {
        calls.append(.engine(model.id))
        guard let engineResult else {
            throw engineError
        }
        return engineResult
    }

    func defaultModel() -> ModelDescriptor {
        calls.append(.defaultModel)
        return defaultResult
    }

}
