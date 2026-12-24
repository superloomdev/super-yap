//
//  MenuBarViewModelTests.swift
//  Menu bar module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `MenuBarViewModel` + `MenuStatusText` behavior — all decision logic
/// behind the `NSStatusItem`/`NSMenu` shell, driven entirely by fakes.
@MainActor
struct MenuBarViewModelTests {

    private let dictation = FakeDictation()
    private let stats = FakeStats()
    private let launchAtLogin = FakeLaunchAtLogin()
    private let settings = FakeSettings()
    private let clipboard = FakePasteboard()
    private let inserter = FakeTextInserter()
    private let windowOpener = FakeWindowOpener()
    private let quitter = FakeQuitter()

    private func makeViewModel() -> MenuBarViewModel {
        MenuBarViewModel(
            dictation: dictation,
            feed: StatsFeed(
                stats: stats, clipboard: clipboard, dictation: dictation
            ),
            launchAtLogin: launchAtLogin,
            settings: settings,
            clipboard: clipboard,
            inserter: inserter,
            windowOpener: windowOpener,
            quitter: quitter
        )
    }

    private func utterance(_ text: String, words: Int = 3) -> Utterance {
        Utterance(text: text, wordCount: words, date: Date(timeIntervalSince1970: 1_700_000_000))
    }

    // MARK: - Status text

    @Test("status line reads Idle when idle")
    func idleStatusText() {
        dictation.state = .idle
        #expect(makeViewModel().statusText == "Ready")
    }

    @Test("status line reads Recording with m:ss while listening")
    func recordingStatusText() {
        dictation.state = .listening
        dictation.elapsed = .seconds(7)
        #expect(makeViewModel().statusText == "Recording · 0:07")
    }

    @Test("status line reads Recording while starting")
    func startingStatusText() {
        dictation.state = .starting
        dictation.elapsed = .zero
        #expect(makeViewModel().statusText == "Recording · 0:00")
    }

    @Test("status line reads Transcribing while working")
    func transcribingStatusText() {
        dictation.state = .working
        #expect(makeViewModel().statusText == "Transcribing…")
    }

    @Test("status line falls back to Idle for result states")
    func resultStateStatusText() {
        dictation.state = .pasted(wordCount: 3)
        #expect(makeViewModel().statusText == "Ready")
        dictation.state = .copied
        #expect(makeViewModel().statusText == "Ready")
    }

    @Test("an error state keeps its message discoverable")
    func errorStateStatusText() {
        dictation.state = .error(message: "boom")
        #expect(makeViewModel().statusText == "boom")
        dictation.state = .noPermission
        #expect(
            makeViewModel().statusText == "Allow Accessibility in Settings to dictate"
        )
    }

    @Test("the status line shows only while recording or transcribing")
    func showsStatusLine() {
        for state: DictationState in [.starting, .listening, .working] {
            dictation.state = state
            #expect(makeViewModel().showsStatusLine)
        }
        for state: DictationState in [.idle, .pasted(wordCount: 1), .copied, .tooShort, .error(message: "x"), .noPermission] {
            dictation.state = state
            #expect(makeViewModel().showsStatusLine)
        }
    }

    @Test("elapsed text formats minutes and padded seconds")
    func elapsedFormatting() {
        #expect(MenuStatusText.elapsedText(.seconds(0)) == "0:00")
        #expect(MenuStatusText.elapsedText(.seconds(7)) == "0:07")
        #expect(MenuStatusText.elapsedText(.seconds(75)) == "1:15")
        #expect(MenuStatusText.elapsedText(.seconds(600)) == "10:00")
    }

    // MARK: - Icon state

    @Test("icon is idle when idle and for transient result states")
    func idleIconStates() {
        for state: DictationState in [.idle, .pasted(wordCount: 1), .copied, .tooShort] {
            dictation.state = state
            #expect(makeViewModel().iconState == .idle)
        }
    }

    @Test("icon is recording while starting and listening")
    func recordingIconStates() {
        for state: DictationState in [.starting, .listening] {
            dictation.state = state
            #expect(makeViewModel().iconState == .recording)
        }
    }

    @Test("icon is transcribing while working")
    func transcribingIconState() {
        dictation.state = .working
        #expect(makeViewModel().iconState == .transcribing)
    }

    @Test("icon is attention only for error and no-permission")
    func attentionIconStates() {
        for state: DictationState in [.error(message: "x"), .noPermission] {
            dictation.state = state
            #expect(makeViewModel().iconState == .attention)
        }
    }

    // MARK: - Recent items

    @Test("recent items mirror stats.recent newest first")
    func recentItems() {
        stats.recentResult = [utterance("first"), utterance("second")]
        let items = makeViewModel().recentItems
        #expect(items.map(\.title) == ["first", "second"])
        #expect(items.map(\.wordCount) == [3, 3])
    }

    @Test("recent item titles collapse whitespace and truncate at ~60 chars")
    func recentTitleTruncation() {
        let long = "  hello\n   " + String(repeating: "word ", count: 20)
        stats.recentResult = [utterance(long)]
        let title = makeViewModel().recentItems.first?.title ?? ""
        #expect(title.count <= 60)
        #expect(title.hasPrefix("hello word"))
        #expect(title.hasSuffix("…"))
        #expect(title.contains("\n") == false)
    }

    @Test("short recent titles are left untruncated")
    func shortTitle() {
        #expect(MenuStatusText.truncatedTitle("hi there") == "hi there")
    }

    // MARK: - Verbs

    @Test("copy last transcript writes the most recent utterance")
    func copyLast() {
        stats.recentResult = [utterance("newest"), utterance("older")]
        makeViewModel().copyLastTranscript()
        #expect(clipboard.writtenText == "newest")
    }

    @Test("copy last transcript does nothing with no history")
    func copyLastEmpty() {
        makeViewModel().copyLastTranscript()
        #expect(clipboard.calls.isEmpty)
    }

    @Test("copyRecent writes the matching utterance")
    func copyRecent() {
        let target = utterance("target")
        stats.recentResult = [utterance("other"), target]
        makeViewModel().copyRecent(id: target.id)
        #expect(clipboard.writtenText == "target")
    }

    @Test("copyRecent ignores an unknown id")
    func copyRecentUnknown() {
        stats.recentResult = [utterance("known")]
        makeViewModel().copyRecent(id: UUID())
        #expect(clipboard.calls.isEmpty)
    }

    @Test("settings menu item opens the window on Home")
    func openSettings() {
        makeViewModel().openSettings()
        #expect(windowOpener.openedTabs == [.settings])
    }

    @Test("toggle launch at login enables and mirrors the stored intent")
    func toggleLaunchOn() {
        launchAtLogin.isEnabled = false
        let viewModel = makeViewModel()
        viewModel.toggleLaunchAtLogin()
        #expect(launchAtLogin.calls == [.set(true)])
        #expect(settings.launchAtLogin == true)
    }

    @Test("toggle launch at login disables and mirrors the stored intent")
    func toggleLaunchOff() {
        launchAtLogin.isEnabled = true
        makeViewModel().toggleLaunchAtLogin()
        #expect(launchAtLogin.calls == [.set(false)])
        #expect(settings.launchAtLogin == false)
    }

    @Test("toggle launch at login mirrors the live state when set fails")
    func toggleLaunchFailure() {
        launchAtLogin.isEnabled = false
        launchAtLogin.error = LaunchAtLoginError.registrationFailed("stub")
        let viewModel = makeViewModel()
        viewModel.toggleLaunchAtLogin()
        #expect(launchAtLogin.calls == [.set(true)])
        #expect(settings.launchAtLogin == false)
    }

    @Test("checkbox state reflects the live backend value")
    func launchAtLoginIsOn() {
        launchAtLogin.isEnabled = true
        #expect(makeViewModel().launchAtLoginIsOn)
    }

    @Test("launch at login badge reads On or Off")
    func launchAtLoginBadge() {
        launchAtLogin.isEnabled = true
        #expect(makeViewModel().launchAtLoginBadge == "On")
        launchAtLogin.isEnabled = false
        #expect(makeViewModel().launchAtLoginBadge == "Off")
    }

    @Test("quit forwards to the quitter")
    func quit() {
        makeViewModel().quit()
        #expect(quitter.terminateCalls == 1)
    }

}
