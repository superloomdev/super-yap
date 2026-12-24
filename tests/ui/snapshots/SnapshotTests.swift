//
//  SnapshotTests.swift
//  Snapshots module tests.
//

import AppKit
@testable import SuperYap
import SwiftUI
import Testing

/// Offscreen layout snapshots — gated on `TEST_RUNNER_SY_SNAPSHOTS=1`
/// (`docs/dev-environment.md`): the views render at real size in a
/// borderless window parked off-screen and are written to
/// `/tmp/sy-snapshots/`. Glass may render flat; these are for layout
/// and colour, not approval.
@MainActor
struct SnapshotTests {

    private static let out = URL(fileURLWithPath: "/tmp/sy-snapshots")

    /// Renders `view` at `size` and writes `<name>.png`.
    private static func snap(
        _ name: String, view: some View, size: NSSize
    ) {
        try? FileManager.default.createDirectory(
            at: out, withIntermediateDirectories: true
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: size),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        window.contentView = hosting
        // Draw the standard window chrome so the snapshot reads like
        // the real window, not a transparent hole.
        window.backgroundColor = .windowBackgroundColor
        window.isOpaque = true
        let target = hosting
        target.layoutSubtreeIfNeeded()
        guard let rep = target.bitmapImageRepForCachingDisplay(
            in: target.bounds
        ) else { return }
        target.cacheDisplay(in: target.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?
            .write(to: out.appendingPathComponent("\(name).png"))
    }

    /// Renders an arbitrary `NSView` (the pill panel) the same way.
    private static func snapView(
        _ name: String, target: NSView
    ) {
        try? FileManager.default.createDirectory(
            at: out, withIntermediateDirectories: true
        )
        target.layoutSubtreeIfNeeded()
        guard let rep = target.bitmapImageRepForCachingDisplay(
            in: target.bounds
        ) else { return }
        target.cacheDisplay(in: target.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?
            .write(to: out.appendingPathComponent("\(name).png"))
    }

    /// The populated fake state every screen shares — model installed,
    /// both permissions allowed, 7 history items, non-zero stats.
    /// The populated fake state every screen shares.
    private struct World {

        let permissions: FakePermissions
        let feed: StatsFeed
        let store: FakeModelStore
        let settings: FakeSettings
        let hotkey: FakeHotkey
        let language: FakeAppLanguage

    }

    /// Model installed, both permissions allowed, 7 history items,
    /// non-zero stats.
    private static func makeWorld() -> World {
        let permissions = FakePermissions()
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        let stats = FakeStats()
        stats.recentResult = (1 ... 7).map {
            Utterance(
                text: "Sample dictation number \($0)",
                wordCount: 4, date: Date()
            )
        }
        stats.summaryResult = StatsSummary(
            todayWords: 7, last7DaysWords: 90, totalWords: 612
        )
        let feed = StatsFeed(
            stats: stats, clipboard: FakePasteboard(),
            dictation: FakeDictation()
        )
        return World(
            permissions: permissions, feed: feed,
            store: FakeModelStore(), settings: FakeSettings(),
            hotkey: FakeHotkey(),
            language: FakeAppLanguage()
        )
    }

    @Test(
        "writes the app screens",
        .enabled(if: ProcessInfo.processInfo.environment["SY_SNAPSHOTS"] == "1")
    )
    func screens() {
        let world = Self.makeWorld()
        Self.snap("settings", view: SettingsView(
            viewModel: SettingsViewModel(
                settings: world.settings,
                hotkey: world.hotkey,
                launchAtLogin: FakeLaunchAtLogin(),
                language: world.language
            ),
            models: ModelsViewModel(store: world.store),
            permissions: PermissionsViewModel(permissions: world.permissions)
        ), size: NSSize(width: 460, height: 480))
        Self.snap("history", view: HistoryView(
            viewModel: HistoryViewModel(
                feed: world.feed, clock: TestClock(), stats: FakeStats(),
                recordings: FakeRecordingStore(), dictation: FakeDictation(),
                revealer: FakeFileRevealer()
            )
        ), size: NSSize(width: 460, height: 480))
        Self.snap("overview", view: OverviewView(
            viewModel: Self.makeOverview(world: world)
        ), size: NSSize(width: 460, height: 480))
        Self.snap("overview-expanded", view: OverviewView(
            viewModel: Self.makeOverview(world: world),
            initiallyExpanded: true
        ), size: NSSize(width: 460, height: 1180))
        Self.snap("notices", view: NoticesSheet(
            noticeText: "Super Yap - Open-source notices\n\n"
                + "Speech recognition: NVIDIA Parakeet TDT 0.6B v3\n"
                + "Model license: CC BY 4.0"
        )
        .frame(width: 460, height: 320)
        .background(.windowBackground), size: NSSize(width: 500, height: 360))
        Self.missingPermissionVariants()
        Self.emptyHistoryVariant()
        // The menu bar's status line — idle + recording
        // (`docs/ui.md` "Menu").
        Self.snapView(
            "menu-status-idle",
            target: StatusLineView(text: "Ready")
        )
        Self.snapView(
            "menu-status-recording",
            target: StatusLineView(text: "Recording · 0:07")
        )
        Self.snap("onboarding", view: OnboardingView(
            viewModel: OnboardingViewModel(
                permissions: world.permissions,
                store: world.store,
                settings: world.settings,
                hotkey: world.hotkey,
                language: world.language
            )
        ), size: NSSize(width: 460, height: 480))
    }

    /// Builds the Overview view model over a world's fakes.
    private static func makeOverview(world: World) -> OverviewViewModel {
        OverviewViewModel(
            marketingVersion: "1.0.0", buildNumber: "1",
            systemInfo: FakeSystemInfo(),
            finder: FakeFinderRevealing(),
            settings: world.settings,
            store: world.store,
            appData: FakeAppData(),
            appReset: FakeAppReset(),
            quitter: FakeQuitter(),
            statusBar: StatusBarViewModel(
                permissions: world.permissions,
                store: world.store,
                hotkey: world.hotkey,
                windowOpener: FakeWindowOpener()
            ),
            windowOpener: FakeWindowOpener(),
            modelsDirectory: "/tmp/models"
        )
    }

    /// The permissions-missing screens — the row states the user
    /// reported breaking (`docs/ui.md` "Settings › Permissions").
    private static func missingPermissionVariants() {
        let missing = Self.makeWorld()
        missing.permissions.microphone = .notDetermined
        missing.permissions.accessibility = .notTrusted
        Self.snap("settings-mic-missing", view: SettingsView(
            viewModel: SettingsViewModel(
                settings: missing.settings,
                hotkey: missing.hotkey,
                launchAtLogin: FakeLaunchAtLogin(),
                language: missing.language
            ),
            models: ModelsViewModel(store: missing.store),
            permissions: PermissionsViewModel(permissions: missing.permissions)
        ), size: NSSize(width: 460, height: 480))
        Self.snap("onboarding-permissions-missing", view: OnboardingView(
            viewModel: OnboardingViewModel(
                permissions: missing.permissions,
                store: missing.store,
                settings: missing.settings,
                hotkey: missing.hotkey,
                language: missing.language
            )
        ), size: NSSize(width: 460, height: 480))
    }

    /// The Recent section's empty state.
    private static func emptyHistoryVariant() {
        let emptyStats = FakeStats()
        let emptyFeed = StatsFeed(
            stats: emptyStats, clipboard: FakePasteboard(),
            dictation: FakeDictation()
        )
        Self.snap("history-empty", view: HistoryView(
            viewModel: HistoryViewModel(
                feed: emptyFeed, clock: TestClock(), stats: FakeStats(),
                recordings: FakeRecordingStore(), dictation: FakeDictation(),
                revealer: FakeFileRevealer()
            )
        ), size: NSSize(width: 460, height: 480))
    }

    @Test(
        "writes the pill states",
        .enabled(if: ProcessInfo.processInfo.environment["SY_SNAPSHOTS"] == "1")
    )
    func pill() {
        let states: [(String, DictationState)] = [
            ("pill-listening", .listening),
            ("pill-transcribing", .working),
            ("pill-pasted", .pasted(wordCount: 7)),
            ("pill-tooShort", .tooShort),
            ("pill-noPermission", .noPermission)
        ]
        for (name, state) in states + [("pill-hover", DictationState.listening)] {
            let dictation = FakeDictation()
            let viewModel = IndicatorViewModel(
                dictation: dictation,
                settings: FakeSettings(),
                reduceMotion: FakeReduceMotion(),
                announcer: FakeAnnouncer()
            )
            let panel = IndicatorPanel(viewModel: viewModel) {}
            dictation.state = state
            viewModel.hovered = name == "pill-hover"
            panel.applyState()
            panel.dock.layoutSubtreeIfNeeded()
            Self.snapView(name, target: panel.dock)
        }
    }

}
