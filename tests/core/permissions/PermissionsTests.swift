//
//  PermissionsTests.swift
//  Permissions module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `PermissionService` over `FakePermissionSystem`: the full state matrix —
/// mic request paths, the AX prompt and deep links, and `recheck()`
/// refreshing the observable properties.
@MainActor
struct PermissionServiceTests {

    private func makeService(
        microphone: MicrophonePermission = .notDetermined,
        trusted: Bool = false
    ) -> (PermissionService, FakePermissionSystem) {
        let system = FakePermissionSystem()
        system.microphoneStatus = microphone
        system.trusted = trusted
        return (PermissionService(system: system), system)
    }

    @Test("initial state mirrors the system's current authorization")
    func initialState() {
        let (service, _) = makeService(microphone: .denied, trusted: true)
        #expect(service.microphone == .denied)
        #expect(service.accessibility == .trusted)
    }

    @Test("requesting the microphone when undetermined grants it on approval")
    func requestGrants() async {
        let (service, system) = makeService()
        let granted = await service.requestMicrophone()
        #expect(granted)
        #expect(system.calls.contains(.requestMicrophoneAccess))
        #expect(service.microphone == .granted)
    }

    @Test("requesting the microphone when undetermined denies it on refusal")
    func requestDenied() async {
        let (service, system) = makeService()
        system.requestResult = false
        let granted = await service.requestMicrophone()
        #expect(granted == false)
        #expect(service.microphone == .denied)
    }

    @Test("denied still requests — the call creates the TCC entry")
    func deniedStillRequests() async {
        let (service, system) = makeService(microphone: .denied)
        system.requestResult = false
        let granted = await service.requestMicrophone()
        #expect(granted == false)
        #expect(system.calls.contains(.requestMicrophoneAccess))
    }

    @Test("a restricted microphone returns false without prompting")
    func restrictedSkipsRequest() async {
        let (service, system) = makeService(microphone: .restricted)
        let granted = await service.requestMicrophone()
        #expect(granted == false)
        #expect(system.calls.contains(.requestMicrophoneAccess) == false)
        #expect(service.microphone == .restricted)
    }

    @Test("an already-granted microphone skips the request")
    func grantedSkipsRequest() async {
        let (service, system) = makeService(microphone: .granted)
        let granted = await service.requestMicrophone()
        #expect(granted)
        #expect(system.calls.contains(.requestMicrophoneAccess) == false)
    }

    @Test("the microphone deep link opens the System Settings pane")
    func microphoneDeepLink() throws {
        let (service, system) = makeService()
        service.openSystemSettings(for: .microphone)
        let url = try #require(PermissionKind.microphone.systemSettingsURL)
        #expect(system.calls.contains(.open(url)))
    }

    @Test("the accessibility deep link opens the System Settings pane")
    func accessibilityDeepLink() throws {
        let (service, system) = makeService()
        service.openSystemSettings(for: .accessibility)
        let url = try #require(PermissionKind.accessibility.systemSettingsURL)
        #expect(system.calls.contains(.open(url)))
    }

    @Test("resolve microphone while undetermined requests and grants without opening Settings")
    func resolveMicGranted() async throws {
        let (service, system) = makeService()
        await service.resolve(.microphone)
        #expect(system.calls.contains(.requestMicrophoneAccess))
        #expect(system.calls.contains(.resetPermissionRecord(.microphone)) == false)
        let url = try #require(PermissionKind.microphone.systemSettingsURL)
        #expect(system.calls.contains(.open(url)) == false)
        #expect(service.microphone == .granted)
    }

    @Test("resolve microphone while denied resets the stale row, then requests")
    func resolveMicDenied() async throws {
        let (service, system) = makeService(microphone: .denied)
        system.requestResult = false
        await service.resolve(.microphone)
        let url = try #require(PermissionKind.microphone.systemSettingsURL)
        let resetIndex = try #require(system.calls.firstIndex(of: .resetPermissionRecord(.microphone)))
        let requestIndex = try #require(system.calls.firstIndex(of: .requestMicrophoneAccess))
        #expect(resetIndex < requestIndex)
        #expect(system.calls.contains(.open(url)))
    }

    @Test("resolve microphone while restricted opens Settings without a reset")
    func resolveMicRestricted() async throws {
        let (service, system) = makeService(microphone: .restricted)
        await service.resolve(.microphone)
        let url = try #require(PermissionKind.microphone.systemSettingsURL)
        #expect(system.calls.contains(.resetPermissionRecord(.microphone)) == false)
        #expect(system.calls.contains(.requestMicrophoneAccess) == false)
        #expect(system.calls.contains(.open(url)))
    }

    @Test("resolve microphone while granted is a no-op")
    func resolveMicAlreadyGranted() async throws {
        let (service, system) = makeService(microphone: .granted)
        await service.resolve(.microphone)
        #expect(system.calls.contains(.requestMicrophoneAccess) == false)
        #expect(system.calls.contains(.resetPermissionRecord(.microphone)) == false)
        let url = try #require(PermissionKind.microphone.systemSettingsURL)
        #expect(system.calls.contains(.open(url)) == false)
    }

    @Test("resolve accessibility resets and prompts; the first press does not open Settings")
    func resolveAx() async throws {
        let (service, system) = makeService()
        await service.resolve(.accessibility)
        let url = try #require(PermissionKind.accessibility.systemSettingsURL)
        let resetIndex = try #require(system.calls.firstIndex(of: .resetPermissionRecord(.accessibility)))
        let promptIndex = try #require(system.calls.firstIndex(of: .promptForAccessibilityTrust))
        #expect(resetIndex < promptIndex)
        #expect(system.calls.contains(.open(url)) == false)
        #expect(system.calls.contains(.requestMicrophoneAccess) == false)
    }

    @Test("the second Accessibility press while still untrusted also opens Settings")
    func resolveAxSecondPressOpensSettings() async throws {
        let (service, system) = makeService()
        await service.resolve(.accessibility)
        await service.resolve(.accessibility)
        let url = try #require(PermissionKind.accessibility.systemSettingsURL)
        #expect(system.calls.contains(.open(url)))
    }

    @Test("resolve accessibility skips the deep link when the prompt reports trusted")
    func resolveAxTrustedAfterPrompt() async throws {
        let (service, system) = makeService()
        system.trusted = true
        await service.resolve(.accessibility)
        let url = try #require(PermissionKind.accessibility.systemSettingsURL)
        #expect(system.calls.contains(.promptForAccessibilityTrust))
        #expect(system.calls.contains(.open(url)) == false)
        #expect(service.accessibility == .trusted)
    }

    @Test("resolve accessibility does not reopen settings when already trusted")
    func resolveAxAlreadyTrusted() async throws {
        let (service, system) = makeService()
        system.trusted = true
        service.recheck()
        await service.resolve(.accessibility)
        let url = try #require(PermissionKind.accessibility.systemSettingsURL)
        #expect(system.calls.contains(.promptForAccessibilityTrust) == false)
        #expect(system.calls.contains(.open(url)) == false)
    }

    @Test("opening the accessibility deep link does not change state")
    func openSystemSettingsDoesNotChangeState() {
        let (service, _) = makeService()
        service.openSystemSettings(for: .accessibility)
        service.recheck()
        #expect(service.accessibility == .notTrusted)
    }

    @Test("recheck reports trusted once the API trusts the process")
    func recheckTrusts() {
        let (service, system) = makeService()
        service.recheck()
        #expect(service.accessibility == .notTrusted)
        system.trusted = true
        service.recheck()
        #expect(service.accessibility == .trusted)
    }

    @Test("recheck refreshes both observable states from the system")
    func recheckRefreshes() {
        let (service, system) = makeService()
        system.microphoneStatus = .granted
        system.trusted = true
        service.recheck()
        #expect(service.microphone == .granted)
        #expect(service.accessibility == .trusted)
        #expect(system.calls.contains(.microphoneAuthorizationStatus))
        #expect(system.calls.contains(.isProcessTrusted))
    }

    @Test("recheck picks up a revoked microphone permission")
    func recheckRevocation() {
        let (service, system) = makeService(microphone: .granted)
        system.microphoneStatus = .denied
        service.recheck()
        #expect(service.microphone == .denied)
    }

    /// Tiny Sendable flag — `withObservationTracking`'s onChange is
    /// `@Sendable`.
    private final class ObservedFlag: @unchecked Sendable {

        /// Set by the tracking callback.
        var fired = false

    }

    @Test("recheck with unchanged state notifies no observer")
    func recheckQuiet() {
        let (service, system) = makeService()
        _ = system
        let observed = ObservedFlag()
        withObservationTracking {
            _ = service.microphone
            _ = service.accessibility
        } onChange: {
            observed.fired = true
        }
        service.recheck()
        #expect(observed.fired == false)
    }

}

/// `FakePermissions` used the way sibling modules consume the protocol.
@MainActor
struct FakePermissionsTests {

    @Test("the fake records calls in order")
    func recordsCalls() async {
        let fake = FakePermissions()
        _ = await fake.requestMicrophone()
        fake.resolve(.accessibility)
        fake.recheck()
        fake.openSystemSettings(for: .microphone)
        let expected: [FakePermissions.Call] = [
            .requestMicrophone,
            .resolve(.accessibility), .openSystemSettings(.accessibility),
            .recheck,
            .openSystemSettings(.microphone)
        ]
        #expect(fake.calls == expected)
    }

    @Test("the fake's resolve mirrors the service's fix path")
    func cannedResolve() {
        let fake = FakePermissions()
        fake.requestResult = false
        fake.resolve(.microphone)
        #expect(fake.calls == [.resolve(.microphone), .openSystemSettings(.microphone)])
        #expect(fake.microphone == .denied)
    }

    @Test("the fake serves its canned state through the protocol")
    func cannedState() {
        let fake = FakePermissions()
        fake.microphone = .denied
        fake.accessibility = .notTrusted
        let checker: any PermissionChecking = fake
        #expect(checker.microphone == .denied)
        #expect(checker.accessibility == .notTrusted)
    }

    @Test("the fake's canned request result updates its state")
    func cannedRequest() async {
        let fake = FakePermissions()
        fake.requestResult = false
        let checker: any PermissionChecking = fake
        let granted = await checker.requestMicrophone()
        #expect(granted == false)
        #expect(checker.microphone == .denied)
    }

}
