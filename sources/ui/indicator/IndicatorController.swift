//
//  IndicatorController.swift
//  Indicator module: Owns the indicator's view model + panel and drives rendering —.
//

import Observation

/// Owns the indicator's view model + panel and drives rendering —
/// the module's `IndicatorPresenting` implementation
/// (`docs/architecture.md` module catalog).
///
/// Rendering uses `withObservationTracking`: each pass reads the view
/// model inside `apply()`, registers those reads, and re-installs the
/// tracking on the next main-actor turn after a change (the `onChange`
/// callback fires *during* the mutation, so re-reading in-line would see
/// stale values). This keeps the panel pure AppKit — no SwiftUI hosting.
///
/// Observation only fires for `@Observable` concretes: the production
/// `DictationCoordinator` is `@Observable`, so every state change
/// re-renders. `SettingsProviding` and `ReduceMotionChecking` are not
/// observable — their changes apply on the next state-driven render.
@MainActor
@Observable
public final class IndicatorController: IndicatorPresenting {

    /// The decision layer the panel renders.
    public let viewModel: IndicatorViewModel

    private let panel: IndicatorPanel
    private var observing = false

    /// Creates the controller with the same injections the composition
    /// root already holds.
    /// - Parameters:
    ///   - dictation: the coordinator the indicator reflects.
    ///   - settings: indicator placement source.
    ///   - reduceMotion: `prefers-reduced-motion` seam; real system by
    ///     default, faked in tests.
    ///   - onOpenSettings: wired so the permission-error state's
    ///     button (and dock click) opens the window on Settings ›
    ///     Permissions.
    ///   - forceFallbackMaterial: render the `NSVisualEffectView` frost
    ///     band/tile even where Liquid Glass exists — the sample's
    ///     "Fallback material" preview switch.
    public init(
        dictation: any DictationCoordinating,
        settings: any SettingsProviding,
        reduceMotion: any ReduceMotionChecking = ReduceMotion(),
        onOpenSettings: @escaping @MainActor () -> Void = {},
        forceFallbackMaterial: Bool = false,
        previewAsKeyWindow: Bool = false
    ) {
        viewModel = IndicatorViewModel(
            dictation: dictation,
            settings: settings,
            reduceMotion: reduceMotion,
            announcer: SystemAnnouncer()
        )
        panel = IndicatorPanel(
            viewModel: viewModel,
            onOpenSettings: onOpenSettings,
            forceFallbackMaterial: forceFallbackMaterial,
            previewAsKeyWindow: previewAsKeyWindow
        )
    }

    /// Begin observing the coordinator and rendering the panel
    /// (idempotent).
    public func start() {
        guard observing == false else { return }
        observing = true
        observe()
    }

    /// Hide the panel and tear the observation down.
    public func stop() {
        observing = false
        viewModel.hovered = false
        panel.hideImmediately()
    }

    /// Hands the panel the floating-mic launcher so its dot can seed
    /// the entrance unfold and receive the exit fold — call before
    /// `start()`. `nil` (or a disabled launcher) keeps the normal
    /// orb entrance.
    /// - Parameter mic: the composition's launcher, or `nil` to detach.
    func configureFloatingMic(_ mic: FloatingMicButton?) {
        panel.floatingMic = mic
    }

    /// One tracking pass: render now, re-arm on the next change.
    /// Duplicate pending passes are harmless — renders are idempotent
    /// and the `observing` flag gates them after `stop()`.
    private func observe() {
        guard observing else { return }
        withObservationTracking { [weak self] in
            self?.panel.applyState()
            self?.panel.applyHover()
            self?.panel.updatePreview()
            self?.panel.applyLevels()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observe()
            }
        }
    }

}

/// `Sendable` is asserted, not derived: every member is
/// `@MainActor`-isolated, so cross-actor references are only ever touched
/// on the main actor. Required for the `@Sendable` `onChange` closure of
/// `withObservationTracking`.
extension IndicatorController: @unchecked Sendable {}
