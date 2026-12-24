//
//  EngineSelectorTests.swift
//  Engine selector module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `EngineSelector` tests: one engine, one answer — Parakeet v3
/// (decision 0005). The factory receives the requested model, engines
/// are cached per model id, and `defaultModel` honors the store's
/// active selection.
@MainActor
struct EngineSelectorTests {

    private func makeSelector(
        store: FakeModelStore = FakeModelStore(),
        factoryCalls: Recorder? = nil
    ) -> EngineSelector {
        EngineSelector(store: store) { model in
            factoryCalls?.record(model)
            return FakeEngine(id: model.id, displayName: model.displayName)
        }
    }

    /// Captures the descriptors the factory was asked for.
    final class Recorder: @unchecked Sendable {

        private(set) var models: [ModelDescriptor] = []
        func record(_ model: ModelDescriptor) {
            models.append(model)
        }

    }

    @Test("the factory receives the requested model")
    func factoryReceivesModel() throws {
        let recorder = Recorder()
        let selector = makeSelector(factoryCalls: recorder)
        let engine = try selector.engine(for: ModelCatalog.parakeetV3)
        #expect(recorder.models == [ModelCatalog.parakeetV3])
        #expect(engine.id == "parakeet-v3")
    }

    @Test("repeated requests return the same engine instance")
    func enginesAreCached() throws {
        let selector = makeSelector()
        let first = try selector.engine(for: ModelCatalog.parakeetV3)
        let second = try selector.engine(for: ModelCatalog.parakeetV3)
        #expect(first.id == second.id)
    }

    @Test("defaultModel returns the store's active model")
    func defaultIsActiveModel() {
        let store = FakeModelStore()
        store.activeModel = ModelCatalog.parakeetV3
        #expect(makeSelector(store: store).defaultModel() == ModelCatalog.parakeetV3)
    }

    @Test("defaultModel falls back to the catalog default")
    func defaultFallsBack() {
        #expect(makeSelector().defaultModel() == ModelCatalog.parakeetV3)
    }

    @Test("the default factory builds the real ParakeetEngine")
    func defaultFactoryBuildsParakeet() throws {
        let selector = EngineSelector(store: FakeModelStore())
        let engine = try selector.engine(for: ModelCatalog.parakeetV3)
        #expect(engine is ParakeetEngine)
        #expect(engine.id == "parakeet-v3")
        #expect(engine.displayName == "Parakeet v3")
    }

}
