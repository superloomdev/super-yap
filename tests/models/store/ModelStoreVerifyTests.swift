//
//  ModelStoreVerifyTests.swift
//  Store module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ModelStore` health and lifecycle — verify/corruption, repair,
/// re-download, delete + active fallback, manifest persistence, path
/// routing, and selection. Helpers live in `ModelStoreFixtures`.
@MainActor
struct ModelStoreVerifyTests {

    // MARK: - Verify / corruption

    @Test("a size mismatch after download reports corrupted")
    func sizeMismatchCorrupts() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelStoreFixtures.engineModel(sizeBytes: 999_999_999)

        await #expect(throws: ModelStoreError.verificationFailed) {
            try await store.download(model)
        }
        #expect(store.status(of: model) == .corrupted(reason: "size mismatch (expected 999999999 bytes)"))
    }

    @Test("verify returns corrupted when the recorded size is wrong")
    func verifySizeMismatch() throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let root = rig.root
        let model = ModelStoreFixtures.engineModel(sizeBytes: 999_999_999)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("parakeet", isDirectory: true),
            withIntermediateDirectories: true
        )
        #expect(store.verify(model)
            == .corrupted(reason: "size mismatch (expected 999999999 bytes)"))
    }

    @Test("a checksum mismatch reports corrupted")
    func checksumMismatch() throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let root = rig.root
        let model = ModelStoreFixtures.engineModel(
            sha256: ModelStoreFixtures.sha256(of: Data("other".utf8))
        )
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("parakeet", isDirectory: true),
            withIntermediateDirectories: true
        )
        #expect(store.verify(model) == .corrupted(reason: "checksum mismatch"))
    }

    @Test("an installed bundle with no expected checksum verifies as downloaded")
    func installedVerifies() throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let root = rig.root
        let model = ModelStoreFixtures.engineModel()
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("parakeet", isDirectory: true),
            withIntermediateDirectories: true
        )
        #expect(store.verify(model) == .downloaded)
    }

    @Test("a manifest entry without files reports corrupted on refresh")
    func missingFilesCorrupt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let model = ModelStoreFixtures.engineModel()
        // Forge a manifest entry as if a download had completed, then
        // open a store over it — init loads the manifest.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifest: [String: ModelManifestEntry] = [
            model.id: ModelManifestEntry(version: "7", fileName: "parakeet")
        ]
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: root.appendingPathComponent("manifest.json"))

        let rig = ModelStoreFixtures.makeStore(installRoot: root)
        let store = rig.store
        #expect(store.status(of: model) == .corrupted(reason: "model files are missing"))
    }

    // MARK: - Repair / re-download / delete

    @Test("repair deletes the corrupt artifact and re-downloads it")
    func repairRedownloads() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let root = rig.root
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        try await store.download(model)

        // Corrupt the installed bundle.
        try FileManager.default.removeItem(
            at: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        #expect(store.verify(model) != .downloaded)

        try await store.repair(model)
        #expect(store.status(of: model) == .downloaded)
        #expect(downloader.calls == [
            .download, .isInstalled, .download, .isInstalled
        ])
    }

    @Test("redownload installs a fresh copy of the same version")
    func redownload() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        try await store.download(model)
        try await store.redownload(model)

        #expect(downloader.calls == [
            .download, .isInstalled, .download, .isInstalled
        ])
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("delete removes files and the manifest entry")
    func deleteRemovesInstall() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        try await store.download(model)

        try store.delete(model)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL(for: model).path))
        #expect(store.manifest[model.id] == nil)
        #expect(store.status(of: model) == .notDownloaded)
    }

    @Test("delete and re-download leave a separate model directory alone")
    func keepsOtherModelFiles() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let model = ModelCatalog.parakeetV3
        let otherDirectory = rig.root.appendingPathComponent("another-install", isDirectory: true)
        try FileManager.default.createDirectory(at: otherDirectory, withIntermediateDirectories: true)
        let marker = otherDirectory.appendingPathComponent("marker")
        let markerContents = Data("keep".utf8)
        try markerContents.write(to: marker)
        try await rig.store.download(model)
        try rig.store.delete(model)
        try await rig.store.redownload(model)
        #expect(try Data(contentsOf: marker) == markerContents)
    }

    @Test("deleting the active model clears the active selection")
    func deleteActiveClearsSelection() async throws {
        let settings = FakeSettings()
        let rig = ModelStoreFixtures.makeStore(settings: settings)
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        try await store.download(model)
        store.setActive(model)
        #expect(settings.activeModelID == model.id)

        try store.delete(model)
        #expect(settings.activeModelID == nil)
    }

    // MARK: - Scan / manifest

    @Test("the manifest survives across store instances")
    func manifestRoundTrip() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let settings = FakeSettings()
        let first = ModelStoreFixtures.makeStore(
            settings: settings,
            installRoot: root
        )
        let model = ModelCatalog.parakeetV3
        try await first.store.download(model)

        let second = ModelStoreFixtures.makeStore(
            settings: settings,
            installRoot: root
        )
        #expect(second.store.manifest[model.id]?.version == "3")
        #expect(second.store.installedVersion(of: model) == "3")
        #expect(second.store.status(of: model) == .downloaded)
    }

    @Test("a corrupt manifest file loads as an empty manifest")
    func corruptManifest() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: root.appendingPathComponent("manifest.json"))

        let rig = ModelStoreFixtures.makeStore(installRoot: root)
        let store = rig.store
        #expect(store.manifest.isEmpty)
    }

    // MARK: - Routing / selection

    @Test("fileURL routes parakeet models to the parakeet directory")
    func fileURLRouting() {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let root = rig.root
        #expect(store.fileURL(for: ModelStoreFixtures.engineModel()).path
            == root.appendingPathComponent("parakeet").path)
        #expect(store.fileURL(for: ModelCatalog.parakeetV3).path
            == root.appendingPathComponent("parakeet").path)
    }

    @Test("setActive persists the model id and activeModel returns it")
    func activeSelection() {
        let settings = FakeSettings()
        let rig = ModelStoreFixtures.makeStore(settings: settings)
        let store = rig.store
        // activeModel resolves ids through the catalog, so the selection
        // must be a catalog row.
        store.setActive(ModelCatalog.parakeetV3)
        #expect(settings.activeModelID == ModelCatalog.parakeetV3.id)
        #expect(store.activeModel == ModelCatalog.parakeetV3)
    }

    @Test("activeModel resolves the catalog default when nothing is stored")
    func activeDefault() {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        #expect(store.activeModel == ModelCatalog.parakeetV3)
    }

}
