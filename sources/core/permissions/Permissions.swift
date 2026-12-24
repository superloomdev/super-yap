//
//  Permissions.swift
//  Permissions module: The two macOS permissions SuperYap needs (SPEC §5, `docs/permissions.md`).
//

import Foundation

/// The two macOS permissions SuperYap needs (SPEC §5, `docs/permissions.md`).
public enum PermissionKind: Sendable, Equatable, CaseIterable {

    /// Microphone capture — required to record at all.
    case microphone
    /// Accessibility trust — required for the simulated ⌘V paste.
    case accessibility

}

extension PermissionKind {

    /// Deep link into System Settings → Privacy & Security
    /// (`docs/permissions.md` "Onboarding"). `nil` only if the constant is
    /// malformed — a compile-time impossibility kept optional so call sites
    /// never force-unwrap.
    var systemSettingsURL: URL? {
        switch self {
        case .microphone:
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        case .accessibility:
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        }
    }

}

/// Microphone authorization, mapped one-to-one from `AVAuthorizationStatus`.
public enum MicrophonePermission: Sendable, Equatable {

    /// Recording is allowed.
    case granted
    /// The user has not been asked yet — `requestAccess` will show the
    /// system prompt.
    case notDetermined
    /// The user refused; only the System Settings deep link can change it.
    case denied
    /// Managed device / parental controls — the user cannot change it, so
    /// no request is ever attempted.
    case restricted

}

/// Accessibility trust — a direct mirror of `AXIsProcessTrusted()`.
///
/// There is deliberately no "granted but pending relaunch" state: macOS may
/// keep reporting untrusted until the app relaunches, but that cannot be
/// distinguished from "the user opened Settings and changed nothing", so the
/// UI carries a static relaunch hint instead of a guessed state
/// (`docs/permissions.md` "Runtime re-check").
public enum AccessibilityPermission: Sendable, Equatable {

    /// The process is trusted; hotkey and paste simulation work.
    case trusted
    /// Not trusted — the UI shows the fix path plus the relaunch hint.
    case notTrusted

}

/// System-facing seam behind `PermissionService`.
///
/// Every AVFoundation/ApplicationServices call lives in
/// `SystemPermissionSystem`; tests drive `PermissionService` through a fake
/// conforming here, so no test ever touches the real permission APIs.
public protocol PermissionSystem: Sendable {

    /// Maps `AVCaptureDevice.authorizationStatus(for: .audio)`.
    func microphoneAuthorizationStatus() -> MicrophonePermission

    /// Runs `AVCaptureDevice.requestAccess(for: .audio)`. Only meaningful
    /// when the status is `.notDetermined`; the caller decides whether to
    /// invoke it.
    func requestMicrophoneAccess() async -> Bool

    /// Snapshot of `AXIsProcessTrusted()`.
    func isProcessTrusted() -> Bool

    /// Runs `AXIsProcessTrustedWithOptions` with the prompt flag: shows
    /// the system assistive-access alert AND registers the running binary
    /// in the Accessibility list (an ad-hoc rebuild has no row until this
    /// is called). Returns the current trust value.
    func promptForAccessibilityTrust() -> Bool

    /// Deletes this app's own TCC row for the permission
    /// (`tccutil reset Accessibility|Microphone <bundle id>`). A row
    /// created by an earlier build of an ad-hoc-signed app never matches
    /// the running binary, so the next prompt must create a fresh one.
    /// Best-effort: failures are ignored.
    func resetPermissionRecord(for kind: PermissionKind)

    /// Opens `url` (a System Settings deep link).
    func open(_ url: URL)

}

/// Live permission state for the Settings › Permissions rows, plus the
/// mutation verbs (`docs/permissions.md`, SPEC §5).
///
/// `@MainActor` because the production service publishes `microphone` /
/// `accessibility` for SwiftUI observation; callers (coordinator, UI) are
/// already main-actor.
@MainActor
public protocol PermissionChecking: AnyObject {

    /// Current microphone authorization, refreshed by `recheck()`.
    var microphone: MicrophonePermission { get }
    /// Current Accessibility state, refreshed by `recheck()`.
    var accessibility: AccessibilityPermission { get }

    /// Asks for the microphone when undetermined and returns whether
    /// recording is now allowed. Never shows a prompt in `.denied`,
    /// `.restricted`, or `.granted` states.
    func requestMicrophone() async -> Bool

    /// Runs the permission's fix path. Microphone: `requestMicrophone()`
    /// first (even when denied, so the TCC row exists), then
    /// `openSystemSettings` if recording is still not allowed.
    /// Accessibility: `AXIsProcessTrustedWithOptions` (prompt — registers
    /// this binary's row), then the Settings deep link as the escape
    /// hatch. No-op when the permission is already granted.
    func resolve(_ kind: PermissionKind) async

    /// Re-reads both permissions. Called on app activation and before each
    /// paste — a grant can land (or be revoked) while the app runs.
    func recheck()

    /// Opens the System Settings pane for `permission`.
    func openSystemSettings(for permission: PermissionKind)

}
