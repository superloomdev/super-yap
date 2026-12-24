//
//  ParakeetModelDownload.swift
//  Engine Parakeet module: `EngineModelDownloading` for Parakeet — the seam `ModelStore`.
//

import FluidAudio
import Foundation

/// `EngineModelDownloading` for Parakeet — the seam `ModelStore`
/// calls for engine-managed downloads (docs/models.md).
///
/// FluidAudio downloads and compiles the CoreML bundles itself, so this
/// type only adapts `AsrModels.download`'s `ProgressHandler` into the
/// store's 0…1 progress reporter. The `AsrModels` call sits behind an
/// injectable `DownloadOperation` closure so tests exercise the
/// forwarding logic without the network.
public struct ParakeetModelDownload: EngineModelDownloading {

    /// Downloads the model under `repositoryDirectory`, reporting
    /// `ModelDownloadEvent`s; returns the installed directory.
    public typealias DownloadOperation = @Sendable (
        _ repositoryDirectory: URL,
        _ progress: @escaping @Sendable (ModelDownloadEvent) -> Void
    ) async throws -> URL

    /// The store-managed `models/parakeet/` install directory.
    let modelDirectory: URL

    /// The `…/parakeet/<repo folderName>` path handed to `AsrModels` —
    /// see `parakeetRepositoryDirectory(for:)` for why the store's
    /// `models/parakeet/` isn't passed through directly.
    let repositoryDirectory: URL

    private let operation: DownloadOperation

    /// Creates the downloader for a `models/parakeet/` install
    /// directory — typically `ModelStore.fileURL(for: .parakeetV3)`.
    /// - Parameters:
    ///   - modelDirectory: the store-managed `parakeet/` directory.
    ///   - operation: the download seam; `nil` (the default) resolves
    ///     to `systemDownload` (`AsrModels.download`).
    public init(
        modelDirectory: URL,
        operation: DownloadOperation? = nil
    ) {
        self.modelDirectory = modelDirectory
        repositoryDirectory = parakeetRepositoryDirectory(for: modelDirectory)
        self.operation = operation ?? Self.systemDownload
    }

    /// Downloads the model files, forwarding the operation's events
    /// to `progress`. Cancellation rides on the calling task —
    /// see `EngineModelDownloading`.
    public func download(progress: @escaping @Sendable (ModelDownloadEvent) -> Void) async throws {
        _ = try await operation(repositoryDirectory, progress)
    }

    /// FluidAudio's completeness check on the install directory — the
    /// store's answer to "is a partial directory an install?"
    /// (`docs/models.md`).
    public func isInstalled() -> Bool {
        parakeetModelInstalled(at: modelDirectory)
    }

    /// Maps one FluidAudio `DownloadProgress` snapshot to the store's
    /// event vocabulary — the only place phase knowledge lives, kept
    /// pure for tests (`docs/models.md`).
    ///
    /// The pinned 0.17.7 reporter's `fractionCompleted` covers the
    /// transfer half (`0…0.5` of the whole operation) during the first
    /// real required-set download, so the store's fraction is
    /// `fractionCompleted × 2` clamped to `0…0.99` — the last percent
    /// belongs to `loadLocal`'s unmeasured work, not to the bar.
    /// `.listing` is unmeasurable (`nil`); `.downloading(_, 0)` means
    /// every file came from cache — local finishing, not a transfer;
    /// `.compiling` is finishing.
    static func transferEvent(for update: DownloadProgress) -> ModelDownloadEvent {
        switch update.phase {
        case .listing:
            return .transferring(fraction: nil)
        case let .downloading(_, totalFiles):
            guard totalFiles > 0 else {
                // (0, 0): everything was already cached — the
                // operation is doing local work, not transferring.
                return .finishing
            }
            let fraction = update.fractionCompleted * 2
            guard fraction.isFinite, fraction > 0 else {
                return .transferring(fraction: nil)
            }
            return .transferring(fraction: min(0.99, max(0, fraction)))
        case .compiling:
            return .finishing
        }
    }

    /// Production seam: `AsrModels.download` pinned to v3 with the
    /// int8 encoder (SPEC §4), bridging `DownloadProgress` into the
    /// store's event stream through `transferEvent(for:)`.
    static let systemDownload: DownloadOperation = { directory, progress in
        try await AsrModels.download(
            to: directory,
            version: .v3,
            encoderPrecision: .int8,
            progressHandler: { downloadProgress in
                progress(transferEvent(for: downloadProgress))
            }
        )
    }

}
