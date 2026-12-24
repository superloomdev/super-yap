//
//  OverviewViewModelTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `OverviewViewModel` behavior — hero text, the privacy card, the This Mac
/// and How it works rows, and the Finder reveal. Fakes only.
@MainActor
struct OverviewViewModelTests {

    private let systemInfo = FakeSystemInfo()
    private let finder = FakeFinderRevealing()
    private let settings = FakeSettings()
    private let store = FakeModelStore()
    private let appData = FakeAppData()
    private let appReset = FakeAppReset()
    private let quitter = FakeQuitter()
    private let clock = TestClock()
    private let permissions = FakePermissions()
    private let windowOpener = FakeWindowOpener()

    private func makeStatusBar() -> StatusBarViewModel {
        StatusBarViewModel(
            permissions: permissions,
            store: store,
            hotkey: FakeHotkey(),
            windowOpener: windowOpener
        )
    }

    private func makeViewModel() -> OverviewViewModel {
        OverviewViewModel(
            marketingVersion: "1.0.0",
            buildNumber: "42",
            systemInfo: systemInfo,
            finder: finder,
            settings: settings,
            store: store,
            clock: clock,
            appData: appData,
            appReset: appReset,
            quitter: quitter,
            statusBar: makeStatusBar(),
            windowOpener: windowOpener,
            modelsDirectory: "/tmp/x/models"
        )
    }

    private func grantEverything() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
    }

    // MARK: - Hero

    @Test("hero carries the public name, version, license, and link")
    func hero() {
        let viewModel = makeViewModel()
        #expect(viewModel.appName == "Super Yap")
        #expect(viewModel.versionText == "Version 1.0.0 (build 42)")
        #expect(viewModel.licenseText == "MIT License")
        #expect(
            viewModel.repositoryURL
                == URL(string: "https://github.com/superloomdev/super-yap")
        )
    }

    // MARK: - Status line

    @Test("all-green items report ready")
    func statusReady() {
        grantEverything()
        #expect(makeViewModel().status == .ready)
    }

    @Test("an in-flight download without amber items reports getting ready")
    func statusGettingReady() {
        grantEverything()
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.42)
        #expect(makeViewModel().status == .gettingReady)
        #expect(makeViewModel().gettingReadyText
            == "Downloading Parakeet v3 · 42%")
    }

    @Test("any amber item reports needs attention")
    func statusNeedsAttention() {
        grantEverything()
        permissions.microphone = .denied
        #expect(makeViewModel().status == .needsAttention)
    }

    @Test("amber wins over an in-flight download")
    func statusAmberWins() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.5)
        permissions.microphone = .denied
        #expect(makeViewModel().status == .needsAttention)
    }

    @Test("Open Settings opens the Settings tab")
    func openSettings() {
        makeViewModel().openSettings()
        #expect(windowOpener.openedTabs == [.settings])
    }

    // MARK: - Privacy card

    @Test("privacy card states local processing and the three absences")
    func privacy() {
        let viewModel = makeViewModel()
        #expect(viewModel.privacyTitle == "Everything runs on this Mac.")
        #expect(viewModel.privacyBody.contains("never leave your Mac"))
        #expect(viewModel.privacyTags.map(\.title) == [
            "No sign-up required",
            "Nothing sent to the internet",
            "No analytics or tracking"
        ])
    }

    // MARK: - This Mac

    @Test("this Mac rows mirror the system-info snapshot and engine")
    func thisMac() {
        let rows = makeViewModel().thisMacRows
        #expect(rows.map(\.label) == [
            "Chip", "Memory", "macOS", "Memory used", "Disk used"
        ])
        #expect(rows[0].value == "Apple M4 Max")
    }

    @Test("the engine section carries the approved facts")
    func engineRows() {
        let rows = makeViewModel().engineRows
        #expect(rows.map(\.label) == ["Model", "Runs on", "Requires"])
        #expect(rows[1].value == "Core ML on the Apple Neural Engine")
        #expect(rows[2].value == "Apple Silicon (M1 or later), macOS 14 or later")
    }

    @Test("the model row reflects the store status")
    func engineModelStatus() {
        #expect(makeViewModel().engineRows[0].value == "Parakeet v3 · Not downloaded")
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        #expect(makeViewModel().engineRows[0].value == "Parakeet v3 · Installed")
    }

    @Test("the languages row lists all 25 detected languages")
    func languagesRow() {
        let row = makeViewModel().howItWorksRows.first { $0.label == "Languages" }
        #expect(row?.value.hasPrefix("25, detected automatically: English") == true)
        #expect(row?.value.contains("Maltese") == true)
        #expect(makeViewModel().howItWorksRows.contains { $0.label == "Language" } == false)
    }

    // MARK: - How it works

    @Test("how-it-works rows carry the fixed facts from constants")
    func howItWorks() {
        let rows = makeViewModel().howItWorksRows
        #expect(rows.map(\.label) == [
            "Hotkey", "Minimum utterance", "Maximum dictation", "Languages",
            "Audio input", "Clipboard", "Models folder", "Security"
        ])
        #expect(rows.first { $0.label == "Minimum utterance" }?.value == "0.5 s")
        #expect(rows.first { $0.label == "Maximum dictation" }?.value == "60 minutes")
        #expect(rows.first { $0.label == "Models folder" }?.value == "/tmp/x/models")
        #expect(rows.first { $0.label == "Security" }?.value
            == "Hardened Runtime on, App Sandbox off (so it can paste)")
    }

    @Test("the clipboard row reflects the real setting")
    func clipboardRow() {
        #expect(makeViewModel().howItWorksRows.first { $0.label == "Clipboard" }?.value
            == "Restored after paste")
        settings.leaveTranscriptOnClipboard = true
        #expect(makeViewModel().howItWorksRows.first { $0.label == "Clipboard" }?.value
            == "Kept on clipboard after paste")
    }

    @Test("the models path abbreviates the home directory")
    func modelsPath() {
        let home = NSHomeDirectory()
        let viewModel = OverviewViewModel(
            marketingVersion: "1.0.0",
            buildNumber: "42",
            systemInfo: systemInfo,
            finder: finder,
            settings: settings,
            store: store,
            appData: appData,
            appReset: appReset,
            quitter: quitter,
            statusBar: makeStatusBar(),
            windowOpener: windowOpener,
            modelsDirectory: home + "/Library/Application Support/SuperYap/models"
        )
        #expect(viewModel.modelsPathDisplay == "~/Library/Application Support/SuperYap/models")
    }

    @Test("show in Finder reveals the models directory")
    func showInFinder() {
        makeViewModel().showInFinder()
        #expect(finder.revealedPaths == ["/tmp/x/models"])
    }

    // MARK: - Uninstall

    @Test("reset deletes the data folder as its first step")
    func resetDeletesData() {
        makeViewModel().resetSuperYap()
        #expect(appReset.calls.first == "deleteDataFolder")
        #expect(quitter.terminateCalls == 1)
    }

    @Test("a failed reset step keeps the app running")
    func resetFailure() {
        appReset.failureOn = "deleteDataFolder"
        let viewModel = makeViewModel()
        viewModel.resetSuperYap()
        #expect(quitter.terminateCalls == 0)
        #expect(viewModel.resetError == "deleteDataFolder")
    }

    // MARK: - Live rows (memory / disk)

    @Test("memory row starts honest before any refresh")
    func memoryInitial() {
        let row = makeViewModel().thisMacRows.first { $0.label == "Memory used" }
        #expect(row?.value.hasSuffix(", model not loaded") == true)
        #expect(row?.label == "Memory used")
        #expect(makeViewModel().thisMacRows.map(\.label)
            == ["Chip", "Memory", "macOS", "Memory used", "Disk used"])
    }

    @Test("disk row formats the app-data size")
    func diskInitial() {
        appData.sizeResults = [1_500_000_000]
        let row = makeViewModel().thisMacRows.first { $0.label == "Disk used" }
        #expect(row?.value == OverviewViewModel.byteText(1_500_000_000, style: .file))
        #expect(appData.calls == [.sizeOnDisk])
    }

    @Test("a prepared model reports while loaded")
    func memoryWhileLoaded() async {
        systemInfo.footprintResults = [1_200_000_000]
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let viewModel = makeViewModel()
        viewModel.startObserving()
        // First tick runs immediately — wait for it to flip the suffix.
        let loadedSuffix = "while the model is loaded"
        for _ in 0 ..< 2000 where viewModel.superYapMemoryText.hasSuffix(loadedSuffix) == false {
            await Task.yield()
        }
        #expect(viewModel.superYapMemoryText
            == "\(OverviewViewModel.byteText(1_200_000_000, style: .memory)) while the model is loaded")
        viewModel.stopObserving()
    }

    @Test("an unprepared install still says not loaded")
    func memoryNotLoadedEngine() async {
        store.statuses[ModelCatalog.parakeetV3.id] = .preparing
        let viewModel = makeViewModel()
        viewModel.startObserving()
        await clock.waitForSleepers()
        #expect(viewModel.superYapMemoryText.hasSuffix(", model not loaded"))
        viewModel.stopObserving()
    }

    @Test("the refresh loop re-reads values on each clock tick")
    func memoryRefreshes() async {
        systemInfo.footprintResults = [100_000_000, 200_000_000, 300_000_000]
        appData.sizeResults = [50, 60, 70]
        let viewModel = makeViewModel()
        viewModel.startObserving()
        await clock.waitForSleepers()
        let firstMemory = viewModel.superYapMemoryText
        let firstDisk = viewModel.superYapDiskText
        clock.advance(by: .seconds(2))
        await clock.waitForSleepers()
        #expect(viewModel.superYapMemoryText
            == "\(OverviewViewModel.byteText(300_000_000, style: .memory)), model not loaded")
        #expect(viewModel.superYapDiskText == OverviewViewModel.byteText(70, style: .file))
        #expect(viewModel.superYapMemoryText != firstMemory)
        #expect(viewModel.superYapDiskText != firstDisk)
        viewModel.stopObserving()
    }

    @Test("stopObserving cancels the loop")
    func stopObserving() async {
        let viewModel = makeViewModel()
        viewModel.startObserving()
        await clock.waitForSleepers()
        viewModel.stopObserving()
        clock.advance(by: .seconds(10))
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test("observing runs only while the tab is visible and expanded")
    func observingGate() async {
        let viewModel = makeViewModel()
        // Visible but collapsed — nothing ticks.
        viewModel.updateObserving(expanded: false, visible: true)
        await clock.waitForSleepers()
        #expect(clock.pendingSleeperCount == 0)
        // Expand while visible — the loop starts.
        viewModel.updateObserving(expanded: true, visible: true)
        await clock.waitForSleepers()
        #expect(clock.pendingSleeperCount == 1)
        // Collapse — it stops.
        viewModel.updateObserving(expanded: false, visible: true)
        clock.advance(by: .seconds(10))
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test("leaving the tab stops the refresh even while expanded")
    func observingStopsOffscreen() async {
        let viewModel = makeViewModel()
        viewModel.updateObserving(expanded: true, visible: true)
        await clock.waitForSleepers()
        #expect(clock.pendingSleeperCount == 1)
        viewModel.updateObserving(expanded: true, visible: false)
        clock.advance(by: .seconds(10))
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test("resume after a window suspend restores only a requested refresh")
    func resumeWindowObservation() async {
        let viewModel = makeViewModel()
        // Collapsed Overview suspended by a minimize — nothing to resume.
        viewModel.updateObserving(expanded: false, visible: true)
        viewModel.stopObserving()
        viewModel.resumeWindowObservation()
        for _ in 0 ..< 200 {
            await Task.yield()
        }
        #expect(clock.pendingSleeperCount == 0)
        // Expanded and visible — the suspend is honoured and resume
        // brings the loop back.
        viewModel.updateObserving(expanded: true, visible: true)
        await clock.waitForSleepers()
        #expect(clock.pendingSleeperCount == 1)
        viewModel.stopObserving()
        viewModel.resumeWindowObservation()
        await clock.waitForSleepers()
        #expect(clock.pendingSleeperCount == 1)
        viewModel.stopObserving()
    }

    @Test("the uninstall row names the app-data folder")
    func dataFolderDisplay() {
        let viewModel = OverviewViewModel(
            marketingVersion: "1.0.0",
            buildNumber: "42",
            systemInfo: systemInfo,
            finder: finder,
            settings: settings,
            store: store,
            appData: appData,
            appReset: appReset,
            quitter: quitter,
            statusBar: makeStatusBar(),
            windowOpener: windowOpener,
            modelsDirectory: "/Users/x/Library/Application Support/SuperYap/models"
        )
        #expect(viewModel.dataFolderDisplay
            == "/Users/x/Library/Application Support/SuperYap")
    }

    @Test("reset deletes data, clears defaults, relaunches, quits")
    func resetOrder() {
        makeViewModel().resetSuperYap()
        #expect(appReset.calls ==
            ["deleteDataFolder", "clearDefaults", "relaunch"])
        #expect(quitter.terminateCalls == 1)
    }

    @Test("uninstall deletes, clears, resets TCC, trashes, quits")
    func uninstallOrder() {
        makeViewModel().uninstallSuperYap()
        #expect(appReset.calls == [
            "deleteDataFolder", "clearDefaults",
            "resetPermissions", "trashApp"
        ])
        #expect(quitter.terminateCalls == 1)
    }

    @Test("a failed step stops the sequence and names it")
    func failedStep() {
        appReset.failureOn = "resetPermissions"
        let viewModel = makeViewModel()
        viewModel.uninstallSuperYap()
        #expect(appReset.calls ==
            ["deleteDataFolder", "clearDefaults", "resetPermissions"])
        #expect(viewModel.resetError == "resetPermissions")
        #expect(quitter.terminateCalls == 0)
    }

}
