//
//  MenuBarViewModel.swift
//  Menu bar module: All decision logic for the menu bar item — the `NSStatusItem`/`NSMenu`.
//

import Foundation
import Observation

/// All decision logic for the menu bar item — the `NSStatusItem`/`NSMenu`
/// shell in `MenuBarController` only renders this.
///
/// `@Observable` so the controller can re-render on state changes; state is
/// read live from the injected services (`feed.recent`,
/// `launchAtLogin.isEnabled` are not themselves observable, so the menu
/// rebuilds them on each open — documented on the controller).
@MainActor
@Observable
public final class MenuBarViewModel {

    /// One row of the Recent ▸ submenu.
    public struct RecentItem: Identifiable, Equatable, Sendable {

        /// The utterance's id — passed back to `copyRecent(id:)`.
        public let id: UUID
        /// Collapsed, ~60-char-capped transcript preview.
        public let title: String
        /// The utterance's word count.
        public let wordCount: Int

        /// Creates a menu row.
        public init(id: UUID, title: String, wordCount: Int) {
            self.id = id
            self.title = title
            self.wordCount = wordCount
        }

    }

    private let dictation: any DictationCoordinating
    private let feed: StatsFeed
    private let launchAtLogin: any LaunchAtLoginControlling
    private var settings: any SettingsProviding
    private let clipboard: any PasteboardAccessing
    private let inserter: any TextInserting
    private let windowOpener: any WindowOpening
    private let quitter: any ApplicationQuitting

    /// Creates the view model with every collaborator injected.
    public init(
        dictation: any DictationCoordinating,
        feed: StatsFeed,
        launchAtLogin: any LaunchAtLoginControlling,
        settings: any SettingsProviding,
        clipboard: any PasteboardAccessing,
        inserter: any TextInserting,
        windowOpener: any WindowOpening,
        quitter: any ApplicationQuitting
    ) {
        self.dictation = dictation
        self.feed = feed
        self.launchAtLogin = launchAtLogin
        self.settings = settings
        self.clipboard = clipboard
        self.inserter = inserter
        self.windowOpener = windowOpener
        self.quitter = quitter
    }

    /// The status line's text (`Idle` / `Recording · m:ss` / `Transcribing…`).
    public var statusText: String {
        MenuStatusText.line(state: dictation.state, elapsed: dictation.elapsed)
    }

    /// The status line is always the menu's first item — disabled
    /// text in every state (`docs/ui.md` "Menu").
    public var showsStatusLine: Bool {
        true
    }

    /// The icon variant for the current dictation state.
    public var iconState: MenuIconState {
        switch dictation.state {
        case .idle, .pasted, .copied, .tooShort, .secureInput:
            // Result notices are transient and already narrated by the
            // indicator; the menu icon stays plain.
            .idle
        case .starting, .listening:
            .recording
        case .working:
            .transcribing
        case .error, .noPermission:
            // Only failures that need the user earn the badge.
            .attention
        }
    }

    /// Rows for the Recent ▸ submenu — the last 3, then "Show All…"
    /// opens the History tab (`docs/ui.md` "Menu bar").
    public var recentItems: [RecentItem] {
        feed.recent.prefix(3).map {
            RecentItem(
                id: $0.id,
                title: MenuStatusText.truncatedTitle($0.text),
                wordCount: $0.wordCount
            )
        }
    }

    /// Whether Launch at Login is enabled — the toggle's truth source.
    public var launchAtLoginIsOn: Bool {
        launchAtLogin.isEnabled
    }

    /// The trailing On/Off badge text for "Launch at Login" — rendered as
    /// an `NSMenuItemBadge` (macOS 14+), never a checkmark (`docs/ui.md`).
    public var launchAtLoginBadge: String {
        String(localized: launchAtLogin.isEnabled ? "On" : "Off")
    }

    /// Whether the floating mic button shows at the indicator's
    /// position — the "Floating Mic Button" menu item's badge source
    /// (`docs/ui.md`). Defaults to false.
    public var showsFloatingMicButton: Bool {
        settings.showsFloatingMicButton
    }

    /// Whether the copy/paste-last items are clickable.
    public var hasRecentTranscript: Bool {
        feed.recent.isEmpty == false
    }

    /// Copies the most recent transcript to the clipboard. No-op when
    /// there is none.
    public func copyLastTranscript() {
        guard let last = feed.recent.first else { return }
        clipboard.write(text: last.text)
    }

    /// Re-inserts the most recent transcript (e.g. a paste that failed or
    /// Copies the utterance with `id` (a Recent ▸ submenu click). No-op
    /// for an unknown id.
    public func copyRecent(id: UUID) {
        guard let utterance = feed.recent.first(where: { $0.id == id }) else { return }
        clipboard.write(text: utterance.text)
    }

    /// "Settings" — opens the window on the Settings tab (`docs/ui.md`).
    public func openSettings() {
        windowOpener.open(tab: .settings)
    }

    /// "Show All…" — opens the window on the History tab
    /// (`docs/flows.md`).
    public func showAllRecent() {
        windowOpener.open(tab: .history)
    }

    /// Flips Launch at Login through the real service and mirrors the
    /// stored intent setting. A failed `set` leaves `isEnabled`
    /// unchanged — the checkbox keeps reflecting reality.
    public func toggleLaunchAtLogin() {
        let enabled = launchAtLogin.isEnabled == false
        try? launchAtLogin.set(enabled)
        settings.launchAtLogin = launchAtLogin.isEnabled
    }

    /// "Floating Mic Button" — flips the persisted setting the Settings
    /// row and the launcher share (`docs/flows.md`).
    public func toggleFloatingMicButton() {
        settings.showsFloatingMicButton.toggle()
    }

    /// "Quit Super Yap".
    public func quit() {
        quitter.terminate()
    }

}
