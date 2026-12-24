//
//  MainWindowViewModel.swift
//  Main window module: Thin shared state for the one window: which tab is selected and whether.
//

import Foundation
import Observation

/// Thin shared state for the one window: which tab is selected and whether
/// onboarding replaces the tab content.
///
/// `onWindowActivated()` lives here and nowhere else — the single
/// activation hook the controller calls. `recheck()` lands on the shared
/// `PermissionChecking`, which every tab's view model observes.
@MainActor
@Observable
public final class MainWindowViewModel {

    private let permissions: any PermissionChecking
    /// The readiness probe behind the start-tab rule — the status bar's
    /// `isReady` in production (`docs/ui.md` "Start tab").
    private let isReady: @MainActor () -> Bool
    /// Re-reads the readiness inputs the probe can't see live — the
    /// model store's cached statuses in production.
    private let refreshReadiness: @MainActor () -> Void
    private let clock: any Clocking

    /// The currently selected tab — driven by `WindowOpening.open(tab:)`,
    /// `applyStartTab()`, and by the user's own clicks. Never persisted
    /// (decision 0008).
    public var selectedTab: WindowTab = .settings

    /// True while onboarding replaces the tab UI — decided once at init
    /// from the launch-time permission state and cleared only by an
    /// explicit `onboardingDidFinish()` (Continue *or* Skip). A grant
    /// landing while onboarding is up never dismisses it by itself
    /// (`docs/permissions.md`, `docs/decisions/0004` §4).
    public private(set) var showsOnboarding: Bool

    /// The 1-second recheck loop while a setup surface is visible and a
    /// permission is missing; `nil` when out of scope or granted.
    private var pollingTask: Task<Void, Never>?
    /// Generation that invalidates a superseded poll — a stale task
    /// must never clear a newer `pollingTask` slot.
    private var pollGeneration = 0
    /// Epoch that invalidates stale readiness-observation callbacks —
    /// incremented on visibility stop and manual selection.
    private var readinessEpoch = 0
    /// Whether the window is on screen — observation and polls only
    /// exist while it is.
    private var windowVisible = false

    /// Creates the shared view model.
    /// - Parameters:
    ///   - isReady: reports every surface ready (mic granted,
    ///     AX trusted, model installed) — `StatusBarViewModel.isReady`.
    ///   - refreshReadiness: re-reads the readiness inputs the probe
    ///     caches (model statuses) before the rule evaluates.
    public init(
        permissions: any PermissionChecking,
        isReady: @escaping @MainActor () -> Bool = { false },
        refreshReadiness: @escaping @MainActor () -> Void = {},
        clock: any Clocking = SystemClock()
    ) {
        self.permissions = permissions
        self.isReady = isReady
        self.refreshReadiness = refreshReadiness
        self.clock = clock
        showsOnboarding = permissions.microphone != .granted
            || permissions.accessibility != .trusted
        applyStartTab()
    }

    /// The no-explicit-target start tab: Overview when everything is
    /// ready, Settings otherwise (decision 0008). Runs at init, when the
    /// window is shown without an explicit tab (launch, Finder/Dock
    /// reopen), and when onboarding finishes. `open(tab:)` never calls
    /// it — an explicit destination always wins.
    public func applyStartTab() {
        selectedTab = isReady() ? .overview : .settings
        autoPickedTab = true
        // A new arming retires the previous one — its callback's
        // captured epoch is stale from here on, so apply/visible
        // cycles can never stack duplicate observations.
        readinessEpoch += 1
        observeReadiness()
    }

    /// True while the start-tab rule (not the user) owns the selection —
    /// a readiness flip after an auto-picked Settings tab re-applies
    /// the rule; an explicit pick (click or `open(tab:)`) always wins.
    public private(set) var autoPickedTab = true

    /// An explicit tab selection — the rule stops owning the tab.
    public func noteManualSelection() {
        autoPickedTab = false
        // A manual pick retires any armed readiness observation and
        // re-scopes the permission poll to the new tab.
        readinessEpoch += 1
        startPermissionPolling()
    }

    /// Re-applies the start-tab rule while an auto pick is showing —
    /// a model landing after onboarding's Skip lifts Settings to
    /// Overview by itself (`docs/ui.md` "Start tab"). Inputs are
    /// resolved first so the rule sees the world, not a cache.
    public func refreshStartTab() {
        guard autoPickedTab else { return }
        permissions.recheck()
        refreshReadiness()
        applyStartTab()
    }

    /// Observes the shared readiness fact while the rule owns a
    /// not-ready auto pick — the model landing or a grant arriving
    /// lifts Settings to Overview without a timer (`docs/ui.md`
    /// "Start tab"). One registration at a time; re-arms only while an
    /// auto pick is still not ready, so a manual pick, a closed window,
    /// or ready state ends it.
    private func observeReadiness() {
        guard windowVisible, autoPickedTab, isReady() == false
        else { return }
        let epoch = readinessEpoch
        withObservationTracking {
            _ = isReady()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                // A tracked write can fire without the readiness result
                // changing (e.g. transfer ticks) — only a real flip
                // moves the tab; the re-arm keeps one registration.
                guard let self, readinessEpoch == epoch,
                      windowVisible, autoPickedTab
                else { return }
                if isReady() {
                    selectedTab = .overview
                }
                observeReadiness()
            }
        }
    }

    /// Called by the controller when the window comes on screen or
    /// leaves it (close/minimize and back). While visible it arms the
    /// readiness observation and the scoped permission poll; hiding
    /// retires both — `pollGeneration`/`readinessEpoch` bumps ensure a
    /// stale task or callback cannot clear a newer slot.
    public func setWindowVisible(_ visible: Bool) {
        guard windowVisible != visible else { return }
        windowVisible = visible
        if visible {
            // Re-run the rule — readiness that changed while hidden
            // lifts an auto pick on the way back; a manual pick is
            // untouched. applyStartTab re-arms observation itself.
            if autoPickedTab {
                applyStartTab()
            }
            startPermissionPolling()
        } else {
            readinessEpoch += 1
            pollGeneration += 1
            pollingTask?.cancel()
            pollingTask = nil
        }
    }

    /// Starts the once-a-second permission recheck, but only while a
    /// grant is missing AND a surface that can use it is on screen —
    /// onboarding or the Settings tab (`docs/permissions.md` "Runtime
    /// re-check"). Safe to re-call: it exits early when a poll is
    /// already armed or out of scope.
    public func startPermissionPolling() {
        guard pollingTask == nil, windowVisible,
              showsOnboarding || selectedTab == .settings,
              permissions.microphone != .granted
              || permissions.accessibility != .trusted
        else { return }
        let generation = pollGeneration + 1
        pollGeneration = generation
        pollingTask = Task { @MainActor [weak self] in
            while Task.isCancelled == false {
                guard let self, pollGeneration == generation
                else { return }
                guard windowVisible,
                      showsOnboarding || selectedTab == .settings,
                      permissions.microphone != .granted
                      || permissions.accessibility != .trusted
                else { break }
                permissions.recheck()
                try? await clock.sleep(for: .seconds(1))
            }
            if self?.pollGeneration == generation {
                self?.pollingTask = nil
            }
        }
    }

    /// The title-bar text — "Set up Super Yap" while onboarding is
    /// showing, "Super Yap" otherwise (`docs/ui.md` "The window",
    /// "Onboarding").
    public var windowTitle: String {
        showsOnboarding ? String(localized: "Set up Super Yap") : String(localized: "Super Yap")
    }

    /// Marks onboarding dismissed for this session — called via
    /// `OnboardingViewModel.onDismiss` for both Skip and Continue.
    /// Re-shows the onboarding screen — the sample app's controls use it.
    public func replayOnboarding() {
        showsOnboarding = true
    }

    /// Dismisses onboarding and lands on the start tab (decision 0008).
    /// Inputs are resolved first — the grant that just landed must be
    /// seen, not a launch-time cache.
    public func onboardingDidFinish() {
        showsOnboarding = false
        permissions.recheck()
        refreshReadiness()
        applyStartTab()
        // The poll's scope changed — re-arm against the new surface.
        startPermissionPolling()
    }

    /// Window activation → re-read both permissions. A grant landing in
    /// System Settings flips the banners/dots on the next activation.
    /// Hidden/minimized windows do no work — the controller only calls
    /// this for a visible surface.
    public func onWindowActivated() {
        guard windowVisible else { return }
        permissions.recheck()
        refreshReadiness()
        // Fresh snapshots landed — re-arm the scoped poll in case a
        // grant is still missing (no-op while one is armed or out of
        // scope).
        startPermissionPolling()
    }

}
