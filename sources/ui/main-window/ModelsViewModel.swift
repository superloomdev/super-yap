//
//  ModelsViewModel.swift
//  Main window module: All decision logic for the Models tab — the catalog row mapped.
//

import Foundation
import Observation

/// All decision logic for the Models tab — the catalog row mapped
/// to display state + actions (`docs/models.md`,
/// `docs/ui.md` "Other tabs").
@MainActor
@Observable
public final class ModelsViewModel {

    /// A button a row can offer, per its `ModelStatus`.
    public enum RowAction: String, Sendable, Equatable, CaseIterable {

        /// `.notDownloaded` → fetch + install.
        case download = "Download"
        /// `.downloading`/`.updating` → abort.
        case cancel = "Cancel"
        /// `.downloaded` and not active → make it the selection.
        case setActive = "Set Active"
        /// `.downloaded` → remove files + manifest entry.
        case delete = "Delete"
        /// `.downloaded` → fresh copy of the same version.
        case redownload = "Re-download"
        /// `.corrupted` → delete + download to fix.
        case repair = "Repair"
        /// `.downloadFailed` → retry the transfer.
        case retryDownload = "Retry download"
        /// `.preparationFailed` → retry the local engine load.
        case retryPreparation = "Retry preparation"

        /// Button label.
        public var title: String {
            String(localized: String.LocalizationValue(rawValue))
        }

    }

    /// One Models-tab row.
    public struct Row: Identifiable, Equatable, Sendable {

        /// The catalog entry (id, displayName, sizeBytes, version).
        public let descriptor: ModelDescriptor
        /// Live status from the store.
        public let status: ModelStatus
        /// Whether this row is the active model.
        public let isActive: Bool
        /// The buttons for this state.
        public let actions: [RowAction]

        public var id: String {
            descriptor.id
        }

        /// The state word — the subtitle's trailing part (`docs/ui.md`
        /// Models row).
        public var statusText: String {
            switch status {
            case .notDownloaded:
                String(localized: "Not downloaded")
            case .downloading:
                ModelCopy.downloading(descriptor)
            case .preparing:
                ModelCopy.preparing(descriptor)
            case .downloaded:
                String(localized: "Ready")
            case .downloadFailed:
                String(localized: "Download failed. Try again.")
            case .preparationFailed:
                String(localized: "Model couldn't prepare. Try again.")
            case .corrupted:
                String(localized: "Needs repair")
            case .updating:
                ModelCopy.updating(descriptor)
            }
        }

        /// The row's second line — `"<size> · <status>"` while a
        /// Download/Retry action is offered, "Downloading Parakeet
        /// v3 · NN%" while a measured transfer is in flight, and the
        /// bare status during preparation and once Ready (`docs/ui.md`
        /// Models row).
        public var subtitle: String {
            switch status {
            case let .downloading(progress):
                [statusText, progress.map(ModelCopy.percent)]
                    .compactMap(\.self).joined(separator: " · ")
            case let .updating(progress):
                [statusText, ModelCopy.percent(progress)]
                    .joined(separator: " · ")
            case .preparing, .downloaded:
                // No size prefix while preparing or once Ready —
                // "About" only prefixes an actionable size.
                statusText
            default:
                [sizeText, statusText].compactMap(\.self).joined(separator: " · ")
            }
        }

        /// Measured download progress while `.downloading`/`.updating`;
        /// `nil` otherwise — pair with `isBusy` so an unmeasurable
        /// transfer and `.preparing` render indeterminate bars.
        public var progress: Double? {
            switch status {
            case let .downloading(progress):
                progress
            case let .updating(progress):
                progress
            case .notDownloaded, .preparing, .downloaded, .downloadFailed,
                 .preparationFailed, .corrupted:
                nil
            }
        }

        /// True while a transfer or local load is in flight — the row
        /// draws a bar (indeterminate when `progress` is `nil`).
        public var isBusy: Bool {
            switch status {
            case .downloading, .updating, .preparing:
                true
            case .notDownloaded, .downloaded, .downloadFailed,
                 .preparationFailed, .corrupted:
                false
            }
        }

        /// The catalog's approximate size — "About 480 MB" — never a
        /// progress denominator (`docs/ui.md` Models row).
        public var sizeText: String? {
            ModelCopy.sizeEstimate(descriptor)
        }

    }

    private let store: any ModelManaging

    /// Creates the view model.
    public init(store: any ModelManaging) {
        self.store = store
    }

    /// The catalog rows — exactly one, Parakeet v3 (`docs/models.md`,
    /// decision 0005).
    public var rows: [Row] {
        let activeID = store.activeModel?.id ?? ModelCatalog.defaultModel.id
        return ModelCatalog.all.map { descriptor in
            let status = store.status(of: descriptor)
            let isActive = descriptor.id == activeID
            return Row(
                descriptor: descriptor,
                status: status,
                isActive: isActive,
                actions: actions(for: status, model: descriptor)
            )
        }
    }

    /// The section footer (`docs/ui.md` "Models tab"): states what
    /// powers the engine, not a platform restriction (decision 0005 §5).
    public var footer: String {
        String(localized: "Runs on this Mac's Neural Engine. Nothing to configure.")
    }

    /// The action set for a row state (`docs/ui.md` Models row).
    /// `.preparing` offers Cancel only while the *install* is
    /// cancellable — the local engine warm-up is not.
    private func actions(for status: ModelStatus, model: ModelDescriptor) -> [RowAction] {
        switch status {
        case .notDownloaded:
            [.download]
        case .downloading, .updating:
            [.cancel]
        case .preparing:
            store.canCancelDownload(model) ? [.cancel] : []
        case .downloaded:
            [.redownload, .delete]
        case .downloadFailed:
            [.retryDownload]
        case .preparationFailed:
            [.retryPreparation, .redownload, .delete]
        case .corrupted:
            [.repair, .delete]
        }
    }

    // MARK: - Verbs (routed to the store)

    /// Starts a download; a second tap while in flight awaits the same
    /// task (the store deduplicates). Failures surface through `status`
    /// flipping back — the tab has no error UI in v1.
    @discardableResult
    public func download(_ model: ModelDescriptor) -> Task<Void, Never> {
        Task { [store] in try? await store.download(model) }
    }

    /// Aborts the in-flight download.
    public func cancelDownload(_ model: ModelDescriptor) {
        store.cancel(model)
    }

    /// Retries a failed transfer — a fresh `download` call on the same
    /// model (`docs/models.md`).
    @discardableResult
    public func retryDownload(_ model: ModelDescriptor) -> Task<Void, Never> {
        Task { [store] in try? await store.download(model) }
    }

    /// Retries the local engine load — no network.
    public func retryPreparation(_ model: ModelDescriptor) {
        store.retryPreparation(model)
    }

    /// Marks the row as the active model.
    public func setActive(_ model: ModelDescriptor) {
        store.setActive(model)
    }

    /// Delete + download the same version — the `.corrupted` fix.
    @discardableResult
    public func repair(_ model: ModelDescriptor) -> Task<Void, Never> {
        Task { [store] in try? await store.repair(model) }
    }

    /// Removes files + manifest entry.
    public func delete(_ model: ModelDescriptor) {
        try? store.delete(model)
    }

    /// User-triggered fresh copy of the same version.
    @discardableResult
    public func redownload(_ model: ModelDescriptor) -> Task<Void, Never> {
        Task { [store] in try? await store.redownload(model) }
    }

}
