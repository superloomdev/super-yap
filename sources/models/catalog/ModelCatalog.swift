//
//  ModelCatalog.swift
//  Catalog module: The engine family a model belongs to, and the one model we ship.
//

import Foundation

/// The engine family a model belongs to. Exactly one family exists —
/// `parakeet` (decision 0005); the field stays so the v2 remote-engine
/// hook has somewhere to hang (`docs/models.md` "Network engines").
public enum EngineKind: String, Codable, Sendable {

    /// FluidAudio Parakeet (CoreML, Apple Silicon).
    case parakeet

}

/// Download/health state of a catalog entry (docs/models.md).
public enum ModelStatus: Equatable, Sendable {

    /// Not present on disk.
    case notDownloaded
    /// Download in progress. `progress` is the measured 0…1 fraction;
    /// `nil` while the downloader cannot measure one (listing, unknown
    /// totals) — surfaces render an indeterminate bar, never a fake.
    case downloading(progress: Double?)
    /// Transfer done or skipped; install finishing and the local engine
    /// load are in flight — indeterminate (`docs/models.md`).
    case preparing
    /// Present, verified and prepared — the only ready state.
    case downloaded
    /// The transfer or install finishing failed — retryable.
    case downloadFailed
    /// Installed on disk but the local engine load failed — retryable
    /// without network (`docs/models.md`).
    case preparationFailed
    /// Present but failing verification — repair candidate.
    case corrupted(reason: String)
    /// Update download in progress, 0…1.
    case updating(progress: Double)

}

/// One installable model: the single source of truth for what can be
/// downloaded, how big it is, and how it is verified.
public struct ModelDescriptor: Codable, Equatable, Sendable {

    /// Stable id — `"parakeet-v3"`.
    public let id: String
    /// Engine family.
    public let engine: EngineKind
    /// Label shown in the Models tab.
    public let displayName: String
    /// Exact expected byte size; `nil` means size is not verified
    /// (FluidAudio manages Parakeet's files itself).
    public let sizeBytes: Int64?
    /// Catalog version compared against the manifest for update badges.
    public let version: String
    /// Direct download URL; `nil` for engine-managed downloads (Parakeet).
    public let url: URL?
    /// Expected SHA-256; `nil` = verify by size/existence only.
    public let sha256: String?
    /// True for the model selected when the user has no preference.
    public let isDefault: Bool
    /// Human-facing approximate download size ("480 MB") for rows and
    /// banners. Distinct from `sizeBytes`, which is the exact byte count
    /// used for verification — Parakeet's engine-managed install has no
    /// verified size but still shows one in the UI.
    public let approximateSizeText: String?
    /// Languages the model transcribes, as a fact list for About
    /// (decision 0005 §4). Parakeet v3 detects the language
    /// automatically — there is no language input and no setting.
    public let languages: [String]

    /// Creates a catalog entry.
    public init(
        id: String,
        engine: EngineKind,
        displayName: String,
        sizeBytes: Int64?,
        version: String,
        url: URL?,
        sha256: String?,
        isDefault: Bool,
        approximateSizeText: String? = nil,
        languages: [String] = []
    ) {
        self.id = id
        self.engine = engine
        self.displayName = displayName
        self.sizeBytes = sizeBytes
        self.version = version
        self.url = url
        self.sha256 = sha256
        self.isDefault = isDefault
        self.approximateSizeText = approximateSizeText
        self.languages = languages
    }

}

/// The fixed v1 model list (`docs/models.md`) — exactly one model:
/// Parakeet v3 on Apple Silicon (decision 0005).
public enum ModelCatalog {

    /// Parakeet v3, the only engine and the only model.
    public static let parakeetV3 = ModelDescriptor(
        id: "parakeet-v3",
        engine: .parakeet,
        displayName: "Parakeet v3",
        sizeBytes: nil,
        version: "3",
        url: nil,
        sha256: nil,
        isDefault: true,
        approximateSizeText: "480 MB",
        languages: [
            "English", "German", "French", "Spanish", "Italian",
            "Portuguese", "Dutch", "Polish", "Russian", "Ukrainian",
            "Czech", "Slovak", "Hungarian", "Romanian", "Bulgarian",
            "Croatian", "Slovenian", "Danish", "Swedish", "Finnish",
            "Estonian", "Latvian", "Lithuanian", "Greek", "Maltese"
        ]
    )

    /// Every catalog entry — one row.
    public static let all: [ModelDescriptor] = [parakeetV3]

    /// The default model — used when no active-model preference is
    /// stored.
    public static var defaultModel: ModelDescriptor {
        parakeetV3
    }

    /// Looks up a model by id.
    public static func descriptor(id: String) -> ModelDescriptor? {
        all.first { $0.id == id }
    }

}
