//
//  SettingsViewModelTests.swift
//  Main window module tests.
//

import Foundation
import KeyboardShortcuts
@testable import SuperYap
import Testing

/// `SettingsViewModel` behavior — controls bindings and the Reset to
/// Default Settings action (decision 0008). Fakes only.
@MainActor
struct SettingsViewModelTests {

    private let settings = FakeSettings()
    private let hotkey = FakeHotkey()
    private let launchAtLogin = FakeLaunchAtLogin()

    private func makeViewModel() -> SettingsViewModel {
        SettingsViewModel(
            settings: settings,
            hotkey: hotkey,
            launchAtLogin: launchAtLogin,
            language: FakeAppLanguage()
        )
    }

    // MARK: - Controls

    @Test("launch at login toggle writes service and mirrors intent")
    func launchAtLoginBinding() {
        let viewModel = makeViewModel()
        viewModel.launchAtLoginIsOn = true
        #expect(launchAtLogin.calls == [.set(true)])
        #expect(settings.launchAtLogin == true)
    }

    @Test("a recorded chord persists; a cleared field resets to default")
    func shortcutRecorded() {
        let shortcut = KeyboardShortcuts.Shortcut(
            .space, modifiers: [.command, .option]
        )
        makeViewModel().shortcutRecorded(shortcut)
        #expect(hotkey.calls.contains { call in
            if case .set = call {
                return true
            }
            return false
        })
        makeViewModel().shortcutRecorded(nil)
        #expect(hotkey.calls.contains(.resetShortcut))
    }

    @Test("Change swaps the keycaps for the recorder and back")
    func shortcutEditState() {
        let viewModel = makeViewModel()
        #expect(viewModel.isEditingShortcut == false)
        viewModel.beginShortcutEdit()
        #expect(viewModel.isEditingShortcut)
        viewModel.endShortcutEdit()
        #expect(viewModel.isEditingShortcut == false)
    }

    @Test("a recorded or cleared chord ends editing")
    func recordedEndsEdit() {
        let viewModel = makeViewModel()
        viewModel.beginShortcutEdit()
        viewModel.shortcutRecorded(nil)
        #expect(viewModel.isEditingShortcut == false)
    }

    // MARK: - Reset to Default Settings

    @Test("reset clears stored settings, resets the shortcut, turns login off")
    func resetToDefaults() {
        settings.indicatorPlacement = .top
        settings.leaveTranscriptOnClipboard = true
        settings.playsSounds = false
        settings.launchAtLogin = true
        settings.hotkeyShortcut = Data([1, 2, 3])
        launchAtLogin.isEnabled = true
        let viewModel = makeViewModel()
        viewModel.resetToDefaults()
        #expect(settings.resetToDefaultsCalls == 1)
        #expect(settings.indicatorPlacement == .bottom)
        #expect(settings.leaveTranscriptOnClipboard == false)
        #expect(settings.playsSounds == true)
        #expect(settings.launchAtLogin == false)
        #expect(settings.hotkeyShortcut == nil)
        #expect(hotkey.calls.filter { $0 == .resetShortcut }.count == 1)
        #expect(launchAtLogin.calls == [.set(false)])
    }

    @Test("reset keeps the model choice and the onboarding record")
    func resetKeepsUntouchables() {
        settings.activeModelID = "parakeet-v3"
        settings.hasCompletedOnboarding = true
        makeViewModel().resetToDefaults()
        #expect(settings.activeModelID == "parakeet-v3")
        #expect(settings.hasCompletedOnboarding)
    }

    @Test("the language list puts System default first, names in their own words")
    func languageOptions() {
        let rig = CoordinatorTestRig.make()
        _ = rig
        let viewModel = SettingsViewModel(
            settings: FakeSettings(), hotkey: FakeHotkey(),
            launchAtLogin: FakeLaunchAtLogin(), language: FakeAppLanguage()
        )
        let options = viewModel.languageOptions
        #expect(options.first?.code == nil)
        #expect(options.map(\.name).first == "System default (Deutsch)")
        #expect(options.count == 4)
        #expect(options[1].name == "English")
        #expect(options[2].name == "Français")
        #expect(options[3].name == "Deutsch")
    }

    @Test("the caption explains English fallback for an unsupported Mac language")
    func languageCaptionFallback() {
        let language = FakeAppLanguage()
        language.systemIsSupported = false
        let viewModel = SettingsViewModel(
            settings: FakeSettings(), hotkey: FakeHotkey(),
            launchAtLogin: FakeLaunchAtLogin(), language: language
        )
        #expect(viewModel.languageCaption
            == "Your Mac's language isn't available yet, so Super Yap uses English.")
        language.systemIsSupported = true
        #expect(viewModel.languageCaption == "Shown after Super Yap relaunches.")
    }

    @Test("systemResolved falls back to English when nothing matches")
    func systemResolvedFallback() {
        let service = AppLanguageService(bundle: .main, defaults: .standard)
        #expect(service.systemResolved == Bundle.preferredLocalizations(
            from: service.available,
            forPreferences: []
        ).first ?? "en")
        #expect(service.available.isEmpty == false)
    }

    @Test("picking a language writes through and asks to relaunch")
    func selectLanguage() async {
        let language = FakeAppLanguage()
        var relaunched = false
        let viewModel = await MainActor.run {
            SettingsViewModel(
                settings: FakeSettings(), hotkey: FakeHotkey(),
                launchAtLogin: FakeLaunchAtLogin(), language: language,
                relaunch: { relaunched = true }
            )
        }
        await MainActor.run { viewModel.selectLanguage("fr") }
        #expect(language.selects == ["fr"])
        #expect(language.selected == "fr")
        #expect(relaunched == false)
        await MainActor.run { viewModel.confirmRelaunch() }
        #expect(relaunched)
    }

}
