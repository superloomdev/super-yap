//
//  PermissionsViewModelTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `PermissionsViewModel` behavior — the `PermissionRowModel` it emits
/// per permission state plus the fix-action routing. Fakes only.
@MainActor
struct PermissionsViewModelTests {

    private let permissions = FakePermissions()

    private func makeViewModel() -> PermissionsViewModel {
        PermissionsViewModel(permissions: permissions)
    }

    // MARK: - Microphone row

    @Test("granted microphone shows Granted with no fix")
    func micGranted() {
        permissions.microphone = .granted
        let row = makeViewModel().microphoneRow
        #expect(row.state == .granted)
        #expect(row.actionTitle == nil)
        #expect(row.why == "Hears you while you dictate.")
    }

    @Test("undetermined microphone offers the system prompt")
    func micNotDetermined() {
        permissions.microphone = .notDetermined
        let row = makeViewModel().microphoneRow
        #expect(row.state == .needed)
        #expect(row.actionTitle == "Allow…")
    }

    @Test("denied microphone offers the settings deep link")
    func micDenied() {
        permissions.microphone = .denied
        let row = makeViewModel().microphoneRow
        #expect(row.state == .denied)
        #expect(row.actionTitle == "Open System Settings")
        #expect(row.why == "Turned off in System Settings.")
    }

    // MARK: - Accessibility row

    @Test("trusted accessibility shows Granted with no fix")
    func axTrusted() {
        permissions.accessibility = .trusted
        let row = makeViewModel().accessibilityRow
        #expect(row.state == .granted)
        #expect(row.actionTitle == nil)
    }

    @Test("untrusted accessibility offers Allow (system prompt first)")
    func axNotTrusted() {
        permissions.accessibility = .notTrusted
        let row = makeViewModel().accessibilityRow
        #expect(row.state == .needed)
        #expect(row.actionTitle == "Allow…")
    }

    @Test("rows come in microphone-then-accessibility order")
    func rowOrder() {
        #expect(makeViewModel().rows.map(\.kind) == [.microphone, .accessibility])
    }

    // MARK: - Actions

    @Test("undetermined mic action resolves the permission")
    func micActionRequests() async {
        permissions.microphone = .notDetermined
        await makeViewModel().performPrimaryAction(.microphone).value
        #expect(permissions.calls == [.resolve(.microphone)])
    }

    @Test("denied mic action resolves, then opens Settings on refusal")
    func micActionOpensSettings() async {
        permissions.microphone = .denied
        permissions.requestResult = false
        let task = makeViewModel().performPrimaryAction(.microphone)
        await task.value
        #expect(permissions.calls == [.resolve(.microphone), .openSystemSettings(.microphone)])
    }

    @Test("untrusted accessibility action resolves and opens System Settings")
    func axActionOpensSettings() async {
        permissions.accessibility = .notTrusted
        await makeViewModel().performPrimaryAction(.accessibility).value
        #expect(permissions.calls == [.resolve(.accessibility), .openSystemSettings(.accessibility)])
    }

    @Test("secondary action opens the deep link")
    func secondaryAction() {
        makeViewModel().performSecondaryAction(.accessibility)
        #expect(permissions.calls == [.openSystemSettings(.accessibility)])
    }

}
