//
//  FakeHotkey.swift
//  Test support: Recorded-call `HotkeyBackend` that captures the registered callbacks.
//

import CoreGraphics
import Foundation
import KeyboardShortcuts
@testable import SuperYap

/// Recorded-call `HotkeyBackend`: captures the registered callbacks so
/// tests can fire key events without a real Carbon registration or
/// `CGEventTap`.
final class FakeHotkeyBackend: HotkeyBackend {

    /// Every backend call, in order.
    enum Call: Equatable {

        case setShortcut(KeyboardShortcuts.Shortcut?)
        case shortcut
        case onKeyUp
        case removeAllHandlers
        case installEscapeMonitor
        case removeEscapeMonitor

    }

    private(set) var calls: [Call] = []

    /// Binding last applied via `setShortcut`; returned by `shortcut(for:)`.
    var appliedShortcut: KeyboardShortcuts.Shortcut?
    /// The key-up action `HotkeyService` registered through `onKeyUp`.
    private(set) var keyUpAction: (() -> Void)?
    /// The per-key-down callback the service registers for the
    /// menu-open shortcut watch; tests fire it to simulate a tap event.
    var keyDownHandler: ((Int64, CGEventFlags) -> Void)?

    /// The handler last installed via `installEscapeMonitor`; `nil` after
    /// `removeEscapeMonitor` or when installation fails.
    private(set) var escapeHandler: (() -> Void)?
    /// Set false to simulate a tap that cannot be created (e.g. missing
    /// Accessibility trust).
    var canInstallEscapeMonitor = true

    /// Token handed to `removeEscapeMonitor` — identity only.
    private let monitorToken = NSObject()

    func setShortcut(_ shortcut: KeyboardShortcuts.Shortcut?, for _: KeyboardShortcuts.Name) {
        calls.append(.setShortcut(shortcut))
        appliedShortcut = shortcut
    }

    func shortcut(for _: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
        calls.append(.shortcut)
        return appliedShortcut
    }

    func onKeyUp(for _: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        calls.append(.onKeyUp)
        keyUpAction = action
    }

    func removeAllHandlers() {
        calls.append(.removeAllHandlers)
        keyUpAction = nil
    }

    func installEscapeMonitor(
        _ handler: @escaping () -> Void,
        onKeyDown: (@Sendable (Int64, CGEventFlags) -> Void)? = nil
    ) -> AnyObject? {
        calls.append(.installEscapeMonitor)
        guard canInstallEscapeMonitor else { return nil }
        escapeHandler = handler
        keyDownHandler = onKeyDown
        return monitorToken
    }

    func removeEscapeMonitor(_: AnyObject) {
        calls.append(.removeEscapeMonitor)
        escapeHandler = nil
    }

    /// Simulates the hotkey being released.
    func fireKeyUp() {
        keyUpAction?()
    }

    /// Simulates an Escape key-down reaching the tap — a no-op unless a
    /// monitor is installed, matching real tap behavior.
    func fireEscape() {
        escapeHandler?()
    }

}

/// Recorded-call `HotkeyMonitoring` for coordinator/UI consumers —
/// `emitPress`/`emitEscape` drive the streams directly.
@MainActor
final class FakeHotkey: HotkeyMonitoring {

    /// Every call, in order.
    enum Call: Equatable {

        case start
        case stop
        case set(Data)
        case resetShortcut
        case setEscapeMonitoring(Bool)

    }

    private(set) var calls: [Call] = []

    /// Backing storage for `escapeMonitoringEnabled`.
    private var escapeMonitoring = false

    /// Whether a menu is open — set transitions are recorded.
    var menuOpen = false
    /// The menu-tracking cancellation hook (`docs/flows.md`).
    var menuTrackingCancel: (() -> Void)?

    /// Whether Escape monitoring is enabled; set transitions are recorded.
    var escapeMonitoringEnabled: Bool {
        get { escapeMonitoring }
        set {
            escapeMonitoring = newValue
            calls.append(.setEscapeMonitoring(newValue))
        }
    }

    /// Settable printable binding shown to consumers.
    var shortcutDescription = "⌥ Space"

    /// Settable binding reported to consumers; `nil` → default applies.
    var currentShortcut: KeyboardShortcuts.Shortcut?

    private let pressStream: AsyncStream<Void>
    private let pressContinuation: AsyncStream<Void>.Continuation
    private let escapeStream: AsyncStream<Void>
    private let escapeContinuation: AsyncStream<Void>.Continuation

    /// Creates the fake with live streams.
    init() {
        (pressStream, pressContinuation) = AsyncStream.makeStream(of: Void.self)
        (escapeStream, escapeContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    var presses: AsyncStream<Void> {
        pressStream
    }

    var escapes: AsyncStream<Void> {
        escapeStream
    }

    /// Delivers one toggle press to `presses` consumers.
    func emitPress() {
        pressContinuation.yield()
    }

    /// Delivers one Escape press to `escapes` consumers.
    func emitEscape() {
        escapeContinuation.yield()
    }

    func start() {
        calls.append(.start)
    }

    func stop() {
        calls.append(.stop)
    }

    func set(shortcutData: Data) {
        calls.append(.set(shortcutData))
    }

    func resetShortcut() {
        calls.append(.resetShortcut)
    }

}
