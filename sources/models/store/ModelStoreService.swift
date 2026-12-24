//
//  ModelStoreService.swift
//  Store module: Operation-id installs — ordered download events, runtime preparation.
//

import CryptoKit
import Foundation
import Observation
import os

/// `ModelManaging` on the real filesystem (`docs/models.md`).
///
/// Layout under the install root (`~/Library/Application Support/
/// SuperYap/models/` in production, an injected temp dir in tests):
///
/// ```
/// models/
/// ├── manifest.json        version + sha256 + fileName per install
/// └── parakeet/            FluidAudio-managed CoreML bundles
/// ```
///
/// Downloads are engine-managed: FluidAudio's `AsrModels.download(to:)`
/// writes straight into `models/parakeet/`, so there is exactly one copy
/// on disk — no staging directory, no second cache inside the app.
///
/// Progress plumbing: the `EngineModelDownloading` callback may run on
/// any thread, so it yields `ModelDownloadEvent`s into an
/// `AsyncStream` (buffered newest-1) and one relay task per install
/// publishes them on the main actor — never a task per callback. Every
/// publish checks the operation id, so a cancelled attempt's late
/// events can never overwrite a retry's state.
///
/// Runtime preparation: after the composition root wires
/// `configurePreparation(prepare:invalidate:)`, every verified install
/// flows `.preparing` → `.downloaded` through the engine's local load,
/// and `.preparationFailed` stays sticky until `retryPreparation` —
/// disk existence alone is never "ready".
@MainActor @Observable
public final class ModelStore: ModelManaging {

    /// One in-flight install: `id` distinguishes a cancelled attempt's
    /// callbacks and cleanup from a retry, `task` is the awaited
    /// downloader operation on the main actor.
    struct InstallOperation {

        /// Unique per attempt — relays/publishes reject other ids.
        let id: UUID
        /// The store's install task; `download` callers await `value`.
        let task: Task<Void, any Error>

    }

    /// The `models/` install root this store manages.
    public let installRoot: URL

    /// Latest scanned/downloading status per catalog model id.
    public internal(set) var statuses: [String: ModelStatus] = [:]

    /// The decoded `manifest.json` — version/sha256/fileName per
    /// installed model id (`docs/models.md`).
    public internal(set) var manifest: [String: ModelManifestEntry]

    let activeModelStore: any ActiveModelStoring
    let engineDownloader: (any EngineModelDownloading)?
    private let fileManager: FileManager

    var operations: [String: InstallOperation] = [:]
    /// Ids the user cancelled — their operations stay listed until the
    /// downloader returns and the partial is reaped; a retry waits out
    /// that cleanup instead of overlapping a dying transfer.
    var cancelledOperations: Set<UUID> = []
    /// Continuations of `download` callers that arrived while a
    /// cancelled operation was still cleaning up — resumed by the
    /// operation's terminal cleanup so they re-enter.
    var operationEndWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
    /// The relay task per model — drains the event stream onto the
    /// observable `statuses`.
    var relays: [String: Task<Void, Never>] = [:]
    /// Highest measured fraction per in-flight install — transfer
    /// progress is monotonic within one operation.
    var highWater: [String: Double] = [:]

    /// The composition root's engine warm-up, injected once —
    /// `models` never imports `engines` (`docs/architecture.md`).
    @ObservationIgnored var prepareHook: (@MainActor (ModelDescriptor) async throws -> Void)?
    /// Drops the selector's cached engine on removal/replacement or
    /// when a scan turns a ready install missing/corrupt.
    @ObservationIgnored var invalidateHook: (@MainActor (ModelDescriptor) -> Void)?
    /// Per-model runtime job id — a stale completion never marks a
    /// replacement ready.
    var prepareJobs: [String: UUID] = [:]
    var prepareTasks: [String: Task<Void, Never>] = [:]

    let logger = Logger(
        subsystem: "co.superloom.superyap", category: "store"
    )

    private var manifestURL: URL {
        installRoot.appendingPathComponent("manifest.json")
    }

    /// Creates a store over `installRoot`, loads the manifest, and
    /// performs the initial scan.
    /// - Parameters:
    ///   - installRoot: the `models/` directory
    ///     (default: `defaultInstallRoot()`).
    ///   - activeModelStore: persistence for the active-model selection
    ///     (`SettingsService` in production, `FakeSettings` in tests).
    ///   - engineDownloader: injected downloader for engine-managed
    ///     models (`engine == .parakeet`); `nil` makes Parakeet
    ///     downloads throw `.engineDownloaderUnavailable`.
    ///   - fileManager: filesystem access (tests use temp dirs).
    public init(
        installRoot: URL = ModelStore.defaultInstallRoot(),
        activeModelStore: any ActiveModelStoring,
        engineDownloader: (any EngineModelDownloading)? = nil,
        fileManager: FileManager = .default
    ) {
        self.installRoot = installRoot
        self.activeModelStore = activeModelStore
        self.engineDownloader = engineDownloader
        self.fileManager = fileManager
        manifest = Self.loadManifest(
            from: installRoot.appendingPathComponent("manifest.json")
        )
        refreshStatuses()
    }

    // MARK: - Install root

    /// `~/Library/Application Support/SuperYap/models/`.
    ///
    /// In DEBUG builds only, `SY_APP_SUPPORT_DIR` replaces the app's
    /// support directory (`docs/dev-environment.md`) — point it at a temp
    /// path for a clean first run; release builds ignore it.
    /// `nonisolated` — a pure path computation needed off the main
    /// actor (e.g. the engine integration-test gates).
    public nonisolated static func defaultInstallRoot() -> URL {
        #if DEBUG
            let override = ProcessInfo.processInfo.environment["SY_APP_SUPPORT_DIR"]
            if let override, !override.isEmpty {
                return URL(fileURLWithPath: override, isDirectory: true)
                    .appendingPathComponent("models", isDirectory: true)
            }
        #endif
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("SuperYap", isDirectory: true)
            .appendingPathComponent("models", isDirectory: true)
    }

    // MARK: - Selection

    /// The stored selection, else the catalog default; `nil` when the id
    /// resolves to no catalog entry.
    public var activeModel: ModelDescriptor? {
        let id = activeModelStore.activeModelID ?? ModelCatalog.defaultModel.id
        return ModelCatalog.descriptor(id: id)
    }

    /// Persists `model` as the active selection.
    public func setActive(_ model: ModelDescriptor) {
        activeModelStore.activeModelID = model.id
    }

    /// The manifest-recorded version of `model`'s install, if any.
    public func installedVersion(of model: ModelDescriptor) -> String? {
        manifest[model.id]?.version
    }

    // MARK: - Status

    /// The observable value while an install or prepare owns the
    /// status, else the last scan (or an on-demand scan for ids the
    /// scan never covered).
    public func status(of model: ModelDescriptor) -> ModelStatus {
        // Catalog models always have a `statuses` entry after
        // `refreshStatuses`; anything else (e.g. a model removed from a
        // future catalog) gets an on-demand scan.
        statuses[model.id] ?? scanStatus(of: model, checkChecksum: false)
    }

    /// Rescans the install root and refreshes `statuses` for every
    /// catalog model, detecting missing files and size mismatches.
    ///
    /// Active phases and recorded failures win over the raw scan: an
    /// in-flight install keeps its published phase, and a
    /// `.downloadFailed`/`.preparationFailed` whose files still verify
    /// stays failed — existence alone is never "ready". A ready model
    /// whose files went missing or corrupt drops its cached engine.
    public func refreshStatuses() {
        var scanned: [String: ModelStatus] = [:]
        // Installs that appeared on disk with no recorded ready state —
        // an external restore: they get a local prepare below.
        var needsPreparation: [ModelDescriptor] = []
        for model in ModelCatalog.all {
            if operations[model.id] != nil || prepareTasks[model.id] != nil {
                scanned[model.id] = statuses[model.id] ?? .downloading(progress: nil)
                continue
            }
            let disk = scanStatus(of: model, checkChecksum: false)
            switch statuses[model.id] {
            case .downloadFailed:
                // Sticky until the user picks Retry/Delete — a refresh
                // must never hide the remediation.
                scanned[model.id] = .downloadFailed
            case .preparationFailed:
                // Sticky only while the install still verifies; files
                // gone means the engine cache is no longer trusted.
                if disk == .downloaded {
                    scanned[model.id] = .preparationFailed
                } else {
                    invalidateHook?(model)
                    scanned[model.id] = disk
                }
            case let .corrupted(reason):
                if disk == .downloaded {
                    // Files repaired externally — warm the engine.
                    if prepareHook != nil {
                        needsPreparation.append(model)
                        scanned[model.id] = .preparing
                    } else {
                        scanned[model.id] = .downloaded
                    }
                } else {
                    // A recorded corrupt verdict outlives a scan that
                    // now finds nothing — Repair stays discoverable.
                    scanned[model.id] = disk == .notDownloaded
                        ? .corrupted(reason: reason) : disk
                }
            case .downloaded:
                if disk == .downloaded {
                    scanned[model.id] = .downloaded
                } else {
                    // Files vanished or turned corrupt under a ready
                    // model — the cached engine can no longer be
                    // trusted.
                    invalidateHook?(model)
                    scanned[model.id] = disk
                }
            case .notDownloaded, .downloading, .updating, .preparing, nil:
                // Verified files with no recorded ready state — an
                // external restore; warm the engine instead of
                // pretending it was always ready.
                if disk == .downloaded, prepareHook != nil {
                    needsPreparation.append(model)
                    scanned[model.id] = .preparing
                } else {
                    scanned[model.id] = disk
                }
            }
        }
        statuses = scanned
        for model in needsPreparation {
            startPreparation(model)
        }
    }

    // MARK: - Verify / repair / delete

    /// Full verification — existence + `sizeBytes` + SHA-256 when the
    /// catalog or manifest provides one.
    public func verify(_ model: ModelDescriptor) -> ModelStatus {
        scanStatus(of: model, checkChecksum: true)
    }

    /// Deletes the artifact and re-downloads — the repair path for
    /// `.corrupted` models. Refuses while an install or prepare owns
    /// the directory.
    public func repair(_ model: ModelDescriptor) async throws {
        guard operations[model.id] == nil, prepareTasks[model.id] == nil else {
            throw ModelStoreError.operationInProgress
        }
        prepareJobs[model.id] = nil
        invalidateHook?(model)
        try removeArtifact(model)
        try await download(model)
    }

    /// User-triggered delete + download of the same version — same
    /// busy guard and engine invalidation as `repair`.
    public func redownload(_ model: ModelDescriptor) async throws {
        guard operations[model.id] == nil, prepareTasks[model.id] == nil else {
            throw ModelStoreError.operationInProgress
        }
        prepareJobs[model.id] = nil
        invalidateHook?(model)
        try removeArtifact(model)
        try await download(model)
    }

    /// Removes files + manifest entry and falls the active selection
    /// back to the next downloaded model when `model` was selected.
    /// Synchronous — refuses while an install or prepare is actively
    /// writing or loading (the UI never offers it then).
    public func delete(_ model: ModelDescriptor) throws(ModelStoreError) {
        guard operations[model.id] == nil, prepareTasks[model.id] == nil else {
            throw .operationInProgress
        }
        prepareJobs[model.id] = nil
        invalidateHook?(model)
        try removeArtifact(model)
        if activeModelStore.activeModelID == model.id {
            // Fall back to the "next downloaded model" of docs/models.md —
            // preferring a catalog row, then any other manifest-tracked
            // install.
            let fallback = ModelCatalog.all
                .first { status(of: $0) == .downloaded }?.id
                ?? manifest.keys.sorted().first { statuses[$0] == .downloaded }
            activeModelStore.activeModelID = fallback
        }
    }

    /// Removes files and the manifest entry without touching the active
    /// selection — the shared core of `delete`/`repair`/`redownload`.
    func removeArtifact(_ model: ModelDescriptor) throws(ModelStoreError) {
        let url = fileURL(for: model)
        if fileManager.fileExists(atPath: url.path) {
            do {
                try fileManager.removeItem(at: url)
            } catch {
                throw ModelStoreError.deleteFailed(String(describing: error))
            }
        }
        manifest[model.id] = nil
        saveManifest()
        statuses[model.id] = .notDownloaded
    }

    // MARK: - Paths

    /// The `parakeet/` directory for engine-managed installs.
    public func fileURL(for model: ModelDescriptor) -> URL {
        switch model.engine {
        case .parakeet:
            installRoot.appendingPathComponent("parakeet", isDirectory: true)
        }
    }

    // MARK: - Scanning

    /// Existence + size (+ optional checksum) check for one model.
    ///
    /// `checkChecksum` is the only difference between `verify` (full:
    /// size + SHA-256) and the refresh scan (cheap: size only) — hashing
    /// hundreds of MB on every scan is not worth it when v1 catalog
    /// entries carry no checksum anyway.
    func scanStatus(of model: ModelDescriptor, checkChecksum: Bool) -> ModelStatus {
        let url = fileURL(for: model)
        guard fileManager.fileExists(atPath: url.path) else {
            return manifest[model.id] == nil
                ? .notDownloaded
                : .corrupted(reason: "model files are missing")
        }
        // An existing directory proves nothing for engine-managed
        // installs — a cancelled download leaves one behind. The engine
        // downloader judges completeness (`docs/models.md`).
        if model.engine == .parakeet, engineDownloader?.isInstalled() == false {
            return manifest[model.id] == nil
                ? .notDownloaded
                : .corrupted(reason: "model files are incomplete")
        }
        if let expected = model.sizeBytes, Self.fileSize(at: url) != expected {
            return .corrupted(reason: "size mismatch (expected \(expected) bytes)")
        }
        let expectedSHA = checkChecksum ? model.sha256 ?? manifest[model.id]?.sha256 : nil
        if let expectedSHA, Self.sha256(of: url) != expectedSHA {
            return .corrupted(reason: "checksum mismatch")
        }
        return .downloaded
    }

    /// File size in bytes; `nil` when the attributes cannot be read.
    private nonisolated static func fileSize(at url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value
    }

    /// Streams `url` through SHA-256; `nil` when unreadable.
    private nonisolated static func sha256(of url: URL) -> String? {
        guard let stream = InputStream(url: url) else { return nil }
        stream.open()
        defer { stream.close() }
        var hasher = SHA256()
        var buffer = [UInt8](repeating: 0, count: 1 << 20)
        while true {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read < 0 {
                return nil
            }
            if read == 0 {
                break
            }
            hasher.update(data: buffer[0 ..< read])
        }
        return hasher.finalize().map { byte in String(format: "%02x", byte) }.joined()
    }

    // MARK: - Manifest

    func saveManifest() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(manifest) else { return }
        try? fileManager.createDirectory(at: installRoot, withIntermediateDirectories: true)
        try? data.write(to: manifestURL, options: .atomic)
    }

    /// Reads `manifest.json`; a missing or corrupt file yields an empty
    /// manifest (a corrupt manifest must never crash the app,
    /// `docs/models.md`).
    private static func loadManifest(from url: URL) -> [String: ModelManifestEntry] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: ModelManifestEntry].self, from: data)) ?? [:]
    }

}
