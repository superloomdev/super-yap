//
//  LaunchAtLoginService.swift
//  Launch at login module: `LaunchAtLoginBackend` over `SMAppService.mainApp`.
//

import Foundation
import ServiceManagement

/// `LaunchAtLoginBackend` over `SMAppService.mainApp`.
///
/// `status` maps to `Bool` by `.enabled` alone: `.requiresApproval` still
/// reports `false` here — the smallest reasonable reading, since the item
/// is not actually active until the user approves it in System Settings.
public struct SMAppServiceBackend: LaunchAtLoginBackend {

    /// Creates the real backend.
    public init() {}

    public func status() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    public func register() throws {
        try SMAppService.mainApp.register()
    }

    public func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

}

/// `LaunchAtLoginControlling` over an injected `LaunchAtLoginBackend`.
public struct LaunchAtLoginService: LaunchAtLoginControlling {

    private let backend: any LaunchAtLoginBackend

    /// Creates the service.
    /// - Parameter backend: OS seam (`SMAppServiceBackend` in production,
    ///   a fake in tests).
    public init(backend: any LaunchAtLoginBackend = SMAppServiceBackend()) {
        self.backend = backend
    }

    public var isEnabled: Bool {
        backend.status()
    }

    /// Wraps any backend failure in `LaunchAtLoginError`; a backend that
    /// already throws `LaunchAtLoginError` passes through unwrapped.
    public func set(_ enabled: Bool) throws(LaunchAtLoginError) {
        do {
            if enabled {
                try backend.register()
            } else {
                try backend.unregister()
            }
        } catch let error as LaunchAtLoginError {
            throw error
        } catch {
            throw enabled
                ? LaunchAtLoginError.registrationFailed(String(describing: error))
                : LaunchAtLoginError.unregistrationFailed(String(describing: error))
        }
    }

}
