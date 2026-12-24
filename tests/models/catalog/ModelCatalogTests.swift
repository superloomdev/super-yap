//
//  ModelCatalogTests.swift
//  Catalog module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ModelCatalog` integrity — the single-model rules from
/// `docs/models.md` + decision 0005 are asserted as invariants so a
/// future edit to the table cannot silently break them.
struct ModelCatalogTests {

    @Test("the catalog lists exactly Parakeet v3")
    func singleEntry() {
        #expect(ModelCatalog.all.map(\.id) == ["parakeet-v3"])
        #expect(ModelCatalog.all.allSatisfy { $0.engine == .parakeet })
    }

    @Test("Parakeet v3 is the default model")
    func defaultModel() {
        #expect(ModelCatalog.defaultModel == ModelCatalog.parakeetV3)
        #expect(ModelCatalog.parakeetV3.isDefault)
    }

    @Test("all model ids are unique")
    func idsUnique() {
        let ids = ModelCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("Parakeet v3 names the 25 auto-detected languages")
    func languages() {
        let languages = ModelCatalog.parakeetV3.languages
        #expect(languages.count == 25)
        #expect(languages.first == "English")
    }

    @Test("a descriptor round-trips through JSON for the manifest")
    func descriptorCodable() throws {
        let data = try JSONEncoder().encode(ModelCatalog.parakeetV3)
        let decoded = try JSONDecoder().decode(ModelDescriptor.self, from: data)
        #expect(decoded == ModelCatalog.parakeetV3)
    }

    @Test("unknown ids return nil rather than crashing")
    func unknownID() {
        #expect(ModelCatalog.descriptor(id: "nope") == nil)
    }

}
