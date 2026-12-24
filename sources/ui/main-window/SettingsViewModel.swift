//
//  SettingsViewModel.swift
//  Main window module: Decision logic for the Settings tab — bindings and reset.
//

import Foundation
import KeyboardShortcuts
import Observation
import os

/// All decision logic for the Settings tab — the controls bindings and
/// the Reset to Default Settings action (`docs/ui.md` "Settings tab").
@MainActor
@Observable
public final class SettingsViewModel {

    private var settings: any SettingsProviding

    private let language: any AppLanguageControlling
    private let relaunch: @MainActor () -> Void
    private let hotkey: any HotkeyMonitoring
    private let launchAtLogin: any LaunchAtLoginControlling

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "main-window"
    )

    /// Creates the view model.
    public init(
        settings: any SettingsProviding,
        hotkey: any HotkeyMonitoring,
        launchAtLogin: any LaunchAtLoginControlling,
        language: any AppLanguageControlling,
        relaunch: @escaping @MainActor () -> Void = {}
    ) {
        self.settings = settings
        self.hotkey = hotkey
        self.launchAtLogin = launchAtLogin
        self.language = language
        self.relaunch = relaunch
    }

    /// `KeyboardShortcuts.Recorder`'s `onChange` — a captured chord is
    /// persisted via `set(shortcutData:)`; a cleared field (nil)
    /// restores the ⌥ Space default (`docs/flows.md`).
    /// True while the Shortcut row shows the recorder instead of the
    /// keycaps (`docs/ui.md` "Dictation section").
    public private(set) var isEditingShortcut = false

    /// "Change" — swap the keycaps for the recorder. Focusing it pauses
    /// the global shortcut while it listens (`docs/flows.md`).
    public func beginShortcutEdit() {
        isEditingShortcut = true
    }

    /// Back to keycaps — on a recorded/cleared chord, focus loss,
    /// Cancel, or Esc.
    public func endShortcutEdit() {
        isEditingShortcut = false
    }

    /// The current binding as keycap glyphs — `KeyCapRow` renders it.
    public var shortcutCaps: [String] {
        KeyCapRow.caps(for: hotkey.currentShortcut ?? .toggleDefault)
    }

    public func shortcutRecorded(_ shortcut: KeyboardShortcuts.Shortcut?) {
        endShortcutEdit()
        guard let shortcut, let data = try? JSONEncoder().encode(shortcut)
        else {
            hotkey.resetShortcut()
            return
        }
        hotkey.set(shortcutData: data)
    }

    /// Printable current hotkey, e.g. `⌥ Space` — the recorder field's
    /// fallback label and the empty-state hint's binding.
    public var hotkeyDescription: String {
        hotkey.shortcutDescription
    }

    /// The "Sound on start and stop" switch (`docs/flows.md`).
    public var playsSounds: Bool {
        get { settings.playsSounds }
        set { settings.playsSounds = newValue }
    }

    /// The "Esc cancels dictation" switch — persists `escapeCancels`.
    public var escapeCancels: Bool {
        get { settings.escapeCancels }
        set { settings.escapeCancels = newValue }
    }

    /// The "Press Return after pasting" switch — persists
    /// `pressReturnAfterPaste`.
    public var pressReturnAfterPaste: Bool {
        get { settings.pressReturnAfterPaste }
        set { settings.pressReturnAfterPaste = newValue }
    }

    /// "System default" then each bundled language in its own words.
    public var languageOptions: [LanguageOption] {
        AppLanguageService.options(
            for: language.available, resolved: language.systemResolved
        )
    }

    /// The picked code — nil while System default is active.
    public var selectedLanguageCode: String? {
        language.selected
    }

    /// The caption under the row — English-fallback note when the
    /// Mac's language is unsupported (`docs/copy.md`).
    public var languageCaption: String {
        if language.selected == nil, language.systemIsSupported == false {
            return String(localized:
                "Your Mac's language isn't available yet, so Super Yap uses English.")
        }
        return String(localized: "Shown after Super Yap relaunches.")
    }

    /// A pick arms the relaunch prompt (`docs/flows.md` Language row).
    public var askingRelaunch = false

    /// Picks a language — the row's caption says it applies after
    /// relaunch, so the picker offers it immediately.
    public func selectLanguage(_ code: String?) {
        guard code != language.selected else { return }
        language.select(code)
        askingRelaunch = true
    }

    /// The alert's "Relaunch" — opens a second instance, then quits.
    public func confirmRelaunch() {
        askingRelaunch = false
        relaunch()
    }

    /// The "Keep recordings until transcribed" switch.
    public var keepsRecordingsUntilTranscribed: Bool {
        get { settings.keepsRecordingsUntilTranscribed }
        set { settings.keepsRecordingsUntilTranscribed = newValue }
    }

    /// Recording-indicator placement (`top`/`bottom`/`hidden`).
    public var indicatorPlacement: IndicatorPlacement {
        get { settings.indicatorPlacement }
        set { settings.indicatorPlacement = newValue }
    }

    /// Show the floating mic button at the indicator's position
    /// (`docs/ui.md` "Floating Mic Button"). Defaults to false.
    public var showsFloatingMicButton: Bool {
        get { settings.showsFloatingMicButton }
        set { settings.showsFloatingMicButton = newValue }
    }

    /// The Style picker — live words, waveform, or particles;
    /// applies to the next dictation.
    public var indicatorStyle: IndicatorStyle {
        get { settings.indicatorStyle }
        set { settings.indicatorStyle = newValue }
    }

    /// Launch at login — read live from the service, written through it
    /// plus the stored-intent setting (same contract as the menu toggle).
    public var launchAtLoginIsOn: Bool {
        get { launchAtLogin.isEnabled }
        set {
            do {
                try launchAtLogin.set(newValue)
            } catch {
                logger.error("launch-at-login set failed: \(error, privacy: .private)")
            }
            settings.launchAtLogin = launchAtLogin.isEnabled
        }
    }

    /// "Leave transcript on clipboard after pasting".
    public var leaveTranscriptOnClipboard: Bool {
        get { settings.leaveTranscriptOnClipboard }
        set { settings.leaveTranscriptOnClipboard = newValue }
    }

    /// "Reset to Default Settings…" — removes the resettable stored
    /// keys, restores the default shortcut, and switches Open at login
    /// off (decision 0008). The model, permissions, history, and the
    /// onboarding record are untouched. A failed `set` leaves the switch
    /// showing the real state.
    public func resetToDefaults() {
        settings.resetToDefaults()
        hotkey.resetShortcut()
        do {
            try launchAtLogin.set(false)
        } catch {
            logger.error("launch-at-login reset failed: \(error, privacy: .private)")
        }
    }

}
