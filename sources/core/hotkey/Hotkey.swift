//
//  Hotkey.swift
//  Hotkey module: Global dictation hotkey monitoring — the toggle that starts/stops recording.
//

import CoreGraphics
import Foundation
import KeyboardShortcuts

/// Global dictation hotkey monitoring — the toggle that starts/stops a
/// dictation, plus Escape presses while recording (Cancel-via-Esc,
/// `docs/ui.md`, SPEC §3).
///
/// `@MainActor`: `KeyboardShortcuts` handlers fire on the main run loop
/// and the coordinator consuming `presses`/`escapes` is main-actor too.
@MainActor
public protocol HotkeyMonitoring: AnyObject {

    /// One element per toggle press (emitted on hotkey release).
    var presses: AsyncStream<Void> { get }

    /// Escape presses — produced only while `escapeMonitoringEnabled`.
    var escapes: AsyncStream<Void> { get }

    /// Whether Escape presses are being watched. The coordinator sets
    /// this for the duration of a recording so Esc can cancel it. Reads
    /// back whether monitoring is actually active — when Accessibility
    /// trust is missing the tap cannot be installed and this stays
    /// `false`.
    var escapeMonitoringEnabled: Bool { get set }

    /// `true` while a menu is open — macOS holds the Carbon hotkey
    /// during menu tracking, so the Escape tap watches for the chord
    /// instead (`docs/flows.md`).
    var menuOpen: Bool { get set }

    /// Cancels the tracked menu — set by the menu delegate while a
    /// menu is open; the tap calls it when the chord matches.
    var menuTrackingCancel: (() -> Void)? { get set }

    /// Printable form of the current binding, e.g. "⌥ Space" — shown in
    /// the Home tab's recorder field and the indicator's start hint.
    var shortcutDescription: String { get }

    /// The currently applied `KeyboardShortcuts.Shortcut`, `nil` when the
    /// default applies — the keycap recorder's source for the caps it
    /// draws and its non-default reset link.
    var currentShortcut: KeyboardShortcuts.Shortcut? { get }

    /// Applies the stored/default binding and registers the press handler.
    func start()
    /// Unregisters the press handler and any Escape tap.
    func stop()
    /// Applies a new binding from a serialized `KeyboardShortcuts.Shortcut`
    /// (`Codable`) and persists it via `SettingsProviding.hotkeyShortcut`.
    func set(shortcutData: Data)
    /// Restores the default Option+Space binding and persists it.
    func resetShortcut()

}

/// Tiny seam over the `KeyboardShortcuts` package and the Escape
/// `CGEventTap`, so `HotkeyService` is fully testable without a real
/// Carbon registration or event tap (same pattern as
/// `LaunchAtLoginBackend` in `launch-at-login/`).
public protocol HotkeyBackend {

    /// Applies `shortcut` as the global binding for `name`
    /// (`KeyboardShortcuts.setShortcut`); `nil` unbinds.
    func setShortcut(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name)

    /// The current binding for `name` (`KeyboardShortcuts.getShortcut`).
    func shortcut(for name: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut?

    /// Registers `action` for key-up on `name`'s binding
    /// (`KeyboardShortcuts.onKeyUp`). The action is invoked from the
    /// Carbon event delivery path — callers must bounce to the main
    /// actor before touching state (`docs/architecture.md` "Threading
    /// hazards").
    func onKeyUp(for name: KeyboardShortcuts.Name, action: @escaping () -> Void)

    /// Removes every registered handler
    /// (`KeyboardShortcuts.removeAllHandlers`).
    func removeAllHandlers()

    /// Installs a listen-only session event tap calling `handler` on each
    /// Escape key-down — without consuming the event — and `keyDown` on
    /// every key-down (the service checks the chord while a menu is
    /// open). Returns an opaque token for `removeEscapeMonitor`, or
    /// `nil` when the tap cannot be created (e.g. missing Accessibility
    /// trust).
    func installEscapeMonitor(
        _ handler: @escaping () -> Void,
        onKeyDown: (@Sendable (Int64, CGEventFlags) -> Void)?
    ) -> AnyObject?

    /// Removes a tap installed by `installEscapeMonitor`.
    func removeEscapeMonitor(_ token: AnyObject)

}
