//
//  HotkeyTests.swift
//  Hotkey module tests.
//

import Foundation
import KeyboardShortcuts
@testable import SuperYap
import Testing

/// `HotkeyService` over `FakeHotkeyBackend` + `FakeSettings`: binding
/// application/persist, press + escape streams, and the escape-monitoring
/// gate — all without a real Carbon registration or `CGEventTap`.
@MainActor
struct HotkeyServiceTests {

    /// The service plus the fake backend and settings it observes.
    private struct Fixture {

        let service: HotkeyService
        let backend: FakeHotkeyBackend
        let settings: FakeSettings

    }

    private func makeFixture() -> Fixture {
        let backend = FakeHotkeyBackend()
        let settings = FakeSettings()
        return Fixture(
            service: HotkeyService(settings: settings, backend: backend),
            backend: backend,
            settings: settings
        )
    }

    @Test("a stored shortcut payload is applied on start")
    func storedShortcutApplied() throws {
        let backend = FakeHotkeyBackend()
        let settings = FakeSettings()
        let stored = KeyboardShortcuts.Shortcut(.d, modifiers: [.command])
        settings.hotkeyShortcut = try JSONEncoder().encode(stored)
        let service = HotkeyService(settings: settings, backend: backend)
        service.start()
        #expect(backend.appliedShortcut == stored)
        #expect(backend.calls.contains(.onKeyUp))
    }

    @Test("without a stored shortcut the Option+Space default is installed on start")
    func defaultInstalledOnStart() {
        let fixture = makeFixture()
        fixture.service.start()
        #expect(fixture.backend.appliedShortcut == .toggleDefault)
        #expect(fixture.backend.appliedShortcut?.key == .space)
    }

    @Test("an existing backend binding is not clobbered by the default")
    func existingBindingKept() {
        let fixture = makeFixture()
        let existing = KeyboardShortcuts.Shortcut(.k, modifiers: [.command, .option])
        fixture.backend.appliedShortcut = existing
        fixture.service.start()
        #expect(fixture.backend.appliedShortcut == existing)
        #expect(fixture.backend.calls.contains(.setShortcut(existing)) == false)
        #expect(fixture.backend.calls.contains(.setShortcut(nil)) == false)
    }

    @Test("a key-up on the binding delivers one element on presses")
    func pressEmits() async {
        let fixture = makeFixture()
        fixture.service.start()
        var iterator = fixture.service.presses.makeAsyncIterator()
        fixture.backend.fireKeyUp()
        await Task.megaYield()
        #expect(await iterator.next() != nil)
    }

    @Test("escapes only flow while escape monitoring is enabled")
    func escapesAreGated() async {
        let fixture = makeFixture()
        fixture.service.start()
        var iterator = fixture.service.escapes.makeAsyncIterator()
        #expect(fixture.service.escapeMonitoringEnabled == false)
        #expect(fixture.backend.escapeHandler == nil)
        fixture.backend.fireEscape()
        await Task.megaYield()
        fixture.service.escapeMonitoringEnabled = true
        fixture.backend.fireEscape()
        await Task.megaYield()
        #expect(await iterator.next() != nil)
    }

    @Test("enabling escape monitoring installs the tap and disabling removes it")
    func escapeToggleInstallsAndRemoves() {
        let fixture = makeFixture()
        fixture.service.escapeMonitoringEnabled = true
        #expect(fixture.service.escapeMonitoringEnabled)
        #expect(fixture.backend.escapeHandler != nil)
        fixture.service.escapeMonitoringEnabled = false
        #expect(fixture.service.escapeMonitoringEnabled == false)
        #expect(fixture.backend.escapeHandler == nil)
        #expect(fixture.backend.calls == [.installEscapeMonitor, .removeEscapeMonitor])
    }

    @Test("a tap that cannot be created reads back as not enabled")
    func failedInstallReadsFalse() {
        let fixture = makeFixture()
        fixture.backend.canInstallEscapeMonitor = false
        fixture.service.escapeMonitoringEnabled = true
        #expect(fixture.service.escapeMonitoringEnabled == false)
        #expect(fixture.backend.calls == [.installEscapeMonitor])
    }

    @Test("stop unregisters handlers and removes the escape tap")
    func stopCleansUp() {
        let fixture = makeFixture()
        fixture.service.start()
        fixture.service.escapeMonitoringEnabled = true
        fixture.service.stop()
        #expect(fixture.backend.calls.contains(.removeAllHandlers))
        #expect(fixture.backend.calls.contains(.removeEscapeMonitor))
        #expect(fixture.service.escapeMonitoringEnabled == false)
        #expect(fixture.backend.keyUpAction == nil)
    }

    @Test("set(shortcutData:) applies the decoded shortcut and persists the payload")
    func setAppliesAndPersists() throws {
        let fixture = makeFixture()
        let shortcut = KeyboardShortcuts.Shortcut(.k, modifiers: [.command, .shift])
        let data = try JSONEncoder().encode(shortcut)
        fixture.service.set(shortcutData: data)
        #expect(fixture.backend.appliedShortcut == shortcut)
        #expect(fixture.settings.hotkeyShortcut == data)
        #expect(fixture.settings.setCalls == ["hotkeyShortcut"])
    }

    @Test("malformed shortcut data leaves the binding and settings untouched")
    func malformedDataIgnored() {
        let fixture = makeFixture()
        fixture.service.set(shortcutData: Data("not a shortcut".utf8))
        #expect(fixture.backend.appliedShortcut == nil)
        #expect(fixture.settings.hotkeyShortcut == nil)
        #expect(fixture.settings.setCalls.isEmpty)
    }

    @Test("resetShortcut restores Option+Space and persists the encoded default")
    func resetRestoresDefault() throws {
        let fixture = makeFixture()
        fixture.service.resetShortcut()
        #expect(fixture.backend.appliedShortcut == .toggleDefault)
        let decoded = try JSONDecoder().decode(
            KeyboardShortcuts.Shortcut.self,
            from: fixture.settings.hotkeyShortcut ?? Data()
        )
        #expect(decoded == .toggleDefault)
        #expect(fixture.settings.setCalls == ["hotkeyShortcut"])
    }

    @Test("shortcutDescription reflects the applied binding")
    func descriptionFollowsBinding() {
        let fixture = makeFixture()
        let shortcut = KeyboardShortcuts.Shortcut(.d, modifiers: [.command])
        fixture.backend.appliedShortcut = shortcut
        #expect(fixture.service.shortcutDescription == shortcut.description)
    }

}

/// `FakeHotkey` as protocol consumers use it.
@MainActor
struct FakeHotkeyTests {

    @Test("emitPress delivers one element on presses")
    func emitPress() async {
        let fake = FakeHotkey()
        var iterator = fake.presses.makeAsyncIterator()
        fake.emitPress()
        #expect(await iterator.next() != nil)
    }

    @Test("emitEscape delivers one element on escapes")
    func emitEscape() async {
        let fake = FakeHotkey()
        var iterator = fake.escapes.makeAsyncIterator()
        fake.emitEscape()
        #expect(await iterator.next() != nil)
    }

    @Test("calls are recorded in order including flag changes")
    func recordsCalls() {
        let fake = FakeHotkey()
        fake.start()
        fake.escapeMonitoringEnabled = true
        fake.set(shortcutData: Data([1, 2, 3]))
        fake.resetShortcut()
        fake.stop()
        #expect(fake.calls == [
            .start,
            .setEscapeMonitoring(true),
            .set(Data([1, 2, 3])),
            .resetShortcut,
            .stop
        ])
    }

    @Test("a Carbon press within 400 ms of a tap press is dropped")
    func tapCarbonDedup() async {
        let backend = FakeHotkeyBackend()
        let clock = TestClock()
        let service = HotkeyService(
            settings: FakeSettings(), backend: backend, clock: clock
        )
        service.start()
        service.escapeMonitoringEnabled = true
        var presses = 0
        let task = Task {
            for await _ in service.presses {
                presses += 1
            }
        }
        service.menuOpen = true
        service.menuTrackingCancel = { #expect(Thread.isMainThread) }
        let key = Int64(KeyboardShortcuts.Key.space.rawValue)
        backend.keyDownHandler?(key, .maskAlternate)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(presses == 1)
        service.menuOpen = false
        // The held Carbon press lands 100 ms after the tap's.
        clock.advance(by: .milliseconds(100))
        backend.fireKeyUp()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(presses == 1)
        // 500 ms later the next chord is a fresh press.
        clock.advance(by: .milliseconds(500))
        backend.fireKeyUp()
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()
        #expect(presses == 2)
    }

}
