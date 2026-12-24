//
//  ModelStoreCancellationTests.swift
//  Store module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ModelStore` cancellation semantics: a cancelled attempt is reaped
/// before a retry runs, stale callbacks cannot move a new attempt, SDK
/// cancellation errors normalize to `CancellationError`, and download
/// never overlaps local preparation. Helpers live in
/// `ModelStoreFixtures`.
@MainActor
struct ModelStoreCancellationTests {

    @Test("a cancelled attempt cleans up before a retry runs")
    func cancelThenRetry() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        downloader.waitForRelease = true

        let first = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        store.cancel(model)
        await #expect(throws: CancellationError.self) { try await first.value }
        // Terminal cleanup ran before the call returned — the scan is
        // already republished.
        #expect(store.status(of: model) == .notDownloaded)

        downloader.waitForRelease = false
        try await store.download(model)
        #expect(store.status(of: model) == .downloaded)
    }

    @Test("a stale callback from a cancelled attempt cannot move a retry")
    func staleCallbackRejected() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        downloader.waitForRelease = true

        let first = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        store.cancel(model)
        await #expect(throws: CancellationError.self) { try await first.value }

        downloader.progressSteps = [.transferring(fraction: 0.5)]
        let second = Task { try await store.download(model) }
        for _ in 0 ..< 2000 where store.status(of: model) != .downloading(progress: 0.5) {
            await Task.yield()
        }
        #expect(store.status(of: model) == .downloading(progress: 0.5))
        #expect(downloader.capturedCallbacks.count == 2)

        // The cancelled attempt's callback: dropped by the finished
        // stream AND the operation-id check — the retry is unmoved.
        downloader.capturedCallbacks[0](.transferring(fraction: 0.01))
        downloader.capturedCallbacks[0](.finishing)
        for _ in 0 ..< 50 {
            await Task.yield()
        }
        #expect(store.status(of: model) == .downloading(progress: 0.5))

        downloader.finishDownload()
        try await second.value
        #expect(store.status(of: model) == .downloaded)
    }

    /// SDK cancellation: callers get `CancellationError`, no Ready, and
    /// the attempt's files are reaped.
    @Test("an SDK URLError.cancelled on a cancelled attempt is a cancellation")
    func sdkCancelledErrorIsCancellation() async {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        downloader.waitForRelease = true
        downloader.cancelError = URLError(.cancelled)

        let first = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        store.cancel(model)
        #expect(store.canCancelDownload(model) == false)

        // The downloader error never reaches the caller.
        do {
            try await first.value
            Issue.record("cancelled download should throw")
        } catch is CancellationError {
        } catch {
            Issue.record("expected CancellationError, got \(error)")
        }
        #expect(store.status(of: model) == .notDownloaded)
        #expect(
            FileManager.default.fileExists(
                atPath: rig.root.appendingPathComponent("parakeet").path
            ) == false
        )
    }

    /// A cancelled install whose files landed during the cancellation
    /// is still reaped — cancel guarantees no new install remains.
    @Test("a cancelled attempt's late files are reaped")
    func cancelAfterWritesStillCleans() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let downloader = rig.downloader
        let model = ModelCatalog.parakeetV3
        downloader.progressSteps = [
            .transferring(fraction: 0.5), .finishing
        ]
        downloader.gateAfterSteps = 1
        downloader.cancelError = URLError(.cancelled)

        let first = Task { try await store.download(model) }
        await downloader.waitUntilStarted()
        // Suspended after the first step — the attempt's files raced
        // ahead of the cancellation, as a downloader finishing
        // mid-cancel can.
        for _ in 0 ..< 2000 where store.status(of: model) != .downloading(progress: 0.5) {
            await Task.yield()
        }
        let directory = rig.root.appendingPathComponent("parakeet")
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        let otherDirectory = rig.root.appendingPathComponent("another-install", isDirectory: true)
        try FileManager.default.createDirectory(
            at: otherDirectory, withIntermediateDirectories: true
        )
        let marker = otherDirectory.appendingPathComponent("marker")
        let markerContents = Data("keep".utf8)
        try markerContents.write(to: marker)
        store.cancel(model)
        do {
            try await first.value
            Issue.record("cancelled download should throw")
        } catch is CancellationError {
        } catch {
            Issue.record("expected CancellationError, got \(error)")
        }
        #expect(store.status(of: model) == .notDownloaded)
        #expect(
            FileManager.default.fileExists(atPath: directory.path) == false
        )
        #expect(try Data(contentsOf: marker) == markerContents)
    }

    /// A download may never overlap local preparation — the store
    /// refuses with `operationInProgress`.
    @Test("a download may not overlap local preparation")
    func downloadCannotOverlapPreparation() async throws {
        let rig = ModelStoreFixtures.makeStore()
        let store = rig.store
        let model = ModelCatalog.parakeetV3
        var release: CheckedContinuation<Void, Never>?
        store.configurePreparation(
            prepare: { _ in
                await withCheckedContinuation { release = $0 }
            },
            invalidate: { _ in }
        )
        try await store.download(model)
        #expect(store.status(of: model) == .preparing)

        await #expect(throws: ModelStoreError.self) {
            try await store.download(model)
        }
        release?.resume()
        await store.waitForStatus(.downloaded, of: model)
    }

}
