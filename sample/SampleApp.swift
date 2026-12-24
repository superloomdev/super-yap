//
//  SampleApp.swift
//  Sample module: Runs the native sample.
//

import AppKit
import KeyboardShortcuts
import SwiftUI

/// The native sample app — the approval artifact for UI changes
/// (decision 0007). Runs the real UI over small sample services: no
/// microphone, Accessibility, network, or real model needed.
@main
@MainActor
struct SampleApp {

    /// The composition container — kept alive for the app's lifetime.
    static let composition = SampleComposition()
    /// Capture mode's run — `-capture <scenario>` (scripts/capture-ui.sh).
    static var captureRun: SampleCaptureRun?

    static func main() {
        NSApplication.shared.setActivationPolicy(.regular)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-release-capture") {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        if arguments.contains("-clean-upgrade") {
            runUpgradePreview(.choose)
            return
        }
        if arguments.contains("-clean-upgrade-failure") {
            runUpgradePreview(.failure)
            return
        }
        if arguments.contains("-clean-upgrade-blocked") {
            runUpgradePreview(.blocked)
            return
        }
        if arguments.contains("-clean-upgrade-permissions") {
            runUpgradePreview(.permissions)
            return
        }
        if let file = SampleBench.requestedFile {
            SampleBench.run(file: file)
        } else if let scenario = SampleCaptureScenario.requested {
            captureRun = SampleCaptureRun(scenario: scenario)
            captureRun?.start()
        } else {
            composition.start()
            composition.openRequestedWindowCapture()
        }
        NSApplication.shared.run()
    }

    /// Which upgrade alert the `-clean-upgrade*` arguments preview.
    private enum UpgradePreview {

        case choose, blocked, failure, permissions

    }

    /// Modal-only preview of the upgrade alerts — never starts the
    /// composition, touches home fixtures, or requests permissions.
    private static func runUpgradePreview(_ preview: UpgradePreview) {
        Task { @MainActor in
            NSApplication.shared.activate()
            switch preview {
            case .choose:
                while CleanUpgradePrompt.choose() == .clean {
                    if CleanUpgradePrompt.confirmClean() { break }
                }
            case .blocked:
                CleanUpgradePrompt.showOtherCopyRunning()
            case .failure:
                CleanUpgradePrompt.showFailure()
            case .permissions:
                CleanUpgradePrompt.showPermissionRepair()
            }
            NSApplication.shared.terminate(nil)
        }
        NSApplication.shared.run()
    }

}

/// Wires every sample seam into the real view models and controllers —
/// the same shape as `SuperYapApp`'s composition root.
@MainActor
final class SampleComposition {

    // The flippable seams — the controls window pokes these live.
    let permissions = SamplePermissions()
    let settings = SampleSettings()
    let hotkey = SampleHotkey()
    let capture = SampleCapture()
    let selector = SampleSelector()
    let store = SampleModelStore()
    let stats = SampleStats()
    let pasteboard = SamplePasteboard()
    let inserter = SampleInserter()
    let frontmost = SampleFrontmost()
    let launchAtLogin = SampleLaunchAtLogin()
    let appLanguage = SampleAppLanguage()
    let quitter = SampleQuitter()
    let reduceMotion = SampleReduceMotion()
    let windowProxy = SampleWindowProxy()

    var coordinator: DictationCoordinator?
    private var mainWindow: MainWindowController?
    private var windowViewModel: MainWindowViewModel?
    private var controlsWindow: NSWindow?
    private var indicator: IndicatorController?
    private var menuBar: MenuBarController?
    /// The desktop-mic launcher — its dot seeds the pill's unfold and
    /// reads the shared `showsFloatingMicButton` setting.
    private(set) var desktopMic: FloatingMicButton?
    /// The synthetic-speech loop started by the desktop mic — one
    /// active take at a time; a new take cancels the previous one.
    private var syntheticFeedTask: Task<Void, Never>?
    /// A desktop-mic press is inside preflight — the observation that
    /// starts the feed is already armed, so a second click is a no-op.
    private var desktopStartPending = false

    /// The pill's decision layer — the controls poke `hovered` here.
    var indicatorViewModel: IndicatorViewModel? {
        indicator?.viewModel
    }

    // MARK: - indicator preview switches (controls window)

    /// Which tail the waveform draws — persisted through the sample
    /// settings like the real picker, then the view model is nudged so
    /// the panel re-reads it (`SettingsProviding` is not observable).
    var tailStyle: IndicatorStyle = .liveWords {
        didSet {
            settings.indicatorStyle = tailStyle
            indicatorViewModel?.hovered = forceHover
        }
    }

    /// Pin the hover controls on/off — pokes `hovered` directly.
    var forceHover = false {
        didSet { indicatorViewModel?.hovered = forceHover }
    }

    /// Draw the `NSVisualEffectView` frost instead of Liquid Glass —
    /// rebuilding the indicator swaps its surfaces.
    var fallbackMaterial = false {
        didSet { rebuildIndicator() }
    }

    /// Sample only: the pill takes key focus when it appears so the
    /// glass shows its active look — rebuilding swaps the panel.
    var previewKeyWindow = false {
        didSet { rebuildIndicator() }
    }

    /// The controls' placement picker — writes through to the sample
    /// settings, then pokes the pill's hover preview; the launcher
    /// observes the setting itself.
    var indicatorPlacement: IndicatorPlacement = .top {
        didSet {
            settings.indicatorPlacement = indicatorPlacement
            indicatorViewModel?.hovered = forceHover
        }
    }

    /// Builds + shows the main window, indicator, menu bar, and controls.
    func start() {
        let coordinator = DictationCoordinator(
            hotkey: hotkey,
            capture: capture,
            engines: selector,
            inserter: inserter,
            permissions: permissions,
            stats: stats,
            frontmost: frontmost,
            sounds: SystemSoundPlayer(),
            recordings: RecordingStore(
                root: FileManager.default.temporaryDirectory
                    .appendingPathComponent("sy-sample-recordings")
            ),
            settings: settings,
            clock: SystemClock()
        )
        self.coordinator = coordinator
        coordinator.start()

        let statusBarViewModel = StatusBarViewModel(
            permissions: permissions,
            store: store,
            hotkey: hotkey,
            windowOpener: windowProxy
        )
        let windowViewModel = MainWindowViewModel(
            permissions: permissions,
            isReady: { statusBarViewModel.isReady },
            clock: SystemClock()
        )
        self.windowViewModel = windowViewModel

        let onboardingViewModel = OnboardingViewModel(
            permissions: permissions,
            store: store,
            settings: settings,
            hotkey: hotkey,
            language: appLanguage,
            onDismiss: { [weak self] in
                self?.windowViewModel?.onboardingDidFinish()
            }
        )

        let sampleRecordings = RecordingStore(
            root: FileManager.default.temporaryDirectory
                .appendingPathComponent("sy-sample-recordings")
        )
        let statsFeed = StatsFeed(
            stats: stats, clipboard: pasteboard, dictation: coordinator
        )
        let practice = PracticeViewModel(
            capture: capture,
            hotkey: hotkey,
            permissions: permissions
        )
        if CommandLine.arguments.contains("-release-capture") {
            practice.practiceText = "This is a sample sentence."
        }
        let systemInfo: any SystemInfoProviding = CommandLine.arguments.contains("-release-capture")
            ? SampleSystemInfo() : SystemInfoService()
        let contentView = MainWindowContent(
            settings: SettingsViewModel(
                settings: settings,
                hotkey: hotkey,
                launchAtLogin: launchAtLogin,
                language: appLanguage
            ),
            models: ModelsViewModel(store: store),
            history: HistoryViewModel(
                feed: statsFeed, clock: SystemClock(),
                stats: stats, recordings: sampleRecordings,
                dictation: coordinator, revealer: WorkspaceFileRevealer()
            ),
            permissions: PermissionsViewModel(permissions: permissions),
            overview: OverviewViewModel(
                marketingVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0",
                buildNumber: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0",
                systemInfo: systemInfo,
                finder: WorkspaceFinderRevealing(),
                settings: settings,
                store: store,
                clock: SystemClock(),
                appData: AppDataService(
                    directory: URL(fileURLWithPath: "/tmp/super-yap-sample")
                ),
                appReset: SampleAppReset(),
                quitter: quitter,
                statusBar: statusBarViewModel,
                windowOpener: windowProxy,
                modelsDirectory: store.installRoot.path
            ),
            practice: practice,
            onboarding: onboardingViewModel,
            statusBar: statusBarViewModel
        )

        let mainWindow = MainWindowController(
            viewModel: windowViewModel,
            content: contentView,
            activationPolicy: SampleActivationPolicy(),
            quitter: quitter
        )
        windowProxy.target = mainWindow
        self.mainWindow = mainWindow
        windowViewModel.applyStartTab()

        // The launcher observes the coordinator and the shared
        // settings — the menu badge, Settings row, and controls
        // toggle all write `showsFloatingMicButton`. It exists before
        // the first pill build so the panel's morph seam can point
        // at it.
        let desktopMic = FloatingMicButton(
            dictation: coordinator,
            settings: settings,
            reduceMotion: reduceMotion,
            fallback: { [weak self] in
                self?.fallbackMaterial ?? false
            },
            onStart: { [weak self] in
                self?.startDesktopTake()
            }
        )
        self.desktopMic = desktopMic
        desktopMic.start()

        rebuildIndicator()

        let menuBar = MenuBarController(
            viewModel: MenuBarViewModel(
                dictation: coordinator,
                feed: statsFeed,
                launchAtLogin: launchAtLogin,
                settings: settings,
                clipboard: pasteboard,
                inserter: inserter,
                windowOpener: windowProxy,
                quitter: quitter
            ),
            reduceMotion: reduceMotion,
            hotkey: hotkey
        )
        self.menuBar = menuBar
        menuBar.install()

        mainWindow.open()
        showControls()
    }

    /// Stops the current indicator and rebuilds it — the fallback
    /// material switch needs fresh surfaces. Re-applies the preview
    /// switches so a rebuilt pill looks like the one it replaced.
    private func rebuildIndicator() {
        guard let coordinator else { return }
        indicator?.stop()
        let indicator = IndicatorController(
            dictation: coordinator,
            settings: settings,
            reduceMotion: reduceMotion,
            onOpenSettings: { [weak self] in
                self?.mainWindow?.open(tab: .settings)
            },
            forceFallbackMaterial: fallbackMaterial,
            previewAsKeyWindow: previewKeyWindow
        )
        self.indicator = indicator
        indicator.configureFloatingMic(desktopMic)
        indicator.viewModel.hovered = forceHover
        indicator.start()
        // The launcher's hover circle uses the same surfaces — keep
        // it in step with a rebuilt pill.
        desktopMic?.refreshMaterial()
        desktopMic?.sync()
    }

    /// The SwiftUI "Sample controls" window.
    private func showControls() {
        let view = SampleControlsView(composition: self)
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        window.title = "Sample controls"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        controlsWindow = window
    }

    // MARK: - control pokes

    /// Applies a window-state preset — flips the seams the UI reads.
    func applyWindowState(_ state: SampleWindowState) {
        switch state {
        case .normal:
            permissions.microphone = .granted
            permissions.accessibility = .trusted
            store.statuses["parakeet-v3"] = .downloaded
            selector.engine.status = .downloaded
            inserter.targetChanged = false
        case .microphoneOff:
            permissions.microphone = .denied
        case .accessibilityOff:
            permissions.accessibility = .notTrusted
        case .modelNotDownloaded:
            store.statuses["parakeet-v3"] = .notDownloaded
            selector.engine.status = .notDownloaded
        case .downloading:
            store.statuses["parakeet-v3"] = .downloading(progress: 0.42)
            selector.engine.status = .downloading(progress: 0.42)
        case .needsRepair:
            store.statuses["parakeet-v3"] = .corrupted(reason: "size mismatch")
            selector.engine.status = .corrupted(reason: "size mismatch")
        case .checkingDownload:
            store.statuses["parakeet-v3"] = .downloading(progress: nil)
            selector.engine.status = .downloading(progress: nil)
        case .preparing:
            store.statuses["parakeet-v3"] = .preparing
            selector.engine.status = .preparing
        case .downloadFailed:
            store.statuses["parakeet-v3"] = .downloadFailed
            selector.engine.status = .downloadFailed
        case .preparationFailed:
            store.statuses["parakeet-v3"] = .preparationFailed
            selector.engine.status = .preparationFailed
        case .pasteTargetChanged:
            permissions.microphone = .granted
            permissions.accessibility = .trusted
            store.statuses["parakeet-v3"] = .downloaded
            selector.engine.status = .downloaded
            // The next sample take's captured destination never
            // matches — the inserter refuses the paste and the new
            // error copy shows.
            inserter.targetChanged = true
        }
        permissions.recheck()
        store.refreshStatuses()
        // Flip straight back to normal on .normal so repeated picks are cheap.
    }

    /// Reopens the window on the onboarding screen.
    func showOnboarding() {
        settings.hasCompletedOnboarding = false
        windowViewModel?.replayOnboarding()
        mainWindow?.open()
    }

    /// Shows the window on the start tab — the controls' "Reopen
    /// window" button, mirroring the app's Finder/Dock reopen path.
    func reopenWindow() {
        windowViewModel?.refreshStartTab()
        mainWindow?.open()
    }

    /// Window capture — `-window <tab>` opens the main window on that
    /// tab, hides the controls, and publishes the window id for
    /// `scripts/capture-ui.sh` (`screencapture -l`).
    func openRequestedWindowCapture() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "-window"),
              arguments.indices.contains(flag + 1),
              let mainWindow
        else { return }
        controlsWindow?.orderOut(nil)
        // `-state <preset>` applies a named window-state scenario first —
        // e.g. `-window settings -state downloadFailed`.
        if let index = arguments.firstIndex(of: "-state"),
           arguments.indices.contains(index + 1),
           let state = SampleWindowState.allCases.first(where: {
               String(describing: $0) == arguments[index + 1]
                   || $0.rawValue == arguments[index + 1]
           })
        {
            applyWindowState(state)
        }
        if arguments[flag + 1] == "onboarding" {
            if arguments.contains("-release-capture") {
                applyWindowState(.modelNotDownloaded)
            }
            showOnboarding()
        } else if let tab = WindowTab(rawValue: arguments[flag + 1]) {
            mainWindow.open(tab: tab)
        }
        if let index = arguments.firstIndex(of: "-scroll"),
           arguments.indices.contains(index + 1),
           let fraction = Double(arguments[index + 1])
        {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                Self.scroll(mainWindow.window.contentView, to: fraction)
            }
        }
        // `-closeAfter <s>` closes the window — the idle-cost check.
        if let index = arguments.firstIndex(of: "-closeAfter"),
           arguments.indices.contains(index + 1),
           let seconds = Double(arguments[index + 1])
        {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                mainWindow.close()
            }
        }
        let info = ["window": mainWindow.window.windowNumber]
        if let data = try? JSONSerialization.data(withJSONObject: info) {
            let path = ProcessInfo.processInfo.environment["SY_CAPTURE_METADATA"] ?? "/tmp/sy-window.json"
            try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
    }

    /// Scrolls the first scroll view under `view` to `fraction` of its
    /// height (0 = top, 1 = bottom).
    private static func scroll(_ view: NSView?, to fraction: Double) {
        guard let view else { return }
        if let scrollView = view as? NSScrollView, let document = scrollView.documentView {
            let maxY = max(0, document.bounds.height - scrollView.contentView.bounds.height)
            let y = document.isFlipped ? maxY * fraction : maxY * (1 - fraction)
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            return
        }
        for subview in view.subviews {
            scroll(subview, to: fraction)
        }
    }

    /// Feeds one 85 ms chunk of synthetic speech — syllable bursts with
    /// pauses so the waveform's 10 ms samples exercise the real pipeline.
    func feedSyntheticSpeech() {
        // 85 ms at 16 kHz = 1360 frames; a voiced burst for ~55 ms then
        // a pause — the pattern repeats per call.
        var samples = [Float](repeating: 0, count: 1360)
        let voiced = 880 // 55 ms
        for index in 0 ..< voiced {
            let envelope = sin(Double(index) / Double(voiced) * .pi)
            samples[index] = Float(sin(Double(index) * 0.35)) * Float(envelope) * 0.8
        }
        let sum = samples.reduce(0 as Float) { $0 + $1 * $1 }
        capture.feed(samples, rms: (sum / Float(samples.count)).squareRoot())
    }

    /// The desktop mic's click: the coordinator's direct start — the
    /// same preflight a hotkey press takes, no synthetic key events.
    /// The feed arms itself once the start lands; a blocked begin
    /// reaches its own entry guard and exits.
    func startDesktopTake() {
        guard let coordinator, coordinator.state == .idle,
              desktopStartPending == false else { return }
        desktopStartPending = true
        Task { [weak self, weak coordinator] in
            await coordinator?.requestStart()
            guard let self else { return }
            self.desktopStartPending = false
            self.startSyntheticFeedWhileListening()
        }
    }

    /// Feeds synthetic speech at the controls' 85 ms tick, only while
    /// the take is `.starting`/`.listening` — the loop ends the moment
    /// the take reaches `.working`, a result, or back at `.idle`, and
    /// a new take cancels a stale loop.
    private func startSyntheticFeedWhileListening() {
        syntheticFeedTask?.cancel()
        syntheticFeedTask = Task { [weak self] in
            while Task.isCancelled == false, let self {
                guard let state = self.coordinator?.state,
                      state == .starting || state == .listening else { return }
                try? await Task.sleep(for: .milliseconds(85))
                guard Task.isCancelled == false else { return }
                // Re-read after the wait — a take that ended mid-tick
                // must not get one more chunk.
                guard let state = self.coordinator?.state,
                      state == .starting || state == .listening else { return }
                self.feedSyntheticSpeech()
            }
        }
    }

    /// Fires the menu-bar mark's ripple — the controls' preview
    /// button (plan 013 WP2).
    func previewMenuBarHover() {
        menuBar?.previewMenuBarHover()
    }

    /// Re-reads the Reduce Motion seam where it is not observable —
    /// the pill's animator and the mic's reveal/return timings.
    func refreshMotionSensitiveViews() {
        indicatorViewModel?.hovered = forceHover
        desktopMic?.sync()
        menuBar?.refreshMotion()
    }

    /// Feeds one 85 ms chunk of near-silence — amplitude 0.002 noise so
    /// the quiet line runs past its width cap for review.
    func feedSilence() {
        var samples = [Float](repeating: 0, count: 1360)
        for index in 0 ..< samples.count {
            samples[index] = Float(sin(Double(index) * 0.9)) * 0.002
        }
        let sum = samples.reduce(0 as Float) { $0 + $1 * $1 }
        capture.feed(samples, rms: (sum / Float(samples.count)).squareRoot())
    }

}

/// The window-state presets the picker offers.
enum SampleWindowState: String, CaseIterable, Identifiable {

    case normal = "Normal"
    case microphoneOff = "Microphone off"
    case accessibilityOff = "Accessibility off"
    case modelNotDownloaded = "Model not downloaded"
    case downloading = "Downloading 42%"
    case checkingDownload = "Checking download"
    case preparing = "Preparing model"
    case downloadFailed = "Download failed"
    case preparationFailed = "Preparation failed"
    case pasteTargetChanged = "Paste target changed"
    case needsRepair = "Needs repair"

    var id: String {
        rawValue
    }

}
