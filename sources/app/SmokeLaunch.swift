//
//  SmokeLaunch.swift
//  App module: launch guard for the isolated smoke copy.
//

import Foundation
import os

/// Rejects an isolated smoke copy before it can open the installed app's data.
enum SmokeLaunch {

    private static let bundleIdentifier = "co.superloom.superyap.smoke"
    private static let logger = Logger(subsystem: "co.superloom.superyap", category: "app")

    /// Checks the launch paths before AppKit or the composition root starts.
    static func allowsCurrentProcess() -> Bool {
        let bundle = Bundle.main
        let environment = ProcessInfo.processInfo.environment
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard allowsLaunch(
            bundleID: bundle.bundleIdentifier, bundleURL: bundle.bundleURL,
            homeOverride: environment["CFFIXED_USER_HOME"], supportDirectory: support
        ) else {
            logger.error("Launch Super Yap Smoke through its isolated launcher")
            return false
        }
        return true
    }

    /// Checks the smoke home and the support directory the process actually resolves.
    static func allowsLaunch(
        bundleID: String?, bundleURL: URL, homeOverride: String?, supportDirectory: URL?
    ) -> Bool {
        guard bundleID == bundleIdentifier else { return true }
        let home = bundleURL.deletingLastPathComponent().standardizedFileURL
            .appendingPathComponent("home", isDirectory: true)
        let expectedSupport = home.appendingPathComponent("Library/Application Support", isDirectory: true)
        guard homeOverride == home.path,
              let supportDirectory,
              supportDirectory.standardizedFileURL.path == expectedSupport.path
        else { return false }

        // Reject a home or support ancestor redirected by a symlink.
        let modelRoot = expectedSupport.appendingPathComponent("SuperYap", isDirectory: true)
        return [home, expectedSupport, modelRoot].allSatisfy {
            $0.resolvingSymlinksInPath().path == $0.path
        }
    }

}
