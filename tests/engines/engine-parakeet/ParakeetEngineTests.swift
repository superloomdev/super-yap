//
//  ParakeetEngineTests.swift
//  Engine Parakeet module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ParakeetEngine` + `ParakeetModelDownload` tests.
///
/// Unit tests never touch the network or CoreML — the engine is
/// exercised over temp directories and the download type is exercised
/// through its injected `DownloadOperation` seam. The real
/// transcribe path is covered by the gated integration test, which
/// skips cleanly when no v3 bundle is installed on this machine.
struct ParakeetEngineTests {

    /// Records what the injected download seam was called with.
    final class DownloadRecorder: @unchecked Sendable {

        private let lock = NSLock()
        private var _directory: URL?
        /// The repository directory the operation received.
        var directory: URL? {
            lock.withLock { _directory }
        }

        private var _progress: [Double] = []
        /// Events the operation was asked to report.
        var progress: [Double] {
            lock.withLock { _progress }
        }

        /// Every value the store-facing progress reporter received.
        private var _reported: [ModelDownloadEvent] = []
        var reported: [ModelDownloadEvent] {
            lock.withLock { _reported }
        }

        /// The operation body handed to `ParakeetModelDownload`.
        func operation(
            _ url: URL,
            _ progress: @escaping @Sendable (ModelDownloadEvent) -> Void
        ) async throws -> URL {
            lock.withLock { _directory = url }
            for step in [0.5, 1.0] {
                let event = ModelDownloadEvent.transferring(fraction: step)
                lock.withLock { _progress.append(step) }
                progress(event)
            }
            return url
        }

        /// Store-facing progress reporter (`progress` param).
        func report(_ value: ModelDownloadEvent) {
            lock.withLock { _reported.append(value) }
        }

    }

    private func makeEngine() -> ParakeetEngine {
        ParakeetEngine(modelDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true))
    }

    @Test("id and displayName match the catalog entry")
    func identityMatchesCatalog() {
        let engine = makeEngine()
        #expect(engine.id == "parakeet-v3")
        #expect(engine.displayName == "Parakeet v3")
    }

    @Test("status is notDownloaded over an empty install directory")
    func statusNotDownloaded() {
        #expect(makeEngine().status == .notDownloaded)
    }

    @Test("the repository directory nests the repo folder under parakeet/")
    func repositoryDirectoryLayout() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("parakeet", isDirectory: true)
        let engine = ParakeetEngine(modelDirectory: directory)
        #expect(engine.repositoryDirectory.lastPathComponent == "parakeet-tdt-0.6b-v3")
        #expect(engine.repositoryDirectory.deletingLastPathComponent() == directory)
    }

    @Test("status is downloaded when a complete v3 bundle exists")
    func statusDownloaded() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let repo = root.appendingPathComponent("parakeet-tdt-0.6b-v3", isDirectory: true)
        for name in [
            "Preprocessor.mlmodelc",
            "Encoder.mlmodelc",
            "Decoder.mlmodelc",
            "JointDecisionv3.mlmodelc"
        ] {
            try FileManager.default.createDirectory(
                at: repo.appendingPathComponent(name, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
        try Data("{}".utf8).write(
            to: repo.appendingPathComponent("parakeet_vocab.json")
        )
        let engine = ParakeetEngine(modelDirectory: root)
        #expect(engine.status == .downloaded)
    }

    @Test("transcribe throws notPrepared before prepare")
    func transcribeNotPrepared() async {
        let engine = makeEngine()
        await #expect(throws: TranscriptionError.notPrepared) {
            _ = try await engine.transcribe([0, 0, 0])
        }
    }

    @Test("ParakeetModelDownload resolves the repo directory and forwards progress")
    func downloadForwardsThroughSeam() async throws {
        let recorder = DownloadRecorder()
        let modelDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("parakeet", isDirectory: true)
        let download = ParakeetModelDownload(
            modelDirectory: modelDirectory,
            operation: recorder.operation
        )
        try await download.download(progress: recorder.report)
        #expect(recorder.directory?.lastPathComponent == "parakeet-tdt-0.6b-v3")
        #expect(recorder.directory?.deletingLastPathComponent() == modelDirectory)
        #expect(recorder.reported == [.transferring(fraction: 0.5), .transferring(fraction: 1)])
    }

    @Test("ParakeetModelDownload propagates the operation's error")
    func downloadPropagatesError() async {
        struct SampleError: Error {}
        let download = ParakeetModelDownload(
            modelDirectory: FileManager.default.temporaryDirectory
        ) { _, _ in
            throw SampleError()
        }
        await #expect(throws: SampleError.self) {
            try await download.download { _ in }
        }
    }

}

/// Integration gate: the v3 bundle must already be installed at the
/// store's default root — tests never download.
enum ParakeetEngineIntegrationChecks {

    /// `true` when the Parakeet v3 bundle is present on this machine.
    static var modelPresent: Bool {
        parakeetModelInstalled(
            at: ModelStore.defaultInstallRoot()
                .appendingPathComponent("parakeet", isDirectory: true)
        )
    }

}

/// Real-model integration test — gated on the bundle's presence and
/// skipped cleanly otherwise (`docs/build-plan.md` M3 gate).
struct ParakeetEngineIntegrationTests {

    @Test(
        "prepares and transcribes a one-second sine buffer",
        .enabled(if: ParakeetEngineIntegrationChecks.modelPresent)
    )
    func prepareAndTranscribe() async throws {
        let engine = ParakeetEngine(
            modelDirectory: ModelStore.defaultInstallRoot()
                .appendingPathComponent("parakeet", isDirectory: true)
        )
        try await engine.prepare { _ in }
        let samples: [Float] = (0 ..< 16000).map { index in
            Float(sin(2 * Double.pi * 220 * Double(index) / 16000)) * 0.1
        }
        // Any text (possibly empty) — the contract is that a prepared
        // engine returns a Transcript without crashing.
        _ = try await engine.transcribe(samples)
    }

}
