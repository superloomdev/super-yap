//
//  FrontmostAppService.swift
//  Frontmost app module: `FrontmostAppProviding` over `NSWorkspace`.
//

import AppKit

/// `FrontmostAppProviding` over `NSWorkspace`.
///
/// `frontmostApplication` (macOS 14+) can legitimately return SuperYap
/// itself when our own window is frontmost — that is spec'd behavior, the
/// snapshot is still taken. A frontmost app with no `bundleIdentifier` is
/// reported as `nil`: without an identity the snapshot cannot name the
/// paste target.
public struct FrontmostAppService: FrontmostAppProviding {

    /// Creates the service; no state is captured until `frontmostApp()`.
    public init() {}

    public func frontmostApp() -> FrontmostApp? {
        guard let application = NSWorkspace.shared.frontmostApplication,
              let bundleID = application.bundleIdentifier
        else {
            return nil
        }
        let icon = application.bundleURL
            .map { NSWorkspace.shared.icon(forFile: $0.path) } ?? application.icon
        return FrontmostApp(
            bundleID: bundleID,
            name: application.localizedName ?? bundleID,
            icon: icon,
            processID: application.processIdentifier
        )
    }

    public var activations: AsyncStream<FrontmostApp?> {
        AsyncStream { continuation in
            let task = Task { @MainActor in
                for await _ in NSWorkspace.shared.notificationCenter.notifications(
                    named: NSWorkspace.didActivateApplicationNotification
                ) {
                    continuation.yield(frontmostApp())
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

}
