//
//  SuperYapApp.swift
//  Application entry point — pure AppKit `@main`.
//

import AppKit

/// Application entry point — pure AppKit `@main`.
///
/// The app is a menu-bar citizen (`LSUIElement`, `.accessory` activation
/// policy): no Dock icon, no default scene. Every module is constructed
/// and injected here — the composition root is the only place concrete
/// types are assembled (`docs/architecture.md`).
@main
struct SuperYapMain {

    /// Boots NSApplication with the composition delegate.
    static func main() {
        guard SmokeLaunch.allowsCurrentProcess() else { return }
        let app = NSApplication.shared
        let delegate = AppComposition()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

}

/// `SettingsService` already implements the storage the store needs —
/// this conformance is marker-only (`docs/models.md`: models cannot see
/// `core/settings`, so the seam lives in the store layer).
extension SettingsService: ActiveModelStoring {}

/// Late-bound `WindowOpening` — the view models that trigger "open the
/// window" (Home banners, menu commands) are built *before* the
/// `MainWindowController` that implements it. The proxy forwards once its
/// target is wired during composition.
@MainActor
final class WindowOpeningProxy: WindowOpening {

    /// The real controller, assigned after it is constructed.
    var target: (any WindowOpening)?

    /// Forwards to the wired target; a no-op before then.
    func open(tab: WindowTab) {
        target?.open(tab: tab)
    }

}

/// Relaunch for the Language picker — a second instance opens, then
/// this one quits through the standard terminator (`docs/flows.md`).
@MainActor private func relaunchNow() {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.createsNewApplicationInstance = true
    NSWorkspace.shared.openApplication(
        at: Bundle.main.bundleURL, configuration: configuration
    )
    NSApp.terminate(nil)
}

/// The core services every surface shares — built once, injected
/// everywhere. Grouped so the composition builders stay small.
@MainActor
struct CoreServices {

    /// `settings.json`-backed settings (`SettingsProviding` +
    /// `ActiveModelStoring`).
    let settings: SettingsService
    /// Microphone + Accessibility status/requests/deep links.
    let permissions: PermissionService
    /// Frontmost-app snapshot at recording start (the paste target).
    let frontmost: FrontmostAppService
    /// SMAppService wrapper.
    let launchAtLogin: LaunchAtLoginService
    let appLanguage = AppLanguageService()
    /// Real clock for all timing.
    let clock: SystemClock
    /// Global toggle hotkey + Escape monitor.
    let hotkey: HotkeyService
    /// Kept-take WAV store under `recordings/`.
    let recordings: RecordingStore
    /// Microphone capture for dictation.
    let capture: AudioCaptureService
    /// Pasteboard read/write/restore.
    let pasteboard: SystemPasteboard
    /// Clipboard-paste inserter honoring the clipboard setting.
    let inserter: TextInserter
    /// `stats.json`/`history.json`-backed stats.
    let stats: StatsStore

}

/// The composition root: builds every module, injects them through their
/// protocols, and starts the app (`docs/architecture.md` — `app/` is
/// composition-only).
@MainActor
final class AppComposition: NSObject, NSApplicationDelegate {

    /// Retained so the delegate isn't deallocated while the app runs.
    private var coordinator: DictationCoordinator?
    private var indicator: (any IndicatorPresenting)?
    private var floatingMic: FloatingMicButton?
    private var menuBar: (any MenuBarControlling)?

    /// Captured once `buildSurfaces` runs so the deferred menu-bar
    /// install (after onboarding) has its injections.
    private struct MenuBarDeps {

        let core: CoreServices
        let coordinator: DictationCoordinator
        let proxy: WindowOpeningProxy
        let quitter: any ApplicationQuitting
        let statsFeed: StatsFeed

    }

    private var menuBarDeps: MenuBarDeps?
    private var statsFeed: StatsFeed?
    private var mainWindow: (any MainWindowControlling)?
    private var windowViewModel: MainWindowViewModel?

    /// Assembles the module graph and starts the app.
    func applicationDidFinishLaunching(_: Notification) {
        // The app doubles as the test host: when a test bundle is injected
        // the real composition must not run — no Carbon hotkey registration,
        // status items, windows, or permission prompts inside the runner.
        guard ProcessInfo.processInfo.environment["XCTestBundlePath"] == nil else {
            return
        }

        // The upgrade decision runs before any store opens — a clean
        // choice wins on untouched stats, settings, and recordings.
        guard CleanUpgradeLaunch.proceed(directory: Self.applicationSupportDirectory())
        else {
            NSApp.terminate(nil)
            return
        }

        let core = buildCore()
        let modelStore = buildModels(settings: core.settings)
        let engineSelector = EngineSelector(store: modelStore)
        // The store owns the one ready state: a verified install warms
        // the engine now and after every successful install/replacement,
        // and a removal drops the cached engine (`docs/models.md`).
        modelStore.configurePreparation(
            prepare: { [weak engineSelector] model in
                guard let engineSelector else {
                    throw TranscriptionError.notPrepared
                }
                try await engineSelector.engine(for: model).prepare { _ in }
            },
            invalidate: { [weak engineSelector] model in
                engineSelector?.invalidate(model)
            }
        )
        let coordinator = buildDictation(
            core: core, engines: engineSelector, recordings: core.recordings
        )
        reconcileRecordings(stats: core.stats, recordings: core.recordings)
        // A sleeping Mac ends the take like auto-stop (`docs/edge-cases.md`).
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil, queue: nil
        ) { _ in
            Task { @MainActor in coordinator.stopForSystemSleep() }
        }
        let windowProxy = WindowOpeningProxy()
        let quitter = SystemApplicationQuitter()
        let mainWindow = buildWindow(
            core: core, store: modelStore,
            window: WindowWiring(
                proxy: windowProxy, quitter: quitter, coordinator: coordinator
            )
        )
        MainMenu.install { @MainActor in
            mainWindow.open(tab: .overview)
        }
        buildSurfaces(
            core: core, coordinator: coordinator, proxy: windowProxy,
            quitter: quitter
        )

        // First run: open the window so onboarding is on screen.
        if windowViewModel?.showsOnboarding == true {
            mainWindow.open()
        }
        // Every launch cleans its own past: unregister stale copies of
        // the app (ad-hoc rebuilds leave dead binaries everywhere —
        // `StaleCopies` doc). Detached so lsregister never stalls boot.
        let staleCopies: any StaleCopyCleaning = StaleCopiesService()
        Task.detached(priority: .utility) {
            await staleCopies.cleanStaleCopies()
        }
    }

    /// Finder/Dock relaunch of the already-running app — shows the
    /// window on the start tab (decision 0008: no explicit target, so
    /// the rule applies).
    func applicationShouldHandleReopen(
        _: NSApplication, hasVisibleWindows _: Bool
    ) -> Bool {
        // Re-activation keeps the user's tab — only an auto pick the
        // rule still owns gets re-evaluated (`docs/ui.md` "Start tab").
        windowViewModel?.refreshStartTab()
        mainWindow?.open()
        return true
    }

    /// Quit — stop the always-on surfaces' UI work (panels, timers,
    /// observers). Dictation state is already torn down by the
    /// coordinator's own termination hooks.
    func applicationWillTerminate(_: Notification) {
        indicator?.stop()
        floatingMic?.stop()
        menuBar?.remove()
    }

    // MARK: - builders

    /// Core services — constructed once, shared by every surface.
    private func buildCore() -> CoreServices {
        let settings = SettingsService()
        // One shared instance — every surface (TextInserter's pre-paste
        // recheck included) sees the same live permission state.
        let permissions = PermissionService()
        // One shared snapshot source — the inserter's target check and
        // the coordinator's latch read the same frontmost app.
        let frontmost = FrontmostAppService()
        return CoreServices(
            settings: settings,
            permissions: permissions,
            frontmost: frontmost,
            launchAtLogin: LaunchAtLoginService(),
            clock: SystemClock(),
            hotkey: HotkeyService(settings: settings),
            recordings: RecordingStore(),
            capture: AudioCaptureService(),
            pasteboard: SystemPasteboard(),
            inserter: TextInserter(
                settings: settings,
                permissions: permissions,
                frontmost: frontmost
            ),
            stats: StatsStore(
                directory: Self.applicationSupportDirectory(),
                clock: SystemStatsClock()
            )
        )
    }

    /// The model store — parakeet installs engine-managed under
    /// `models/parakeet/`, matching `ModelStore.fileURL(for:)`.
    private func buildModels(settings: SettingsService) -> ModelStore {
        let installRoot = ModelStore.defaultInstallRoot()
        return ModelStore(
            installRoot: installRoot,
            activeModelStore: settings,
            engineDownloader: ParakeetModelDownload(
                modelDirectory: installRoot.appendingPathComponent(
                    "parakeet", isDirectory: true
                )
            )
        )
    }

    /// The sole orchestrator, wired to every collaborator.
    private func buildStatusBar(
        core: CoreServices, store: ModelStore, proxy: any WindowOpening
    ) -> StatusBarViewModel {
        StatusBarViewModel(
            permissions: core.permissions, store: store,
            hotkey: core.hotkey, windowOpener: proxy
        )
    }

    private func buildHistory(
        core: CoreServices, feed: StatsFeed,
        recordings: any RecordingStoring, dictation: any DictationCoordinating
    ) -> HistoryViewModel {
        HistoryViewModel(
            feed: feed, clock: core.clock, stats: core.stats,
            recordings: recordings, dictation: dictation,
            revealer: WorkspaceFileRevealer()
        )
    }

    private func buildDictation(
        core: CoreServices,
        engines: EngineSelector,
        recordings: any RecordingStoring
    ) -> DictationCoordinator {
        let coordinator = DictationCoordinator(
            hotkey: core.hotkey,
            capture: core.capture,
            engines: engines,
            inserter: core.inserter,
            permissions: core.permissions,
            stats: core.stats,
            frontmost: core.frontmost,
            sounds: SystemSoundPlayer(),
            recordings: recordings,
            settings: core.settings,
            clock: core.clock
        )
        self.coordinator = coordinator
        coordinator.start()
        return coordinator
    }

    /// The single window: four tabs + onboarding, plus the open-window
    /// proxy target.
    /// The shared window-facing collaborators — bundled to stay under
    /// the parameter limit.
    private struct WindowWiring {

        let proxy: WindowOpeningProxy
        let quitter: any ApplicationQuitting
        let coordinator: DictationCoordinator

    }

    private func buildWindow(
        core: CoreServices,
        store: ModelStore,
        window wiring: WindowWiring
    ) -> MainWindowController {
        let (proxy, quitter) = (wiring.proxy, wiring.quitter)
        // Built first — its `isReady` feeds the start-tab rule.
        let statusBarViewModel = buildStatusBar(
            core: core, store: store, proxy: proxy
        )
        let windowViewModel = MainWindowViewModel(
            permissions: core.permissions, isReady: { statusBarViewModel.isReady },
            refreshReadiness: { [weak store] in store?.refreshStatuses() },
            clock: core.clock
        )
        self.windowViewModel = windowViewModel
        let onboardingViewModel = buildOnboarding(
            core: core, store: store,
            onDismiss: { [weak self] in
                windowViewModel.onboardingDidFinish()
                self?.installMenuBarIfNeeded()
            }
        )
        // The one observable stats surface (`docs/architecture.md`).
        let statsFeed = StatsFeed(
            stats: core.stats,
            clipboard: core.pasteboard,
            dictation: wiring.coordinator
        )
        self.statsFeed = statsFeed
        let contentView = MainWindowContent(
            settings: SettingsViewModel(
                settings: core.settings,
                hotkey: core.hotkey,
                launchAtLogin: core.launchAtLogin,
                language: core.appLanguage,
                relaunch: { relaunchNow() }
            ),
            models: ModelsViewModel(store: store),
            history: buildHistory(
                core: core, feed: statsFeed,
                recordings: core.recordings, dictation: wiring.coordinator
            ),
            permissions: PermissionsViewModel(
                permissions: core.permissions
            ),
            overview: buildOverviewViewModel(
                core: core, store: store,
                wiring: wiring, statusBar: statusBarViewModel
            ),
            practice: PracticeViewModel(
                capture: AudioCaptureService(),
                hotkey: core.hotkey,
                permissions: core.permissions
            ),
            onboarding: onboardingViewModel,
            statusBar: statusBarViewModel
        )
        let mainWindow = MainWindowController(
            viewModel: windowViewModel,
            content: contentView,
            activationPolicy: SystemActivationPolicy(),
            quitter: quitter
        )
        proxy.target = mainWindow
        self.mainWindow = mainWindow
        return mainWindow
    }

    /// The Overview tab's view model — bundle version strings, the live
    /// system-info/app-data seams, the selected engine for the loaded
    /// qualifier, the status line's inputs (`docs/ui.md` "Overview
    /// tab").
    private func buildOverviewViewModel(
        core: CoreServices,
        store: ModelStore,
        wiring: WindowWiring,
        statusBar: StatusBarViewModel
    ) -> OverviewViewModel {
        let (marketingVersion, buildNumber) = Self.versionStrings()
        return OverviewViewModel(
            marketingVersion: marketingVersion,
            buildNumber: buildNumber,
            systemInfo: SystemInfoService(),
            finder: WorkspaceFinderRevealing(),
            settings: core.settings,
            store: store,
            clock: core.clock,
            appData: AppDataService(
                directory: Self.applicationSupportDirectory()
            ),
            appReset: SystemAppReset(
                dataFolder: Self.applicationSupportDirectory(),
                bundleIdentifier: Bundle.main.bundleIdentifier
                    ?? "co.superloom.superyap",
                bundleURL: Bundle.main.bundleURL
            ),
            quitter: wiring.quitter,
            statusBar: statusBar,
            windowOpener: wiring.proxy,
            modelsDirectory: store.installRoot.path
        )
    }

    /// The two always-on surfaces — the dictation indicator and the menu
    /// bar item — built and started.
    private func buildSurfaces(
        core: CoreServices,
        coordinator: DictationCoordinator,
        proxy: WindowOpeningProxy,
        quitter: any ApplicationQuitting
    ) {
        // The launcher exists before the indicator attaches so the
        // panel's morph seam can point at it; it observes the
        // coordinator and the shared setting, staying hidden while
        // disabled or under Hidden placement.
        let floatingMic = FloatingMicButton(
            dictation: coordinator,
            settings: core.settings,
            reduceMotion: ReduceMotion(),
            fallback: { false },
            onStart: { [weak coordinator] in
                Task { await coordinator?.requestStart() }
            }
        )
        self.floatingMic = floatingMic
        let indicator = IndicatorController(
            dictation: coordinator,
            settings: core.settings,
            onOpenSettings: {
                proxy.open(tab: .settings)
            }
        )
        indicator.configureFloatingMic(floatingMic)
        indicator.start()
        self.indicator = indicator
        guard let statsFeed else { return }
        menuBarDeps = MenuBarDeps(
            core: core, coordinator: coordinator, proxy: proxy,
            quitter: quitter, statsFeed: statsFeed
        )

        // The menu bar appears only once onboarding is done — while it
        // shows, the window (with a quit-on-close delegate) is the app.
        if windowViewModel?.showsOnboarding == false {
            installMenuBarIfNeeded()
        }
    }

    /// Constructor + `install()` for the status item — deferred while
    /// onboarding shows (`docs/permissions.md` "Onboarding"), installed
    /// at launch otherwise or when `onDismiss` fires.
    private func installMenuBarIfNeeded() {
        guard menuBar == nil, let deps = menuBarDeps else { return }
        // The real-app entry: the launcher observes once onboarding is
        // done, alongside the always-on menu bar.
        floatingMic?.start()
        let menuBar = MenuBarController(
            viewModel: MenuBarViewModel(
                dictation: deps.coordinator,
                feed: deps.statsFeed,
                launchAtLogin: deps.core.launchAtLogin,
                settings: deps.core.settings,
                clipboard: deps.core.pasteboard,
                inserter: deps.core.inserter,
                windowOpener: deps.proxy,
                quitter: deps.quitter
            ),
            reduceMotion: ReduceMotion(),
            hotkey: deps.core.hotkey
        )
        menuBar.install()
        self.menuBar = menuBar
    }

    /// The first-run screen's view model.
    private func buildOnboarding(
        core: CoreServices, store: ModelStore,
        onDismiss: @escaping @MainActor () -> Void
    ) -> OnboardingViewModel {
        OnboardingViewModel(
            permissions: core.permissions,
            store: store,
            settings: core.settings,
            hotkey: core.hotkey,
            language: core.appLanguage,
            onDismiss: onDismiss
        )
    }

    /// `~/Library/Application Support/SuperYap` — the parent of
    /// `models/`; `stats.json`/`history.json` live beside it per
    /// `docs/architecture.md`.
    private static func applicationSupportDirectory() -> URL {
        ModelStore.defaultInstallRoot().deletingLastPathComponent()
    }

    /// Marketing version + build number from the bundle for the Overview tab.
    private static func versionStrings() -> (String, String) {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return (version, build)
    }

}

/// Launch reconciliation — files without History rows get recovered,
/// audio rows without files get removed (`docs/flows.md`).
private func reconcileRecordings(
    stats: any StatsRecording, recordings: any RecordingStoring
) {
    let plan = RecordingReconciler.reconcile(
        recordings: recordings.list(), history: stats.recent
    )
    for take in plan.recover {
        let evicted = stats.recordRecovered(
            id: take.id, date: take.date, duration: take.duration
        )
        for id in evicted {
            try? recordings.delete(id: id)
        }
    }
    for id in plan.removeEntries {
        stats.remove(id: id)
    }
}
