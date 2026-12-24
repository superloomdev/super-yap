//
//  ModelCopy.swift
//  Main window module: The one place model copy lives (`docs/ui.md` WP4 copy): every surface.
//

import Foundation

/// The one place model copy lives (`docs/ui.md` WP4 copy): every surface
/// — Models row, Home banner, onboarding step, status bar — formats the
/// same strings here.
public enum ModelCopy {

    /// "Downloading <displayName>" — banner/status-bar title.
    public nonisolated static func downloading(_ model: ModelDescriptor) -> String {
        String(localized: "Downloading \(model.displayName)")
    }

    /// "Preparing <displayName>" — the engine-compile phase.
    public nonisolated static func preparing(_ model: ModelDescriptor) -> String {
        String(localized: "Preparing \(model.displayName)")
    }

    /// "Updating <displayName>" — a new version replacing the install.
    public nonisolated static func updating(_ model: ModelDescriptor) -> String {
        String(localized: "Updating \(model.displayName)")
    }

    /// "NN%" progress text — the status bar's suffix.
    public nonisolated static func percent(_ progress: Double) -> String {
        progress.formatted(.percent.precision(.fractionLength(0)))
    }

    /// "<displayName> download failed" — the status bar's failure title.
    public nonisolated static func downloadFailed(_ model: ModelDescriptor) -> String {
        String(localized: "\(model.displayName) download failed")
    }

    /// "<displayName> couldn't prepare" — the status bar's local-load
    /// failure title.
    public nonisolated static func preparationFailed(_ model: ModelDescriptor) -> String {
        String(localized: "\(model.displayName) couldn't prepare")
    }

    /// "About 480 MB" — the catalog's approximate size, shown before a
    /// transfer starts. Never a progress denominator: the engine-managed
    /// install has no verified byte count (`docs/models.md`).
    public nonisolated static func sizeEstimate(_ model: ModelDescriptor) -> String? {
        guard let text = model.approximateSizeText
            ?? model.sizeBytes.map(ModelCopy.sizeText)
        else { return nil }
        return String(localized: "About \(text)")
    }

    /// Privacy note for this model, when available.
    nonisolated static func privacyNote(_ model: ModelDescriptor) -> String? {
        guard model.id == ModelCatalog.parakeetV3.id else { return nil }
        return String(localized: "Audio and transcription stay on this Mac.")
    }

    /// Deterministic size text — `NNN.N MB` / `NNN KB` / `N B`, no
    /// `ByteCountFormatter` (keeps the helper pure and locale-stable for
    /// tests).
    public nonisolated static func sizeText(_ bytes: Int64) -> String {
        if bytes >= 1_048_576 {
            return String(format: "%.1f MB", Double(bytes) / 1_048_576)
        }
        if bytes >= 1024 {
            return "\(bytes / 1024) KB"
        }
        return "\(bytes) B"
    }

}
