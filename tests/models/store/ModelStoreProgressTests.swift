//
//  ModelStoreProgressTests.swift
//  Store module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ModelStore` event semantics and runtime preparation: indeterminate
/// listing, monotonic transfer, refresh stickiness, and the
/// `configurePreparation` engine hooks. Cancellation cases live in
/// `ModelStoreCancellationTests`; helpers in `ModelStoreFixtures`.
@MainActor
struct ModelStoreProgressTests {

    // MARK: - Event semantics

    @Test("a listing event keeps the bar indeterminate")
    func listingStaysIndeterminate() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        downloader.progressSteps = [.transferring(fraction: nil)]
        downloader.waitForRelease = true
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader, installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        let task = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        for _ in 0 ..< 2000 where store.status(of: model) != .downloading(progress: nil) {
            await Task.yield()
        }
        #expect(store.status(of: model) == .downloading(progress: nil))

        downloader.finishDownload()
        try await task.value
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a regression inside one transfer never lowers the bar")
    func monotonicTransfer() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        // Emit the high point, gate, then the regressions + finish.
        downloader.progressSteps = [
            .transferring(fraction: 0.4),
            .transferring(fraction: 0.3),
            .transferring(fraction: nil),
            .finishing
        ]
        downloader.gateAfterSteps = 1
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader, installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        let task = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        for _ in 0 ..< 2000 where store.status(of: model) != .downloading(progress: 0.4) {
            await Task.yield()
        }
        #expect(store.status(of: model) == .downloading(progress: 0.4))

        downloader.finishDownload()
        // The 0.3/nil events keep the 0.4 high water; finishing flips.
        for _ in 0 ..< 2000 where store.status(of: model) != .preparing {
            await Task.yield()
        }
        #expect(store.status(of: model) == .preparing)

        try await task.value
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a failed download reports downloadFailed, and a retry succeeds")
    func downloadFailedThenRetry() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3

        struct SampleError: Error {}
        downloader.error = SampleError()
        await #expect(throws: SampleError.self) {
            try await store.download(model)
        }
        #expect(store.status(of: model) == .downloadFailed)

        downloader.error = nil
        try await store.download(model)
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("an incomplete install verifies as corrupted, never ready")
    func verificationFailure() async {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        // No installDirectory — the downloader "succeeds" but leaves
        // nothing on disk for verify to find.
        let downloader = FakeEngineModelDownload()
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader, installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3

        await #expect(throws: ModelStoreError.verificationFailed) {
            try await store.download(model)
        }
        #expect(store.status(of: model)
            == .corrupted(reason: "model files are incomplete"))
    }

    // MARK: - Runtime preparation

    @Test("a verified install prepares, then reports downloaded")
    func prepareAfterDownload() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        var prepared: [String] = []
        store.configurePreparation(
            prepare: { prepared.append($0.id) },
            invalidate: { _ in }
        )

        try await store.download(model)
        // `.preparing` publishes before the hook resolves; the task is
        // off the download path so poll for the ready flip.
        for _ in 0 ..< 2000 where store.status(of: model) != .downloaded {
            await Task.yield()
        }
        #expect(prepared == [model.id])
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a launch-verified install warms as soon as hooks attach")
    func launchWarmsExisting() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        try await store.download(model)
        #expect(store.status(of: model) == .downloaded)

        var prepared: [String] = []
        store.configurePreparation(
            prepare: { prepared.append($0.id) },
            invalidate: { _ in }
        )
        #expect(store.status(of: model) == .preparing)
        for _ in 0 ..< 2000 where store.status(of: model) != .downloaded {
            await Task.yield()
        }
        #expect(prepared == [model.id])
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a failed prepare reports preparationFailed and retry succeeds")
    func prepareFailureRetry() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        struct PrepareError: Error {}
        var failOnce = true
        store.configurePreparation(
            prepare: { _ in
                if failOnce {
                    failOnce = false
                    throw PrepareError()
                }
            },
            invalidate: { _ in }
        )

        try await store.download(model)
        for _ in 0 ..< 2000 where store.status(of: model) != .preparationFailed {
            await Task.yield()
        }
        #expect(store.status(of: model) == .preparationFailed)

        store.retryPreparation(model)
        for _ in 0 ..< 2000 where store.status(of: model) != .downloaded {
            await Task.yield()
        }
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("delete while preparing is refused; after ready it invalidates")
    func deleteDuringPrepare() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        var release: CheckedContinuation<Void, Never>?
        var invalidated: [String] = []
        store.configurePreparation(
            prepare: { _ in
                await withCheckedContinuation { release = $0 }
            },
            invalidate: { invalidated.append($0.id) }
        )

        try await store.download(model)
        for _ in 0 ..< 2000 where release == nil {
            await Task.yield()
        }
        #expect(store.status(of: model) == .preparing)
        #expect(throws: ModelStoreError.operationInProgress) {
            try store.delete(model)
        }

        release?.resume()
        for _ in 0 ..< 2000 where store.status(of: model) != .downloaded {
            await Task.yield()
        }
        try store.delete(model)
        #expect(invalidated == [model.id])
        #expect(store.status(of: model) == .notDownloaded)
    }

    @Test("refresh keeps a recorded failure over existing files")
    func refreshPreservesFailure() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        let rig = ModelStoreFixtures.makeStore(
            engineDownloader: downloader, installRoot: root
        )
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        struct SampleError: Error {}
        downloader.error = SampleError()
        downloader.installsBeforeError = true

        await #expect(throws: SampleError.self) {
            try await store.download(model)
        }
        #expect(store.status(of: model) == .downloadFailed)
        store.refreshStatuses()
        // Files verify, but mere existence is never "ready".
        #expect(store.status(of: model) == .downloadFailed)
    }

    @Test("refresh drops a ready model whose files vanished")
    func refreshDropsVanished() async throws {
        // The manifest entry survives the delete — the scan reads
        // corrupt, not "never installed".
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        var invalidated: [String] = []
        try await store.download(model)
        store.configurePreparation(
            prepare: { _ in },
            invalidate: { invalidated.append($0.id) }
        )
        for _ in 0 ..< 2000 where store.status(of: model) != .downloaded {
            await Task.yield()
        }

        try FileManager.default.removeItem(
            at: rig.root.appendingPathComponent("parakeet", isDirectory: true)
        )
        store.refreshStatuses()
        #expect(store.status(of: model)
            == .corrupted(reason: "model files are missing"))
        #expect(invalidated == [model.id])
    }

    /// An SDK that reports cancellation as `URLError(.cancelled)` —
    /// not a `CancellationError` — on a cancelled attempt is still a
    /// A failed install keeps `.downloadFailed` through refresh —
    /// files present or not — until an explicit retry or delete.
    @Test("refresh keeps downloadFailed without files until retry")
    func refreshKeepsDownloadFailedWithoutFiles() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        struct SampleError: Error {}
        downloader.error = SampleError()

        await #expect(throws: SampleError.self) {
            try await store.download(model)
        }
        #expect(store.status(of: model) == .downloadFailed)

        store.refreshStatuses()
        #expect(store.status(of: model) == .downloadFailed)

        // The action that clears it is a successful retry.
        downloader.error = nil
        try await store.download(model)
        #expect(store.status(of: model) == .downloaded)
    }

    /// A direct download on a verified-but-unprepared install is a
    /// local no-op: preparation restarts without another transfer.
    @Test("a download on a verified install only prepares")
    func downloadOnVerifiedInstallOnlyPrepares() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        var prepared: [String] = []
        // Files on disk but no ready state (external restore).
        try FileManager.default.createDirectory(
            at: rig.root.appendingPathComponent("parakeet"),
            withIntermediateDirectories: true
        )
        store.configurePreparation(
            prepare: { model in prepared.append(model.id) },
            invalidate: { _ in }
        )
        store.refreshStatuses()
        await store.waitForStatus(.downloaded, of: model)
        #expect(prepared == [model.id])
        #expect(downloader.calls.contains(.download) == false)

        try await store.download(model)
        #expect(downloader.calls.contains(.download) == false)
        #expect(store.status(of: model) == .downloaded)
    }

}
