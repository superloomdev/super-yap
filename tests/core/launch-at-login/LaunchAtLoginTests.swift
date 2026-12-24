//
//  LaunchAtLoginTests.swift
//  Launch at login module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `LaunchAtLoginService` over `FakeLaunchAtLoginBackend`: status mapping,
/// register/unregister routing, error wrapping, and the always-calls
/// idempotency contract.
struct LaunchAtLoginServiceTests {

    private func makeService(
        enabled: Bool = false
    ) -> (LaunchAtLoginService, FakeLaunchAtLoginBackend) {
        let backend = FakeLaunchAtLoginBackend()
        backend.enabled = enabled
        return (LaunchAtLoginService(backend: backend), backend)
    }

    @Test("isEnabled maps an enabled backend status to true")
    func enabledMapsTrue() {
        let (service, _) = makeService(enabled: true)
        #expect(service.isEnabled)
    }

    @Test("isEnabled maps a non-enabled backend status to false")
    func disabledMapsFalse() {
        let (service, _) = makeService(enabled: false)
        #expect(service.isEnabled == false)
    }

    @Test("isEnabled reads the backend live on each access")
    func statusIsLive() {
        let (service, backend) = makeService()
        _ = service.isEnabled
        backend.enabled = true
        #expect(service.isEnabled)
        #expect(backend.calls == [.status, .status])
    }

    @Test("set(true) registers with the backend")
    func setTrueRegisters() throws {
        let (service, backend) = makeService()
        try service.set(true)
        #expect(backend.calls == [.register])
    }

    @Test("set(false) unregisters with the backend")
    func setFalseUnregisters() throws {
        let (service, backend) = makeService(enabled: true)
        try service.set(false)
        #expect(backend.calls == [.unregister])
    }

    @Test("set calls the backend even when already in the desired state")
    func setIsNotShortCircuited() throws {
        let (service, backend) = makeService(enabled: true)
        try service.set(true)
        #expect(backend.calls == [.register])
    }

    @Test("a register failure surfaces as registrationFailed")
    func registerError() {
        let (service, backend) = makeService()
        backend.error = StubError()
        #expect(throws: LaunchAtLoginError.registrationFailed("StubError()")) {
            try service.set(true)
        }
    }

    @Test("an unregister failure surfaces as unregistrationFailed")
    func unregisterError() {
        let (service, backend) = makeService()
        backend.error = StubError()
        #expect(throws: LaunchAtLoginError.unregistrationFailed("StubError()")) {
            try service.set(false)
        }
    }

    @Test("a backend LaunchAtLoginError passes through unwrapped")
    func launchErrorPassesThrough() {
        let (service, backend) = makeService()
        backend.error = LaunchAtLoginError.registrationFailed("inner")
        #expect(throws: LaunchAtLoginError.registrationFailed("inner")) {
            try service.set(true)
        }
    }

}

/// `FakeLaunchAtLogin` used the way sibling modules consume the protocol.
struct FakeLaunchAtLoginTests {

    @Test("the fake serves its canned state through the protocol")
    func cannedState() {
        let fake = FakeLaunchAtLogin()
        fake.isEnabled = true
        let controller: any LaunchAtLoginControlling = fake
        #expect(controller.isEnabled)
    }

    @Test("the fake records set calls in order")
    func recordsCalls() throws {
        let fake = FakeLaunchAtLogin()
        try fake.set(true)
        try fake.set(false)
        #expect(fake.calls == [.set(true), .set(false)])
    }

    @Test("the fake propagates its canned error")
    func cannedError() {
        let fake = FakeLaunchAtLogin()
        fake.error = LaunchAtLoginError.registrationFailed("canned")
        #expect(throws: LaunchAtLoginError.registrationFailed("canned")) {
            try fake.set(true)
        }
    }

}
