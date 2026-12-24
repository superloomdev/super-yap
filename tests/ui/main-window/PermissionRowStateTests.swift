//
//  PermissionRowStateTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `PermissionRowState` — the pure mapping from the two permission enums
/// onto the shared row's three display states.
struct PermissionRowStateTests {

    @Test("microphone maps granted, needed, and denied")
    func microphone() {
        #expect(PermissionRowState.state(microphone: .granted) == .granted)
        #expect(PermissionRowState.state(microphone: .notDetermined) == .needed)
        #expect(PermissionRowState.state(microphone: .denied) == .denied)
        #expect(PermissionRowState.state(microphone: .restricted) == .denied)
    }

    @Test("accessibility maps trusted to granted and untrusted to needed")
    func accessibility() {
        #expect(PermissionRowState.state(accessibility: .trusted) == .granted)
        #expect(PermissionRowState.state(accessibility: .notTrusted) == .needed)
    }

    @Test("the microphone factory picks the action title per state")
    func microphoneFactory() {
        let needed = PermissionRowModel.microphone(
            .notDetermined, title: "Microphone", why: "why"
        )
        #expect(needed.actionTitle == "Allow…")
        #expect(needed.state == .needed)

        let denied = PermissionRowModel.microphone(
            .denied, title: "Microphone", why: "why"
        )
        #expect(denied.actionTitle == "Open System Settings")
        #expect(denied.state == .denied)

        let restricted = PermissionRowModel.microphone(
            .restricted, title: "Microphone", why: "why"
        )
        #expect(restricted.actionTitle == "Open System Settings")

        let granted = PermissionRowModel.microphone(
            .granted, title: "Microphone", why: "why"
        )
        #expect(granted.actionTitle == nil)
        #expect(granted.state == .granted)
    }

    @Test("the accessibility factory carries the relaunch hint only while untrusted")
    func accessibilityFactory() {
        let untrusted = PermissionRowModel.accessibility(
            .notTrusted, title: "Accessibility", why: "why"
        )
        #expect(untrusted.actionTitle == "Allow…")
        #expect(untrusted.hint == PermissionRowModel.accessibilityRelaunchHint)
        #expect(untrusted.state == .needed)

        let trusted = PermissionRowModel.accessibility(
            .trusted, title: "Accessibility", why: "why"
        )
        #expect(trusted.actionTitle == nil)
        #expect(trusted.hint == nil)
        #expect(trusted.state == .granted)
    }

}
