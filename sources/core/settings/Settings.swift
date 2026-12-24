//
//  Settings.swift
//  Settings module: Visual placement of the recording indicator on screen.
//

import Foundation

/// Visual placement of the recording indicator on screen.
public enum IndicatorPlacement: String, Codable, Sendable, CaseIterable {

    /// Anchored top-center of the focused screen.
    case top
    /// Anchored bottom-center of the focused screen (default).
    case bottom
    /// Indicator never appears; the menu bar icon is the only feedback.
    case hidden

    /// Picker label (`docs/copy.md` "Dictation rows").
    public var title: String {
        switch self {
        case .top: "Top"
        case .bottom: "Bottom"
        case .hidden: "Hidden"
        }
    }

}

/// What the indicator shows inside the glass band while listening
/// (`docs/ui.md` "The indicator"). CaseIterable so the Style picker
/// lists every option.
public enum IndicatorStyle: String, Codable, CaseIterable, Sendable {

    /// The live transcript: committed words solid, in-flight words
    /// dimmed (default).
    case liveWords
    /// Mirrored bars that cool and fade with age.
    case waveform
    /// Three scattered dots per slot, same cooling ramp.
    case particles

    /// Picker label (`docs/copy.md`).
    public var title: String {
        switch self {
        case .liveWords: "Live words"
        case .waveform: "Waveform"
        case .particles: "Particles"
        }
    }

}

/// Store keys backing `SettingsProviding` — also the set the one-time
/// `UserDefaults` → `settings.json` migration imports.
enum SettingsKey: String, CaseIterable {

    case indicatorPlacement
    case indicatorStyle
    case showsFloatingMicButton
    case leaveTranscriptOnClipboard
    case launchAtLogin
    case playsSounds
    case escapeCancels
    case pressReturnAfterPaste
    case keepsRecordingsUntilTranscribed
    case activeModelID
    case hasCompletedOnboarding
    case hotkeyShortcut

}

/// Typed read/write of every user setting.
///
/// Storage is `settings.json` under the app-data folder via
/// `KeyValueStoring` (`docs/decisions/0004`); this protocol is the only
/// way modules read or change a setting — no `UserDefaults` calls
/// elsewhere.
public protocol SettingsProviding: Sendable {

    /// Where the dictation indicator anchors. Defaults to `.bottom`.
    var indicatorPlacement: IndicatorPlacement { get set }

    /// What the indicator shows while listening. Defaults to `.liveWords`.
    var indicatorStyle: IndicatorStyle { get set }

    /// Show the floating mic button at the indicator's position — a
    /// click starts a dictation (`docs/ui.md` "Floating Mic Button").
    /// Defaults to false.
    var showsFloatingMicButton: Bool { get set }

    /// When true, the transcript stays on the clipboard after pasting.
    /// When false (default), the previous clipboard is restored.
    var leaveTranscriptOnClipboard: Bool { get set }

    /// The user's launch-at-login preference. The `launch-at-login` module
    /// applies it through `SMAppService`; this is the stored intent.
    var launchAtLogin: Bool { get set }

    /// When true (default), a short system sound marks record start and
    /// user stop (`docs/flows.md` "Sound on start and stop").
    var playsSounds: Bool { get set }

    /// Esc during Transcribing cancels the pending paste (`docs/flows.md`).
    /// Default true.
    var escapeCancels: Bool { get set }

    /// Press Return once after the transcript is pasted. Default false.
    var pressReturnAfterPaste: Bool { get set }

    /// Keep each take on disk until transcribed (default true).
    var keepsRecordingsUntilTranscribed: Bool { get set }

    /// Catalog id of the active model. `nil` = the catalog default
    /// (Parakeet v3).
    var activeModelID: String? { get set }

    /// True once onboarding has been completed *or* skipped. Skipping leaves
    /// the app in degraded mode; the window's banners take over reminding.
    var hasCompletedOnboarding: Bool { get set }

    /// The user's hotkey, serialized (`Codable` `KeyboardShortcuts.Shortcut`).
    /// `nil` means the default, Option+Space.
    var hotkeyShortcut: Data? { get set }

    /// Removes every resettable stored key: `indicatorPlacement`,
    /// `indicatorStyle`, `playsSounds`, `leaveTranscriptOnClipboard`,
    /// `launchAtLogin`, and `hotkeyShortcut` — so each property reads
    /// back its default (decision 0008 reset). `activeModelID`,
    /// `hasCompletedOnboarding`, model files, permissions, and history
    /// are untouched.
    func resetToDefaults()

}
