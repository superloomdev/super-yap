//
//  ModelStoreTests.swift
//  Store module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ModelStore` download lifecycle against temp directories with
/// `FakeEngineModelDownload`: progress delivery, the shared in-flight
/// task, cancel, failure, and engine-managed routing. Helpers live in
/// `ModelStoreFixtures`.
@MainActor
struct ModelStoreTests {

    @Test("a model with no files reports notDownloaded")
    func initialNotDownloaded() {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelStoreFixtures.engineModel()
        #expect(store.status(of: model) == .notDownloaded)
        // The observable surface covers catalog rows.
        #expect(store.statuses[ModelCatalog.parakeetV3.id] == .notDownloaded)
    }

    @Test("download installs the bundle, records the manifest, and reports downloaded")
    func downloadInstalls() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        try await store.download(model)

        #expect(downloader.calls == [.download, .isInstalled])
        #expect(store.status(of: model) == .downloaded)
        #expect(store.manifest[model.id] == ModelManifestEntry(
            version: "3",
            sha256: nil,
            fileName: "parakeet"
        ))
    }

    @Test("download progress is delivered to status(of:) while in flight")
    func downloadProgress() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        downloader.progressSteps = [.transferring(fraction: 0.4), .transferring(fraction: 0.8)]
        downloader.waitForRelease = true
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        let task = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        // Progress hops to the main actor; wait (bounded) for the last step.
        for _ in 0 ..< 2000 where store.status(of: model) != .downloading(progress: 0.8) {
            await Task.yield()
        }
        #expect(store.status(of: model) == .downloading(progress: 0.8))

        downloader.finishDownload()
        try await task.value
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a second download call shares the in-flight task")
    func sharesInFlightDownload() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        downloader.waitForRelease = true
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        async let first: Void = store.download(model)
        async let second: Void = store.download(model)
        await downloader.waitUntilStarted()
        downloader.finishDownload()
        try await first
        try await second

        #expect(downloader.calls == [.download, .isInstalled])
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("cancel aborts the in-flight download and resets status")
    func cancelInFlight() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        downloader.waitForRelease = true
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        let task = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        store.cancel(model)

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(store.status(of: model) == .notDownloaded)
    }

    @Test("a partial directory without a manifest entry scans as notDownloaded")
    func partialScansNotDownloaded() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("parakeet", isDirectory: true),
            withIntermediateDirectories: true
        )
        let downloader = FakeEngineModelDownload()
        downloader.installedResult = false
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        #expect(rig.store.status(of: ModelStoreFixtures.engineModel()) == .notDownloaded)
    }

    @Test("a partial directory with a manifest entry scans as corrupted")
    func partialScansCorrupted() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let model = ModelStoreFixtures.engineModel()
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("parakeet", isDirectory: true),
            withIntermediateDirectories: true
        )
        let manifest: [String: ModelManifestEntry] = [
            model.id: ModelManifestEntry(version: "7", fileName: "parakeet")
        ]
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: root.appendingPathComponent("manifest.json"))
        let downloader = FakeEngineModelDownload()
        downloader.installedResult = false
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        #expect(rig.store.status(of: model)
            == .corrupted(reason: "model files are incomplete"))
    }

    @Test("cancel removes the partial directory and reports notDownloaded")
    func cancelRemovesPartial() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let partial = root.appendingPathComponent("parakeet", isDirectory: true)
        try FileManager.default.createDirectory(
            at: partial,
            withIntermediateDirectories: true
        )
        let downloader = FakeEngineModelDownload(
            installDirectory: partial
        )
        downloader.waitForRelease = true
        downloader.installedResult = false
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        let task = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        store.cancel(model)

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(FileManager.default.fileExists(atPath: partial.path) == false)
        #expect(store.status(of: model) == .notDownloaded)
    }

    @Test("a failing download leaves the model notDownloaded")
    func downloadFailure() async {
        let downloader = FakeEngineModelDownload()
        downloader.error = ModelStoreError.engineDownloaderUnavailable(modelID: "x")
        let rig = ModelStoreFixtures.makeStore(engineDownloader: downloader)
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        await #expect(throws: ModelStoreError.self) {
            try await store.download(model)
        }
        #expect(store.status(of: model) == .downloadFailed)
    }

    @Test("a finishing event flips the download to preparing")
    func finishingEventPrepares() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        downloader.progressSteps = [
            .transferring(fraction: 0.99), .finishing
        ]
        downloader.waitForRelease = true
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader,
            installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        let task = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        // The event hops through the relay to the main actor; poll
        // (bounded) for the flip.
        for _ in 0 ..< 2000 where store.status(of: model) != .preparing {
            await Task.yield()
        }
        #expect(store.status(of: model) == .preparing)

        downloader.finishDownload()
        try await task.value
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a download without an engine downloader throws engineDownloaderUnavailable")
    func withoutEngineDownloader() async {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let store = ModelStore(
            installRoot: root,
            activeModelStore: FakeSettings()
        )
        await #expect(throws: ModelStoreError.self) {
            try await store.download(ModelCatalog.parakeetV3)
        }
    }

}
