//
//  CleanUpgradeLaunch.swift
//  App module: the per-version keep-or-clean upgrade gate before stores open.
//

import AppKit
import os
import ServiceManagement

/// The upgrade gate — runs before any store opens so a clean choice
/// wins on untouched state. Only the exact installed production copy
/// can ever see or run the offer; every other bundle proceeds
/// untouched.
@MainActor
enum CleanUpgradeLaunch {

    private static let productionID = "co.superloom.superyap"
    private static let logger = Logger(subsystem: "co.superloom.superyap", category: "app")

    /// Gates startup on the upgrade decision; false means terminate.
    static func proceed(directory: URL) -> Bool {
        // Only the installed production copy may ever clean user files —
        // dev runs, the sample, and smoke copies skip the gate entirely.
        guard Bundle.main.bundleIdentifier == productionID,
              Bundle.main.bundleURL.standardizedFileURL.path == "/Applications/Super Yap.app",
              let version = Bundle.main.object(
                  forInfoDictionaryKey: "CFBundleShortVersionString"
              ) as? String,
              !version.isEmpty
        else { return true }
        let data = CleanUpgradeData(directory: directory, version: version)
        guard data.shouldOffer else {
            // Fresh or already-decided installs mark silently — no extra
            // file I/O when the marker already exists.
            try? data.markCompleteIfNeeded()
            return true
        }
        // Alerts need a regular, active app even before windows exist.
        let oldPolicy = NSApp.activationPolicy()
        _ = NSApp.setActivationPolicy(.regular)
        defer { _ = NSApp.setActivationPolicy(oldPolicy) }
        NSApp.activate()
        let anotherCopy = NSRunningApplication
            .runningApplications(withBundleIdentifier: productionID)
            .contains { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        guard !anotherCopy else {
            CleanUpgradePrompt.showOtherCopyRunning()
            return false
        }
        do {
            return try choose(data: data)
        } catch {
            logger.error("Clean upgrade could not finish: \(error, privacy: .private)")
            CleanUpgradePrompt.showFailure()
            return false
        }
    }

    /// The decision loop — reprompts until keep, confirmed clean, or quit.
    private static func choose(data: CleanUpgradeData) throws -> Bool {
        while true {
            switch CleanUpgradePrompt.choose() {
            case .quit:
                return false
            case .keep:
                try data.markComplete()
                return true
            case .clean:
                guard CleanUpgradePrompt.confirmClean() else { continue }
                try performClean(data: data)
                try data.markComplete()
                return true
            }
        }
    }

    /// The consent-granted cleanup: counts staged, OS state removed,
    /// then files — a failure at any stage aborts the rest. Permission
    /// resets only downgrade to a repair hint; they never fail the clean.
    private static func performClean(data: CleanUpgradeData) throws {
        let files = StatsFiles(directory: data.directory)
        let reset = SystemAppReset(
            dataFolder: data.directory,
            bundleIdentifier: productionID,
            bundleURL: Bundle.main.bundleURL
        )
        let loginStatus = SMAppService.mainApp.status
        try data.clean(
            prepareCounts: { try files.prepareCountsForCleanUpgrade() },
            removeApplicationState: {
                if loginStatus == .enabled || loginStatus == .requiresApproval {
                    try SMAppService.mainApp.unregister()
                }
                try reset.clearDefaults()
            }
        )
        let axReset = resetPermission("Accessibility")
        let micReset = resetPermission("Microphone")
        if !axReset || !micReset {
            CleanUpgradePrompt.showPermissionRepair()
        }
    }

    /// Resets one TCC service for this bundle only — never a global
    /// reset; false drives the repair hint instead of throwing.
    private static func resetPermission(_ service: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", service, productionID]
        let sink = FileHandle.nullDevice
        process.standardOutput = sink
        process.standardError = sink
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            logger.error("Could not reset upgrade permission: \(error, privacy: .private)")
            return false
        }
    }

}
