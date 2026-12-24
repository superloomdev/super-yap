//
//  ModelStore.swift
//  Store module: Engine-managed model downloads (Parakeet via FluidAudio).
//

import Foundation

/// Observable phases of an engine-managed install (`docs/models.md`).
/// The downloader reports what it can measure; `nil` fractions stay
/// indeterminate — no invented byte counts.
public enum ModelDownloadEvent: Equatable, Sendable {

    /// Bytes are moving. `fraction` is the operation's own 0…1
    /// completeness when measurable; `nil` while the downloader is
    /// still listing files or the total is unknown.
    case transferring(fraction: Double?)
    /// The transfer's files are present; the downloader is doing
    /// local work (install finishing, compile) it cannot measure.
    case finishing

}

/// Engine-managed model downloads (Parakeet via FluidAudio,
/// `docs/models.md`).
///
/// Defined here in `models/store` so the models layer never imports
/// `engines`: the engine module supplies the implementation (constructed
/// at the composition root, typically with `ModelStore.fileURL(for:)` as
/// its install location) and the store just calls it. Cancellation is
/// not part of the seam — callers cancel the task running `download`;
/// implementations must honor `Task` cancellation.
public protocol EngineModelDownloading: Sendable {

    /// Downloads and installs the engine's model, reporting ordered
    /// `ModelDownloadEvent`s (`docs/models.md`).
    /// - Throws: `CancellationError` on cancellation, or the engine's
    ///   download error.
    func download(progress: @escaping @Sendable (ModelDownloadEvent) -> Void) async throws

    /// Whether a complete, loadable model is on disk — the engine's own
    /// completeness check, so the store never mistakes a partial download
    /// directory for an install.
    func isInstalled() -> Bool

}

/// The one persisted setting `ModelStore` needs: which catalog id is the
/// active model.
///
/// Declared here (not imported from `core/settings`) because `models` is
/// the bottom layer and may not depend on `core`
/// (`docs/architecture.md`). `SettingsProviding` already has an
/// identically-shaped `activeModelID`; the composition root adds a
/// one-line `extension SettingsService: ActiveModelStoring {}` and
/// tests conform `FakeSettings`.
public protocol ActiveModelStoring: AnyObject, Sendable {

    /// Catalog id of the active model; `nil` = the catalog default.
    var activeModelID: String? { get set }

}

/// One `manifest.json` entry recording what was installed for a model
/// (`docs/models.md`).
public struct ModelManifestEntry: Codable, Equatable, Sendable {

    /// Catalog `version` of the installed artifact — compared against the
    /// catalog for the update badge.
    public var version: String
    /// SHA-256 of the downloaded artifact when the source provides one;
    /// `nil` = verify by size/existence only.
    public var sha256: String?
    /// File name under the model's directory, or the directory name
    /// for engine-managed installs (`parakeet`).
    public var fileName: String

    /// Creates a manifest entry.
    public init(version: String, sha256: String? = nil, fileName: String) {
        self.version = version
        self.sha256 = sha256
        self.fileName = fileName
    }

}

/// Errors thrown by `ModelManaging` operations.
public enum ModelStoreError: Error, Equatable, Sendable {

    /// A model download was requested but no `EngineModelDownloading`
    /// was injected into the store.
    case engineDownloaderUnavailable(modelID: String)
    /// Removing a model's files from disk failed. The associated value
    /// describes the underlying failure (`String(describing:)`).
    case deleteFailed(String)
    /// A delete, repair or re-download was requested while an install
    /// or a runtime preparation owns the directory — refused rather
    /// than racing a file write (`docs/models.md`).
    case operationInProgress
    /// Transferred files failed the post-install completeness check —
    /// the install is corrupt, never a silent success.
    case verificationFailed

}

/// Installs, verifies, repairs, and deletes transcription models under
/// the app-support `models/` directory (`docs/models.md`).
///
/// `@MainActor` + `@Observable`: the Models tab binds directly to
/// `statuses`/`activeModel`. `status(of:)` stays accurate during a
/// download even before the observable `statuses` catch up, because
/// progress is tracked in a lock-protected box written by the
/// downloader's callback thread.
/// `Sendable` so engines (actors, off the main actor) can hold and call
/// the store — `@MainActor` conformers are implicitly `Sendable`, this
/// just lets the existential cross isolation boundaries.
@MainActor
public protocol ModelManaging: AnyObject, Sendable {

    /// Latest scanned/downloading status per catalog model id — the
    /// observable surface for UI.
    var statuses: [String: ModelStatus] { get }

    /// The active model: the stored selection, else the catalog default.
    var activeModel: ModelDescriptor? { get }

    /// Current status for `model`: `.downloading` with live progress
    /// while a download is in flight, else the scanned status.
    func status(of model: ModelDescriptor) -> ModelStatus

    /// Catalog version recorded in the manifest for `model`, if
    /// installed — drives the update badge (`docs/models.md`).
    func installedVersion(of model: ModelDescriptor) -> String?

    /// Downloads and installs `model`. One in-flight download per model:
    /// a second call while one is running awaits the same task
    /// (`docs/architecture.md` concurrency model).
    func download(_ model: ModelDescriptor) async throws

    /// Cancels the in-flight download for `model`; awaiting `download`
    /// calls resume by throwing. No-op when nothing is in flight.
    func cancel(_ model: ModelDescriptor)

    /// Verifies the installed artifact: existence + `sizeBytes` when
    /// non-nil + `sha256` when non-nil (`docs/models.md`). Returns the
    /// resulting status without storing it.
    func verify(_ model: ModelDescriptor) -> ModelStatus

    /// Deletes the artifact and re-downloads the same version — the
    /// "Repair" path for `.corrupted` (`docs/models.md`).
    func repair(_ model: ModelDescriptor) async throws

    /// User-triggered delete + download of the same version.
    func redownload(_ model: ModelDescriptor) async throws

    /// Removes files + manifest entry. If `model` was the active
    /// selection, it falls back to the next downloaded model, else no
    /// selection (`docs/models.md`).
    func delete(_ model: ModelDescriptor) throws(ModelStoreError)

    /// Persists `model` as the active selection.
    func setActive(_ model: ModelDescriptor)

    /// The on-disk location — the `parakeet/` directory for
    /// engine-managed installs.
    func fileURL(for model: ModelDescriptor) -> URL

    /// Rescans the install root and updates `statuses`, detecting
    /// missing files and size mismatches.
    func refreshStatuses()

    /// Whether this install, rather than local model preparation, can be cancelled.
    func canCancelDownload(_ model: ModelDescriptor) -> Bool

    /// Retries an installed model's local preparation without network access.
    func retryPreparation(_ model: ModelDescriptor)

}

public extension ModelManaging {

    /// Default cancel rule for stores without a runtime preparation
    /// phase: every in-flight phase is cancellable.
    func canCancelDownload(_ model: ModelDescriptor) -> Bool {
        switch status(of: model) {
        case .downloading, .updating, .preparing:
            true
        case .notDownloaded, .downloaded, .downloadFailed,
             .preparationFailed, .corrupted:
            false
        }
    }

    /// Default retry: stores without runtime preparation have nothing
    /// to retry.
    func retryPreparation(_: ModelDescriptor) {}

}
