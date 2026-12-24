//
//  FakePermissions.swift
//  Test support: Recorded-call `PermissionSystem` with scriptable OS state.
//

import Foundation
@testable import SuperYap

/// Recorded-call `PermissionSystem`: scriptable OS state so
/// `PermissionService` tests never touch AVFoundation or the AX APIs.
final class FakePermissionSystem: PermissionSystem, @unchecked Sendable {

    /// Every backend call, in order.
    enum Call: Equatable {

        case microphoneAuthorizationStatus
        case requestMicrophoneAccess
        case isProcessTrusted
        case promptForAccessibilityTrust
        case resetPermissionRecord(PermissionKind)
        case open(URL)

    }

    private(set) var calls: [Call] = []

    /// Value reported by `microphoneAuthorizationStatus()`.
    var microphoneStatus: MicrophonePermission = .notDetermined
    /// Value reported by `isProcessTrusted()`.
    var trusted = false
    /// Result of `requestMicrophoneAccess()`. Like the real system, the fake
    /// also flips `microphoneStatus` to match (granted → `.granted`,
    /// refused → `.denied`).
    var requestResult = true

    func microphoneAuthorizationStatus() -> MicrophonePermission {
        calls.append(.microphoneAuthorizationStatus)
        return microphoneStatus
    }

    func requestMicrophoneAccess() async -> Bool {
        calls.append(.requestMicrophoneAccess)
        microphoneStatus = requestResult ? .granted : .denied
        return requestResult
    }

    func isProcessTrusted() -> Bool {
        calls.append(.isProcessTrusted)
        return trusted
    }

    func promptForAccessibilityTrust() -> Bool {
        calls.append(.promptForAccessibilityTrust)
        return trusted
    }

    /// Mirrors the real reset: after `tccutil reset` the mic reads
    /// `.notDetermined` again, so the next request can prompt.
    func resetPermissionRecord(for kind: PermissionKind) {
        calls.append(.resetPermissionRecord(kind))
        if kind == .microphone {
            microphoneStatus = .notDetermined
        }
    }

    func open(_ url: URL) {
        calls.append(.open(url))
    }

}

/// Recorded-call `PermissionChecking` for modules that consume permission
/// state (coordinator, window view models) without caring how it is derived.
@MainActor
final class FakePermissions: PermissionChecking {

    /// Calls recorded in order.
    enum Call: Equatable {

        case requestMicrophone
        case resolve(PermissionKind)
        case recheck
        case openSystemSettings(PermissionKind)

    }

    private(set) var calls: [Call] = []

    /// Canned microphone state — tests flip it to script state changes.
    var microphone: MicrophonePermission = .notDetermined
    /// Canned accessibility state.
    var accessibility: AccessibilityPermission = .notTrusted
    /// Value `requestMicrophone()` returns; also updates `microphone` the
    /// way the real service does (granted → `.granted`, refused → `.denied`).
    var requestResult = true

    func requestMicrophone() async -> Bool {
        calls.append(.requestMicrophone)
        microphone = requestResult ? .granted : .denied
        return requestResult
    }

    /// Mirrors `PermissionService.resolve`: records the call, then applies
    /// the canned `requestResult` for the microphone (Settings deep link
    /// when still not granted) or the Accessibility deep link.
    func resolve(_ kind: PermissionKind) {
        calls.append(.resolve(kind))
        switch kind {
        case .microphone:
            guard microphone != .granted else { return }
            microphone = requestResult ? .granted : .denied
            if microphone != .granted {
                calls.append(.openSystemSettings(.microphone))
            }
        case .accessibility:
            guard accessibility != .trusted else { return }
            calls.append(.openSystemSettings(.accessibility))
        }
    }

    func recheck() {
        calls.append(.recheck)
    }

    func openSystemSettings(for permission: PermissionKind) {
        calls.append(.openSystemSettings(permission))
    }

}
