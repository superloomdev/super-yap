//
//  LaunchAtLogin.swift
//  Launch at login module: Errors surfaced by `LaunchAtLoginControlling.set`.
//

import Foundation

/// Errors surfaced by `LaunchAtLoginControlling.set`.
///
/// The associated value describes the underlying failure
/// (`String(describing:)` of the thrown error) so the UI can show it or log
/// it without pattern-matching Foundation internals.
public enum LaunchAtLoginError: Error, Equatable, Sendable {

    /// Registering the app for launch at login failed.
    case registrationFailed(String)
    /// Removing the launch-at-login registration failed.
    case unregistrationFailed(String)

}

/// Read/set launch-at-login (`SMAppService.mainApp` in production).
///
/// `isEnabled` is read live each access — the user can toggle the app in
/// System Settings → Login Items while SuperYap runs. `set` always
/// performs the backend call, even when the state already matches:
/// `SMAppService` register/unregister are themselves idempotent, so a
/// short-circuit would only hide real state drift.
public protocol LaunchAtLoginControlling: Sendable {

    /// Whether the app currently launches at login.
    var isEnabled: Bool { get }
    /// Enables or disables launch at login.
    /// - Throws: `LaunchAtLoginError` when the system call fails.
    func set(_ enabled: Bool) throws(LaunchAtLoginError)

}

/// Tiny seam over `SMAppService` so `LaunchAtLoginService` is testable
/// without touching the real login-items database.
public protocol LaunchAtLoginBackend: Sendable {

    /// Whether the main app is registered and enabled.
    func status() -> Bool
    /// Registers the main app for launch at login.
    func register() throws
    /// Removes the main app's registration.
    func unregister() throws

}
