//
//  StaleCopiesService.swift
//  Stale copies module: `StaleCopyCleaning` over `NSWorkspace` + `lsregister -u`.
//

import AppKit
import Foundation

/// `StaleCopyCleaning` over `NSWorkspace` + `lsregister -u`.
public struct StaleCopiesService: StaleCopyCleaning {

    /// Registered app URLs for the bundle id — `NSWorkspace` in
    /// production, a canned list in tests.
    let registeredURLs: @Sendable () -> [URL]
    /// The unregister action — `lsregister -u` in production, a recorder
    /// in tests.
    let unregister: @Sendable (URL) async -> Void
    /// The running app's own URL — never unregistered.
    let ownURL: URL

    /// Creates the cleaner over injectable seams.
    /// - Parameters:
    ///   - registeredURLs: returns every LaunchServices-registered URL
    ///     for the bundle id.
    ///   - unregister: unregisters one path.
    ///   - ownURL: the running binary's bundle URL.
    public init(
        registeredURLs: @escaping @Sendable () -> [URL],
        unregister: @escaping @Sendable (URL) async -> Void,
        ownURL: URL = Bundle.main.bundleURL
    ) {
        self.registeredURLs = registeredURLs
        self.unregister = unregister
        self.ownURL = ownURL
    }

    /// Production wiring — `NSWorkspace` for the registered copies and
    /// the same `lsregister -u` tool `scripts/dev-reset.sh` uses.
    public init(ownURL: URL = Bundle.main.bundleURL) {
        self.init(
            registeredURLs: {
                guard let bundleID = Bundle.main.bundleIdentifier else { return [] }
                return NSWorkspace.shared.urlsForApplications(
                    withBundleIdentifier: bundleID
                )
            },
            unregister: { url in
                let process = Process()
                process.executableURL = URL(
                    fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework"
                        + "/Versions/Current/Frameworks/LaunchServices.framework"
                        + "/Versions/Current/Support/lsregister"
                )
                process.arguments = ["-u", url.path]
                try? process.run()
            },
            ownURL: ownURL
        )
    }

    /// The copies that should be unregistered: every registered URL
    /// except the running binary and anything under `/Applications`.
    public var staleURLs: [URL] {
        let own = ownURL.standardizedFileURL.path
        return registeredURLs().filter { url in
            let path = url.standardizedFileURL.path
            return path != own && path.hasPrefix("/Applications/") == false
        }
    }

    /// Unregisters every `staleURLs` entry — the launch-time cleanup the
    /// composition root runs detached. Per-URL failures are ignored:
    /// cleanup must never block or crash startup.
    public func cleanStaleCopies() async {
        for url in staleURLs {
            await unregister(url)
        }
    }

}
