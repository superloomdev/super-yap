//
//  FakeLaunchAtLogin.swift
//  Test support: Recorded-call `LaunchAtLoginBackend` for testing `LaunchAtLoginService`.
//

import Foundation
@testable import SuperYap

/// Recorded-call `LaunchAtLoginBackend` for testing `LaunchAtLoginService`
/// without touching `SMAppService`.
final class FakeLaunchAtLoginBackend: LaunchAtLoginBackend, @unchecked Sendable {

    /// Every backend call, in order.
    enum Call: Equatable {

        case status
        case register
        case unregister

    }

    private(set) var calls: [Call] = []

    /// Value `status()` returns — flip it to script state changes.
    var enabled = false
    /// Error thrown by `register()`/`unregister()` when set.
    var error: (any Error)?

    func status() -> Bool {
        calls.append(.status)
        return enabled
    }

    func register() throws {
        calls.append(.register)
        if let error {
            throw error
        }
    }

    func unregister() throws {
        calls.append(.unregister)
        if let error {
            throw error
        }
    }

}

/// Error stub with a deterministic `String(describing:)` ("StubError()")
/// for asserting `LaunchAtLoginError` associated values.
struct StubError: Error, Equatable {}

/// Recorded-call `LaunchAtLoginControlling` for modules that toggle the
/// setting (menu bar, window view models) without a backend.
final class FakeLaunchAtLogin: LaunchAtLoginControlling, @unchecked Sendable {

    /// Every `set` call, in order.
    enum Call: Equatable {

        case set(Bool)

    }

    private(set) var calls: [Call] = []

    /// Canned value returned by `isEnabled`. A successful `set` updates it
    /// the way the real backend does — reads after a toggle reflect the
    /// new state.
    var isEnabled = false
    /// Error thrown by `set` when set.
    var error: LaunchAtLoginError?

    func set(_ enabled: Bool) throws(LaunchAtLoginError) {
        calls.append(.set(enabled))
        if let error {
            throw error
        }
        isEnabled = enabled
    }

}
