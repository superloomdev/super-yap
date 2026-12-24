//
//  OverviewViewModel.swift
//  Main window module: The Overview status line's three states (decision 0008).
//

import Foundation
import Observation
import os

/// The Overview status line's three states (decision 0008).
public enum OverviewStatus: Equatable, Sendable {

    /// Every surface ready — "Great, everything is working."
    case ready
    /// Downloading/preparing — "Getting ready: … is downloading."
    case gettingReady
    /// Something needs fixing — "Something needs your attention." +
    /// Open Settings.
    case needsAttention

}

/// All decision logic for the Overview tab — hero identity, the live
/// status line, the privacy card, "This Mac" facts, "How it works"
/// facts, and the Models-folder reveal (`docs/ui.md` "Overview tab",
/// decision 0008).
@MainActor
@Observable
public final class OverviewViewModel {

    /// One label→value fact row in the This Mac / How it works sections.
    public struct FactRow: Equatable, Sendable {

        /// Left-column label, e.g. "Chip".
        public let label: String
        /// Right-column value, e.g. "Apple M4 Max".
        public let value: String
        /// `.fact` renders the value regular; `.explanation` renders it
        /// italic + secondary (`docs/copy.md` "Typography").
        public var isExplanation = false
        /// An italic qualifier line under the value ("Memory used").
        public var qualifier: String?

        /// Creates a fact row.
        public init(
            label: String,
            value: String,
            isExplanation: Bool = false,
            qualifier: String? = nil
        ) {
            self.label = label
            self.value = value
            self.isExplanation = isExplanation
            self.qualifier = qualifier
        }

    }

    /// Marketing version, e.g. `1.0.0` — injected; the composition root
    /// reads `Bundle.main` so the VM stays free of bundle access.
    public let marketingVersion: String
    /// Build number, e.g. `42` — injected for the same reason.
    public let buildNumber: String
    private let systemInfo: any SystemInfoProviding
    private let finder: any FinderRevealing
    private let settings: any SettingsProviding
    private let store: any ModelManaging
    private let clock: any Clocking
    private let appData: any AppDataManaging
    private let appReset: any AppResetting

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "main-window"
    )
    private let quitter: any ApplicationQuitting
    private let statusBar: StatusBarViewModel
    private let windowOpener: any WindowOpening
    private let modelsDirectory: String
    private let timings: DictationTimings

    /// Creates the view model.
    /// - Parameters:
    ///   - store: the model store behind the Engine section's Model row
    ///     and the "model is loaded" memory qualifier — verified *and*
    ///     prepared, never a possibly-stale cached engine.
    ///   - clock: the injected clock behind the 2-second live refresh.
    ///   - appData: the data folder behind "Remove All Data…".
    ///   - quitter: terminates the app after the data folder is gone.
    ///   - modelsDirectory: the store's install root for the Models-folder
    ///     row and reveal action.
    ///   - timings: the coordinator's constants — the utterance/safety
    ///     rows are generated from these, not retyped.
    public init(
        marketingVersion: String,
        buildNumber: String,
        systemInfo: any SystemInfoProviding,
        finder: any FinderRevealing,
        settings: any SettingsProviding,
        store: any ModelManaging,
        clock: any Clocking = SystemClock(),
        appData: any AppDataManaging,
        appReset: any AppResetting,
        quitter: any ApplicationQuitting,
        statusBar: StatusBarViewModel,
        windowOpener: any WindowOpening,
        modelsDirectory: String,
        timings: DictationTimings = .init()
    ) {
        self.marketingVersion = marketingVersion
        self.buildNumber = buildNumber
        self.systemInfo = systemInfo
        self.finder = finder
        self.settings = settings
        self.store = store
        self.clock = clock
        self.appData = appData
        self.appReset = appReset
        self.quitter = quitter
        self.statusBar = statusBar
        self.windowOpener = windowOpener
        self.modelsDirectory = modelsDirectory
        self.timings = timings
        // Honest initial values — the engine reads as not loaded until
        // the first refresh tick proves otherwise (`docs/ui.md`).
        superYapMemoryText = Self.byteText(
            systemInfo.appMemoryFootprint(), style: .memory
        ) + String(localized: ", model not loaded")
        superYapDiskText = Self.byteText(appData.sizeOnDisk(), style: .file)
    }

    // MARK: - Hero

    /// True only when Overview is selected in the visible, key main window.
    var isHeroActive = false

    /// The public product name (`docs/decisions/0002`).
    public var appName: String {
        String(localized: "Super Yap")
    }

    /// `"Version 1.0.2 (build 24)"` with real values.
    public var versionText: String {
        String(localized: "Version \(marketingVersion) (build \(buildNumber))")
    }

    /// The license line.
    public var licenseText: String {
        String(localized: "MIT License")
    }

    /// The project GitHub link (`docs/ui.md`). Optional by construction —
    /// no force-unwrap; the constant is known-good so it is never `nil`
    /// in practice.
    public var repositoryURL: URL? {
        URL(string: "https://github.com/superloomdev/super-yap")
    }

    // MARK: - Status line

    /// The status-line state, read off the shared status bar: all green
    /// → `ready`; no amber item and the model is in-flight →
    /// `gettingReady`; any amber item → `needsAttention` (decision
    /// 0008). Ordering matters — amber wins over busy.
    public var status: OverviewStatus {
        let items = statusBar.items
        if items.allSatisfy({ $0.tint == .green }) {
            return .ready
        }
        if items.contains(where: { $0.tint == .amber }) == false {
            return .gettingReady
        }
        return .needsAttention
    }

    /// The status line's verb for `gettingReady` — the shared model
    /// item's own title, so the Overview never invents a phase the
    /// status bar isn't showing (`docs/models.md`).
    public var gettingReadyText: String {
        statusBar.items.first(where: { $0.kind == .model })?.title
            ?? ModelCopy.preparing(ModelCatalog.defaultModel)
    }

    /// "Open Settings" on the status line — an explicit destination
    /// (decision 0008).
    public func openSettings() {
        windowOpener.open(tab: .settings)
    }

    // MARK: - Privacy card

    /// The card's bold headline.
    public var privacyTitle: String {
        String(localized: "Everything runs on this Mac.")
    }

    /// The card's body line.
    public var privacyBody: String {
        String(localized: "Audio and transcripts never leave your Mac.")
            + String(localized: " There is no account, no server, no telemetry.")
    }

    /// One privacy tag chip — symbol + caption (`docs/ui.md` "Overview tab").
    public struct PrivacyTag: Equatable, Sendable {

        /// SF Symbol name.
        public let symbol: String
        /// Chip caption.
        public let title: String

    }

    /// The three tag chips under the card.
    public var privacyTags: [PrivacyTag] {
        [
            PrivacyTag(symbol: "person.crop.circle.badge.xmark", title: String(localized: "No sign-up required")),
            PrivacyTag(symbol: "wifi.slash", title: String(localized: "Nothing sent to the internet")),
            PrivacyTag(symbol: "eye.slash", title: String(localized: "No analytics or tracking"))
        ]
    }

    // MARK: - This Mac

    /// Live "Super Yap memory" text — "<X> while the model is
    /// loaded" when the model is installed and the engine holds it,
    /// "<X>, model not loaded" otherwise (`docs/ui.md` "This Mac").
    /// Refreshed by `startObserving()`.
    public private(set) var superYapMemoryText = ""

    /// Live "Super Yap on disk" text — the app-data folder's size in
    /// file-style formatting. Refreshed by `startObserving()`.
    public private(set) var superYapDiskText = ""

    /// The observation task driving the 2-second refresh; `nil` while
    /// About is off-screen.
    private var observationTask: Task<Void, Never>?
    /// Whether the view last asked for the live refresh — survives a
    /// window-level suspend (minimize), so deminiaturize restores the
    /// loop only when the visible-and-expanded view wanted it.
    private var wantsLiveRows = false

    /// Chip / Memory / macOS / Super Yap memory / Super Yap on disk
    /// — static facts from `SystemInfoProviding`, live values from the
    /// refresh loop (`docs/ui.md` "Overview tab · This Mac").
    public var thisMacRows: [FactRow] {
        let info = systemInfo.info
        return [
            FactRow(label: String(localized: "Chip"), value: info.chip),
            FactRow(label: String(localized: "Memory"), value: info.memory),
            FactRow(label: String(localized: "macOS"), value: info.macOS),
            FactRow(
                label: String(localized: "Memory used"),
                value: superYapMemoryText,
                qualifier: String(localized: "The speech recognition model runs on the Neural Engine")
            ),
            FactRow(label: String(localized: "Disk used"), value: superYapDiskText)
        ]
    }

    // MARK: - Engine

    /// Model / Runs on / Requires — the engine-facts section
    /// (`docs/ui.md` "Overview tab", decision 0005 §4). The Model value
    /// reflects the store's status so the row stays truthful.
    public var engineRows: [FactRow] {
        let model = ModelCatalog.defaultModel
        let installed = store.status(of: model) == .downloaded
        return [
            FactRow(
                label: String(localized: "Model"),
                value: "\(model.displayName) · \(installed ? String(localized: "Installed") : String(localized: "Not downloaded"))"
            ),
            FactRow(
                label: String(localized: "Runs on"),
                value: String(localized: "Core ML on the Apple Neural Engine"),
                isExplanation: true
            ),
            FactRow(
                label: String(localized: "Requires"),
                value: String(localized: "Apple Silicon (M1 or later), macOS 14 or later")
            )
        ]
    }

    /// The installed model's display name — "Parakeet v3".
    public var modelDisplayName: String {
        ModelCatalog.defaultModel.displayName
    }

    /// The privacy note for the model shown in Speech recognition.
    var modelPrivacyNote: String? {
        ModelCopy.privacyNote(ModelCatalog.defaultModel)
    }

    /// The supported language names — one capsule each (`docs/ui.md`
    /// "About · Speech recognition").
    public var languages: [String] {
        ModelCatalog.defaultModel.languages
    }

    /// The Clipboard value under Limits — "Restored after paste" or
    /// "Kept on clipboard after paste" from the setting.
    public var clipboardAfterText: String {
        settings.leaveTranscriptOnClipboard
            ? String(localized: "Kept on clipboard after paste")
            : String(localized: "Restored after paste")
    }

    /// The Languages row value — "25, detected automatically: English,
    /// …" from the catalog's fact list, English first (`docs/ui.md`).
    public var languagesText: String {
        let languages = ModelCatalog.defaultModel.languages
        return String(localized: "\(languages.count), detected automatically: \(languages.joined(separator: ", "))")
    }

    // MARK: - How it works

    /// The fixed-fact rows (`docs/ui.md`), generated from code constants —
    /// `0.5 s`, `60 min`, and the models path can never drift.
    public var howItWorksRows: [FactRow] {
        [
            FactRow(
                label: "Hotkey",
                value: "Toggle: press to start, press again to stop",
                isExplanation: true
            ),
            FactRow(
                label: "Minimum utterance",
                value: "\(Self.secondsText(timings.minimumUtterance)) s"
            ),
            FactRow(
                label: "Maximum dictation",
                value: "60 minutes",
                isExplanation: true
            ),
            FactRow(label: "Languages", value: languagesText),
            FactRow(label: "Audio input", value: "System default"),
            FactRow(
                label: "Clipboard",
                value: clipboardText,
                isExplanation: true
            ),
            FactRow(label: "Models folder", value: modelsPathDisplay),
            FactRow(
                label: "Security",
                value: "Hardened Runtime on, App Sandbox off (so it can paste)",
                isExplanation: true
            )
        ]
    }

    /// The clipboard row reflects the real setting — the row must never
    /// claim a restore the user turned off.
    private var clipboardText: String {
        settings.leaveTranscriptOnClipboard
            ? "Kept on clipboard after paste"
            : "Restored after paste"
    }

    /// `~/Library/Application Support/SuperYap/models` — the `~`
    /// abbreviation the spec renders.
    public var modelsPathDisplay: String {
        Self.displayPath(modelsDirectory)
    }

    /// `~/Library/Application Support/SuperYap/recordings` — kept
    /// takes until transcribed.
    public var recordingsPathDisplay: String {
        Self.displayPath(recordingsDirectory)
    }

    /// The kept-takes root under the app's data folder.
    private var recordingsDirectory: String {
        URL(fileURLWithPath: modelsDirectory, isDirectory: true)
            .deletingLastPathComponent()
            .appendingPathComponent("recordings").path
    }

    /// `~/Library/Application Support/SuperYap` — the data folder the
    /// Uninstall row and the Remove All Data confirmation name.
    public var dataFolderDisplay: String {
        Self.displayPath(
            URL(fileURLWithPath: modelsDirectory, isDirectory: true)
                .deletingLastPathComponent().path
        )
    }

    /// Starts the 2-second live refresh for the memory/disk rows —
    /// called from the view's `onAppear`. Idempotent: a running loop is
    /// kept. Each tick re-reads the real footprint, the data-folder
    /// size, and the engine's loaded state.
    public func startObserving() {
        guard observationTask == nil else { return }
        observationTask = Task { @MainActor [weak self] in
            while Task.isCancelled == false {
                await self?.refreshLiveRows()
                try? await self?.clock.sleep(for: .seconds(2))
            }
        }
    }

    /// Stops the refresh — called from `onDisappear`.
    public func stopObserving() {
        observationTask?.cancel()
        observationTask = nil
    }

    /// The view's visibility+expansion → the live refresh: memory/disk
    /// rows tick only while Overview is visible **and** Show More is
    /// expanded (decision 0008).
    public func updateObserving(expanded: Bool, visible: Bool) {
        wantsLiveRows = expanded && visible
        if wantsLiveRows {
            startObserving()
        } else {
            stopObserving()
        }
    }

    /// Restores the loop after a window-level suspend — the
    /// controller's deminiaturize hook. A collapsed or off-tab
    /// Overview never restarted: only a view-requested refresh comes
    /// back.
    public func resumeWindowObservation() {
        guard wantsLiveRows else { return }
        startObserving()
    }

    /// One refresh tick: reads `appMemoryFootprint()` +
    /// `sizeOnDisk()` and formats both rows (`docs/ui.md` "This Mac").
    /// The qualifier reads the store's ready state — verified and
    /// prepared — not a possibly-stale cached engine.
    private func refreshLiveRows() async {
        let memory = Self.byteText(systemInfo.appMemoryFootprint(), style: .memory)
        let loaded = store.status(of: ModelCatalog.defaultModel) == .downloaded
        superYapMemoryText = loaded
            ? "\(memory) while the model is loaded"
            : "\(memory), model not loaded"
        superYapDiskText = Self.byteText(appData.sizeOnDisk(), style: .file)
    }

    /// Byte formatting via `ByteCountFormatter` — `.memory` style for the
    /// memory row ("1.2 GB"), `.file` for the on-disk row (`docs/ui.md`).
    static func byteText(_ bytes: UInt64, style: ByteCountFormatter.CountStyle) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = style
        return formatter.string(fromByteCount: Int64(bytes))
    }

    /// The "Show in Finder" action on the Models-folder row.
    public func showInFinder() {
        finder.reveal(modelsDirectory)
    }

    /// The "Show in Finder" action on the Recordings-folder row —
    /// creates the folder when no take has been kept yet.
    public func showRecordingsInFinder() {
        try? FileManager.default.createDirectory(
            atPath: recordingsDirectory, withIntermediateDirectories: true
        )
        finder.reveal(recordingsDirectory)
    }

    /// Which destructive action's step failed — the alert's detail
    /// (`docs/ui.md` "About · Storage").
    public var resetError: String?

    /// "Reset Super Yap…": delete the data folder, clear the app's
    /// defaults + the KeyboardShortcuts entries, then relaunch fresh —
    /// the app stays installed and lands in onboarding
    /// (`docs/ui.md` "About · Storage"). A failure in any step leaves
    /// the app running and names the step.
    public func resetSuperYap() {
        do {
            try appReset.deleteDataFolder()
            try appReset.clearDefaults()
            try appReset.relaunch()
            quitter.terminate()
        } catch {
            logger.error("reset step failed: \(error, privacy: .private)")
            resetError = error.step
        }
    }

    /// "Uninstall Super Yap…": delete the data folder, clear the
    /// defaults, reset the app's own TCC rows, move the bundle to the
    /// Trash, then quit (`docs/ui.md` "About · Storage").
    public func uninstallSuperYap() {
        do {
            try appReset.deleteDataFolder()
            try appReset.clearDefaults()
            try appReset.resetPermissions()
            try appReset.trashApp()
            quitter.terminate()
        } catch {
            logger.error("uninstall step failed: \(error, privacy: .private)")
            resetError = error.step
        }
    }

    /// `0.5` / `60` style second text — whole seconds lose the fraction.
    static func secondsText(_ duration: Duration) -> String {
        let components = duration.components
        let seconds = Double(components.seconds) + Double(components.attoseconds) / 1e18
        return seconds.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(seconds))
            : String(seconds)
    }

    /// Whole minutes without the unit (`"60"`).
    static func minutesText(_ duration: Duration) -> String {
        String(Int(duration.components.seconds / 60))
    }

    /// Abbreviates the user's home directory to `~`.
    static func displayPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        guard path.hasPrefix(home) else { return path }
        return "~" + path.dropFirst(home.count)
    }

}
