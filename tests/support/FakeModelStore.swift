//
//  FakeModelStore.swift
//  Test support: `FakeSettings` satisfies the store's `ActiveModelStoring` seam.
//

import Foundation
@testable import SuperYap

/// `FakeSettings` satisfies the store's `ActiveModelStoring` seam for
/// free — its `activeModelID` property already records writes in
/// `setCalls`.
extension FakeSettings: ActiveModelStoring {}

/// Recorded-call `ModelManaging` for consumers (selector, coordinator,
/// UI view models) — no filesystem involved.
@MainActor
final class FakeModelStore: ModelManaging {

    /// Every call, in order.
    enum Call: Equatable {

        case status(String)
        case installedVersion(String)
        case download(String)
        case cancel(String)
        case verify(String)
        case repair(String)
        case redownload(String)
        case delete(String)
        case setActive(String)
        case fileURL(String)
        case refreshStatuses
        case canCancelDownload(String)
        case retryPreparation(String)

    }

    private(set) var calls: [Call] = []

    /// The observable status surface, keyed by model id — settable.
    var statuses: [String: ModelStatus] = [:]

    /// Returned by `activeModel`; `setActive` overwrites it.
    var activeModel: ModelDescriptor?

    /// Per-model overrides for `status(of:)`; falls back to `statuses`.
    var statusResults: [String: ModelStatus] = [:]

    /// Per-model versions returned by `installedVersion(of:)`.
    var installedVersions: [String: String] = [:]

    /// Error thrown by `download`/`repair`/`redownload` when set.
    var downloadError: (any Error)?

    /// Optional hook for simulating a slow download — runs between the
    /// call recording and the status update.
    var downloadHandler: ((ModelDescriptor) async throws -> Void)?

    /// Per-model overrides for `canCancelDownload`; absent ids fall
    /// back to the shared phase inference.
    var canCancelResults: [String: Bool] = [:]

    /// Error thrown by `delete` when set.
    var deleteError: ModelStoreError?

    /// Per-model overrides for `verify`; falls back to `statuses`.
    var verifyResults: [String: ModelStatus] = [:]

    /// Per-model overrides for `fileURL(for:)`; falls back to a
    /// synthesized path under `baseDirectory`.
    var fileURLResults: [String: URL] = [:]

    /// Directory used to synthesize `fileURL` results.
    var baseDirectory = FileManager.default.temporaryDirectory

    func status(of model: ModelDescriptor) -> ModelStatus {
        calls.append(.status(model.id))
        return statusResults[model.id] ?? statuses[model.id] ?? .notDownloaded
    }

    func installedVersion(of model: ModelDescriptor) -> String? {
        calls.append(.installedVersion(model.id))
        return installedVersions[model.id]
    }

    func download(_ model: ModelDescriptor) async throws {
        calls.append(.download(model.id))
        if let downloadHandler {
            try await downloadHandler(model)
        }
        if let downloadError {
            throw downloadError
        }
        statuses[model.id] = .downloaded
    }

    func cancel(_ model: ModelDescriptor) {
        calls.append(.cancel(model.id))
        statuses[model.id] = .notDownloaded
    }

    func verify(_ model: ModelDescriptor) -> ModelStatus {
        calls.append(.verify(model.id))
        return verifyResults[model.id] ?? statuses[model.id] ?? .notDownloaded
    }

    func repair(_ model: ModelDescriptor) async throws {
        calls.append(.repair(model.id))
        if let downloadError {
            throw downloadError
        }
        statuses[model.id] = .downloaded
    }

    func redownload(_ model: ModelDescriptor) async throws {
        calls.append(.redownload(model.id))
        if let downloadError {
            throw downloadError
        }
        statuses[model.id] = .downloaded
    }

    func delete(_ model: ModelDescriptor) throws(ModelStoreError) {
        calls.append(.delete(model.id))
        if let deleteError {
            throw deleteError
        }
        statuses[model.id] = .notDownloaded
        if activeModel?.id == model.id {
            activeModel = nil
        }
    }

    func canCancelDownload(_ model: ModelDescriptor) -> Bool {
        calls.append(.canCancelDownload(model.id))
        if let canCancel = canCancelResults[model.id] {
            return canCancel
        }
        switch statusResults[model.id] ?? statuses[model.id] ?? .notDownloaded {
        case .downloading, .updating, .preparing:
            return true
        case .notDownloaded, .downloaded, .downloadFailed,
             .preparationFailed, .corrupted:
            return false
        }
    }

    func retryPreparation(_ model: ModelDescriptor) {
        calls.append(.retryPreparation(model.id))
        statuses[model.id] = .downloaded
    }

    func setActive(_ model: ModelDescriptor) {
        calls.append(.setActive(model.id))
        activeModel = model
    }

    func fileURL(for model: ModelDescriptor) -> URL {
        calls.append(.fileURL(model.id))
        return fileURLResults[model.id]
            ?? baseDirectory.appendingPathComponent("\(model.id).bin")
    }

    func refreshStatuses() {
        calls.append(.refreshStatuses)
    }

}
