//
//  OnboardingViewModel.swift
//  Main window module: All decision logic for the first-run "Set up Super Yap" screen —.
//

import Foundation
import Observation
import os

/// All decision logic for the first-run "Set up Super Yap" screen —
/// the four numbered step rows (model first, so it downloads while the
/// user grants the rest), the footer (`docs/ui.md` "Onboarding").
@MainActor
@Observable
public final class OnboardingViewModel {

    private let permissions: any PermissionChecking
    private let store: any ModelManaging
    private var settings: any SettingsProviding
    private let hotkey: any HotkeyMonitoring
    private let language: any AppLanguageControlling
    private let onDismiss: (@MainActor () -> Void)?

    /// Creates the view model.
    /// - Parameters:
    ///   - onDismiss: invoked after `skip()`/`finish()` set the flag —
    ///     wired to `MainWindowViewModel.onboardingDidFinish()` so the
    ///     observable mirror flips and the tab UI appears.
    public init(
        permissions: any PermissionChecking,
        store: any ModelManaging,
        settings: any SettingsProviding,
        hotkey: any HotkeyMonitoring,
        language: any AppLanguageControlling,
        onDismiss: (@MainActor () -> Void)? = nil
    ) {
        self.permissions = permissions
        self.store = store
        self.settings = settings
        self.hotkey = hotkey
        self.language = language
        self.onDismiss = onDismiss
    }

    /// Header picker options — System default then each language in
    /// its own words (`docs/ui.md` "Onboarding").
    public var languageOptions: [LanguageOption] {
        AppLanguageService.options(
            for: language.available, resolved: language.systemResolved
        )
    }

    /// The picked code — nil while System default is active.
    public var selectedLanguageCode: String? {
        language.selected
    }

    /// Picks a display language — applies on the next launch.
    public func selectLanguage(_ code: String?) {
        language.select(code)
    }

    // MARK: - Step 1 · Transcription model

    /// The catalog row this step manages — the single default model.
    public var modelDescriptor: ModelDescriptor? {
        ModelCatalog.all.first { $0.isDefault } ?? ModelCatalog.all.first
    }

    /// The model's live install status from the store.
    public var modelStatus: ModelStatus {
        guard let model = modelDescriptor else { return .notDownloaded }
        return store.status(of: model)
    }

    /// The row's second line — "<name> · About <size> · runs on this
    /// Mac", "Downloading Parakeet v3 · NN%" while a measured transfer
    /// is in flight, "Preparing Parakeet v3" while the engine loads
    /// (`docs/ui.md`).
    public var modelDetail: String {
        guard let model = modelDescriptor else { return "" }
        switch modelStatus {
        case let .downloading(progress):
            return [ModelCopy.downloading(model),
                    progress.map(ModelCopy.percent)]
                .compactMap(\.self).joined(separator: " · ")
        case let .updating(progress):
            return [ModelCopy.updating(model),
                    ModelCopy.percent(progress)]
                .joined(separator: " · ")
        case .preparing:
            return ModelCopy.preparing(model)
        case .downloadFailed:
            return String(localized: "Download failed. Try again.")
        case .preparationFailed:
            return String(localized: "Model couldn't prepare. Try again.")
        default:
            let tail = String(localized: "runs on this Mac")
            return [model.displayName,
                    ModelCopy.sizeEstimate(model) ?? "",
                    tail]
                .filter { $0.isEmpty == false }
                .joined(separator: " · ")
        }
    }

    /// Measured download progress while `.downloading`/`.updating` —
    /// `nil` otherwise (pair with `modelBusy` for the indeterminate
    /// `.preparing` and unmeasurable-transfer bars).
    public var modelProgress: Double? {
        switch modelStatus {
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
    /// draws a bar (indeterminate when `modelProgress` is `nil`).
    public var modelBusy: Bool {
        switch modelStatus {
        case .downloading, .updating, .preparing:
            true
        case .notDownloaded, .downloaded, .downloadFailed,
             .preparationFailed, .corrupted:
            false
        }
    }

    /// True once the model is ready — verified *and* prepared
    /// (`docs/models.md`).
    public var modelInstalled: Bool {
        modelStatus == .downloaded
    }

    /// The step's button: `Download` when missing, `Repair` when
    /// corrupt, a retry on failure, `Cancel` while the install is
    /// cancellable, none once ready.
    public var modelActionTitle: String? {
        switch modelStatus {
        case .notDownloaded:
            String(localized: "Download")
        case .corrupted:
            String(localized: "Repair")
        case .downloadFailed:
            String(localized: "Retry download")
        case .preparationFailed:
            String(localized: "Retry preparation")
        case .downloading, .updating:
            String(localized: "Cancel")
        case .preparing:
            // Install finishing is cancellable; the local engine
            // warm-up is not (`docs/models.md`).
            if let model = modelDescriptor, store.canCancelDownload(model) {
                String(localized: "Cancel")
            } else {
                nil
            }
        case .downloaded:
            nil
        }
    }

    /// Runs the step's button — kicks off the matching store verb or
    /// cancels the install. The download keeps running if the user
    /// skips/continues: the store owns the task, not this view model
    /// (`docs/ui.md`). Returns the `Task` so tests can await it.
    @discardableResult
    public func modelAction() -> Task<Void, Never>? {
        guard let model = modelDescriptor else { return nil }
        switch modelStatus {
        case .downloading, .updating, .preparing:
            store.cancel(model)
            return nil
        case .notDownloaded, .downloadFailed:
            return Task { [store] in try? await store.download(model) }
        case .preparationFailed:
            store.retryPreparation(model)
            return nil
        case .corrupted:
            return Task { [store] in try? await store.repair(model) }
        case .downloaded:
            return nil
        }
    }

    // MARK: - Steps 2–3 · Permissions

    /// The microphone `PermissionRow` description (shared component).
    public var microphoneRow: PermissionRowModel {
        .microphone(
            permissions.microphone,
            title: String(localized: "Microphone"),
            why: String(localized: "So Super Yap can hear you.")
        )
    }

    /// The accessibility `PermissionRow` description — the why line
    /// interpolates the real hotkey (`docs/ui.md` "Onboarding").
    public var accessibilityRow: PermissionRowModel {
        .accessibility(
            permissions.accessibility,
            title: String(localized: "Accessibility"),
            why: String(localized: "So Super Yap can type at your cursor.")
        )
    }

    /// Screen appear — re-read both permissions (a grant that landed
    /// before the first frame must show immediately) and start the mic
    /// meter only when the grant already exists. Starting capture while
    /// undetermined fires the system prompt before the screen is even up
    /// and writes no state back — the bug behind "the row still said
    /// Needed".
    public func onAppear() {
        permissions.recheck()
    }

    /// Runs a permission row's button through the shared `resolve` path
    /// (already a no-op when granted). Returns the `Task` so tests can
    /// await it.
    @discardableResult
    public func permissionAction(_ kind: PermissionKind) -> Task<Void, Never> {
        Task { [permissions] in await permissions.resolve(kind) }
    }

    /// The granted row's tiny "Open System Settings" link — always the
    /// deep link for the row's own pane.
    public func openSettings(for kind: PermissionKind) {
        permissions.openSystemSettings(for: kind)
    }

    // MARK: - Finish gate

    /// Continue's enable rule — both permissions granted and the model
    /// ready (`docs/ui.md`, `docs/models.md`): continuing before
    /// readiness drops the first take's live preview.
    public var canContinue: Bool {
        permissions.microphone == .granted
            && permissions.accessibility == .trusted
            && modelInstalled
    }

    // MARK: - Footer

    /// "Skip for now" — session-only dismissal; the window's
    /// `skippedOnboardingThisSession` hides the screen until the next
    /// launch, while the missing-permission gate brings it back then
    /// (`docs/permissions.md`, `docs/decisions/0004` §4). No flag is
    /// persisted: skipping is deliberately not a finish.
    public func skip() {
        onDismiss?()
    }

    /// "Continue" — records `hasCompletedOnboarding` as a "has ever
    /// finished" fact (kept for diagnostics, never a gate) and dismisses
    /// for the session. Guarded by `canContinue`: the button is never
    /// enabled early, and a programmatic call can't sneak past.
    public func finish() {
        guard canContinue else { return }
        settings.hasCompletedOnboarding = true
        onDismiss?()
    }

}
