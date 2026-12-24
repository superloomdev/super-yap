//
//  HotkeyService.swift
//  Hotkey module: `HotkeyBackend` over the real `KeyboardShortcuts` package and a Carbon tap.
//

import CoreGraphics
import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Shortcut {

    /// The factory default toggle binding, Option+Space (SPEC §3,
    /// `docs/ui.md`). Computed rather than `static let`: `Shortcut` is
    /// not `Sendable`, so a shared stored constant would trip strict
    /// concurrency.
    static var toggleDefault: KeyboardShortcuts.Shortcut {
        KeyboardShortcuts.Shortcut(.space, modifiers: [.option])
    }

}

/// `HotkeyBackend` over the real `KeyboardShortcuts` package and a
/// `CGEventTap` for Escape — the only place those APIs are touched.
/// `import AppKit` stays out of this module (`docs/architecture.md`
/// "Module rules"); CoreGraphics covers everything here.
public final class SystemHotkeyBackend: HotkeyBackend {

    /// Creates the live backend.
    public init() {}

    public func setShortcut(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name) {
        KeyboardShortcuts.setShortcut(shortcut, for: name)
    }

    public func shortcut(for name: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
        KeyboardShortcuts.getShortcut(for: name)
    }

    public func onKeyUp(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        KeyboardShortcuts.onKeyUp(for: name, action: action)
    }

    public func removeAllHandlers() {
        KeyboardShortcuts.removeAllHandlers()
    }

    /// Installs a `.cgSessionEventTap` listen-only tap on key-down
    /// events, attached to the main run loop. The callback is
    /// C-convention (no captures): the handler box travels through
    /// `userInfo`, and `tapDisabledByTimeout`/`tapDisabledByUserInput`
    /// re-enable the tap instead of dropping monitoring
    /// (`docs/architecture.md` "Threading hazards"). The event is always
    /// passed through — Escape must keep working for the frontmost app.
    public func installEscapeMonitor(
        _ handler: @escaping () -> Void,
        onKeyDown: (@Sendable (Int64, CGEventFlags) -> Void)? = nil
    ) -> AnyObject? {
        let context = EscapeTapContext(
            handler: handler, keyDown: onKeyDown
        )
        let contextPointer = Unmanaged.passRetained(context).toOpaque()
        let events = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: events,
            callback: { _, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let context = Unmanaged<EscapeTapContext>.fromOpaque(userInfo)
                    .takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = context.tap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }
                if type == .keyDown {
                    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                    if keyCode == Int64(KeyboardShortcuts.Key.escape.rawValue) {
                        context.handler()
                    }
                    context.keyDown?(keyCode, event.flags)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: contextPointer
        ) else {
            Unmanaged<EscapeTapContext>.fromOpaque(contextPointer).release()
            return nil
        }
        context.tap = tap
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            Unmanaged<EscapeTapContext>.fromOpaque(contextPointer).release()
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return EscapeTapMonitor(contextPointer: contextPointer, tap: tap, source: source)
    }

    public func removeEscapeMonitor(_ token: AnyObject) {
        (token as? EscapeTapMonitor)?.invalidate()
    }

}

/// Mutable box handed to the tap callback through `userInfo` — C
/// callbacks cannot capture. Retained for the tap's lifetime and
/// released by `EscapeTapMonitor.invalidate()`.
private final class EscapeTapContext {

    /// Called on each Escape key-down.
    let handler: () -> Void
    /// Called on every key-down — the menu-open shortcut watch.
    let keyDown: ((Int64, CGEventFlags) -> Void)?
    /// Back-reference so `tapDisabled*` events can re-enable the tap.
    var tap: CFMachPort?

    init(
        handler: @escaping () -> Void,
        keyDown: ((Int64, CGEventFlags) -> Void)? = nil
    ) {
        self.handler = handler
        self.keyDown = keyDown
    }

}

/// Opaque token owning an installed Escape tap, returned by
/// `SystemHotkeyBackend.installEscapeMonitor` and consumed by
/// `removeEscapeMonitor`.
final class EscapeTapMonitor {

    private let contextPointer: UnsafeMutableRawPointer
    private let tap: CFMachPort
    private let source: CFRunLoopSource
    private var installed = true

    fileprivate init(contextPointer: UnsafeMutableRawPointer, tap: CFMachPort, source: CFRunLoopSource) {
        self.contextPointer = contextPointer
        self.tap = tap
        self.source = source
    }

    /// Disables the tap, detaches it from the main run loop, and balances
    /// the `passRetained` context. Idempotent.
    func invalidate() {
        guard installed else { return }
        installed = false
        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        CFMachPortInvalidate(tap)
        Unmanaged<EscapeTapContext>.fromOpaque(contextPointer).release()
    }

}

/// `HotkeyMonitoring` over an injected `HotkeyBackend`.
///
/// `presses`/`escapes` live for the service's lifetime. Carbon callbacks
/// hop to the main actor. Tap callbacks run in main-run-loop common
/// modes so they can deliver while a menu tracks
/// (`docs/architecture.md` "Threading hazards").
@MainActor
public final class HotkeyService: HotkeyMonitoring {

    /// Registration name of the dictation toggle binding. Computed —
    /// `KeyboardShortcuts.Name` is not `Sendable`, so a `static let`
    /// would trip strict concurrency.
    public static var toggleName: KeyboardShortcuts.Name {
        KeyboardShortcuts.Name("toggleDictation")
    }

    private let backend: any HotkeyBackend
    private let clock: any Clocking
    /// The last press the tap path yielded — a held Carbon press lands
    /// right after the menu closes; within 400 ms it is the same chord
    /// (`docs/flows.md`).
    private var lastTapPress: Duration?
    /// `var` because `SettingsProviding` is not class-bound — mutating
    /// `hotkeyShortcut` needs write access to the existential itself.
    private var settings: any SettingsProviding

    private let pressStream: AsyncStream<Void>
    private let pressContinuation: AsyncStream<Void>.Continuation
    private let escapeStream: AsyncStream<Void>
    private let escapeContinuation: AsyncStream<Void>.Continuation

    /// Token of the installed Escape tap; `nil` while not monitoring.
    private var escapeMonitor: AnyObject?
    /// Guards against a second `start()` re-registering handlers.
    private var started = false

    /// Creates the service.
    /// - Parameters:
    ///   - settings: persists `hotkeyShortcut` (serialized binding);
    ///     `nil` means the Option+Space default.
    ///   - backend: OS seam (`SystemHotkeyBackend` in production, a fake
    ///     in tests).
    public init(
        settings: any SettingsProviding,
        backend: any HotkeyBackend = SystemHotkeyBackend(),
        clock: any Clocking = SystemClock()
    ) {
        self.backend = backend
        self.clock = clock
        self.settings = settings
        (pressStream, pressContinuation) = AsyncStream.makeStream(of: Void.self)
        (escapeStream, escapeContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    public var presses: AsyncStream<Void> {
        pressStream
    }

    public var escapes: AsyncStream<Void> {
        escapeStream
    }

    /// `true` while a menu is open — the Escape tap watches for the
    /// chord because macOS holds the Carbon hotkey during tracking
    /// (`docs/flows.md`).
    public var menuOpen = false
    /// Set by the menu delegate while a menu is open; the tap calls it
    /// when the chord matches (`menu.cancelTracking()`).
    public var menuTrackingCancel: (() -> Void)?

    /// Setter installs/removes the Escape tap; getter reports whether a
    /// tap is actually installed (a failed install reads back `false`).
    public var escapeMonitoringEnabled: Bool {
        get { escapeMonitor != nil }
        set { newValue ? installEscapeTap() : removeEscapeTap() }
    }

    /// Printable current binding; falls back to the default's description
    /// when nothing is applied yet (e.g. before `start()`).
    public var shortcutDescription: String {
        (backend.shortcut(for: Self.toggleName) ?? .toggleDefault).description
    }

    /// The binding registered with the backend, `nil` → the Option+Space
    /// default applies.
    public var currentShortcut: KeyboardShortcuts.Shortcut? {
        backend.shortcut(for: Self.toggleName)
    }

    /// Applies the persisted binding when it decodes, otherwise ensures
    /// the Option+Space default is installed when nothing is bound — then
    /// registers the key-up handler feeding `presses`. Idempotent.
    public func start() {
        guard started == false else { return }
        started = true
        let storedShortcut = settings.hotkeyShortcut
            .flatMap { try? JSONDecoder().decode(KeyboardShortcuts.Shortcut.self, from: $0) }
        if let storedShortcut {
            backend.setShortcut(storedShortcut, for: Self.toggleName)
        } else if backend.shortcut(for: Self.toggleName) == nil {
            backend.setShortcut(.toggleDefault, for: Self.toggleName)
        }
        backend.onKeyUp(for: Self.toggleName) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                // The tap path just yielded this chord — the held
                // Carbon press arriving on menu close is a duplicate.
                let isDuplicate = self.lastTapPress
                    .map { self.clock.now() - $0 < .milliseconds(400) }
                    ?? false
                if isDuplicate {
                    self.lastTapPress = nil
                    return
                }
                self.pressContinuation.yield()
            }
        }
    }

    /// Unregisters the hotkey handler and tears down the Escape tap.
    /// Idempotent.
    public func stop() {
        guard started else { return }
        started = false
        escapeMonitoringEnabled = false
        backend.removeAllHandlers()
    }

    /// Decodes the `KeyboardShortcuts.Shortcut` payload, applies it via
    /// the backend, and persists the same bytes through settings.
    /// Malformed payloads are ignored — the previous binding stays
    /// (spec-silent; smallest safe behavior, noted in
    /// `__dev__/notes/questions.md`).
    public func set(shortcutData: Data) {
        guard let shortcut = try? JSONDecoder()
            .decode(KeyboardShortcuts.Shortcut.self, from: shortcutData)
        else { return }
        backend.setShortcut(shortcut, for: Self.toggleName)
        settings.hotkeyShortcut = shortcutData
    }

    /// Restores Option+Space and persists the encoded default so the
    /// stored payload always describes the active binding.
    public func resetShortcut() {
        backend.setShortcut(.toggleDefault, for: Self.toggleName)
        settings.hotkeyShortcut = try? JSONEncoder()
            .encode(KeyboardShortcuts.Shortcut.toggleDefault)
    }

    /// Runs `work` on the main run loop in common modes — unlike a
    /// `Task { @MainActor }`, which can sit until menu tracking ends,
    /// this fires mid-tracking so a menu-open press replays now
    /// (`docs/flows.md`).
    private nonisolated static func performOnMainDuringTracking(
        _ work: @escaping @MainActor () -> Void
    ) {
        CFRunLoopPerformBlock(
            CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue
        ) {
            guard Thread.isMainThread else { return }
            // Keep common-mode delivery without querying the Swift executor.
            withoutActuallyEscaping(work) { body in
                let call = unsafeBitCast(body, to: (() -> Void).self)
                call()
            }
        }
        CFRunLoopWakeUp(CFRunLoopGetMain())
    }

    /// Installs the Escape tap, bouncing each press onto the main actor
    /// before it reaches `escapes`.
    private func installEscapeTap() {
        guard escapeMonitor == nil else { return }
        escapeMonitor = backend.installEscapeMonitor { [weak self] in
            Self.performOnMainDuringTracking { self?.escapeContinuation.yield() }
        } onKeyDown: { [weak self] keyCode, flags in
            Self.performOnMainDuringTracking {
                self?.menuKeyDown(keyCode: keyCode, flags: flags)
            }
        }
    }

    /// While a menu is open, a matching key-down cancels the tracking
    /// and yields a press — the Carbon hotkey is held by the system
    /// (`docs/flows.md`).
    private func menuKeyDown(keyCode: Int64, flags: CGEventFlags) {
        guard menuOpen,
              let shortcut = currentShortcut,
              ShortcutMatcher.matches(
                  keyCode: keyCode, flags: flags, shortcut: shortcut
              ) else { return }
        menuTrackingCancel?()
        lastTapPress = clock.now()
        pressContinuation.yield()
    }

    /// Removes the installed Escape tap, if any.
    private func removeEscapeTap() {
        guard let monitor = escapeMonitor else { return }
        escapeMonitor = nil
        backend.removeEscapeMonitor(monitor)
    }

}
