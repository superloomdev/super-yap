//
//  SystemAppReset.swift
//  App data module: The real `AppResetting` — FileManager for data, `UserDefaults` for defaults.
//

import AppKit
import Foundation
import KeyboardShortcuts

/// The real `AppResetting` — FileManager for data, `UserDefaults` for
/// settings, `tccutil` for the TCC rows, `NSWorkspace` for the Trash
/// and the relaunch (`docs/ui.md` "About · Storage").
public struct SystemAppReset: AppResetting {

    /// The app's data folder (Application Support/SuperYap).
    private let dataFolder: URL
    /// The app's bundle identifier — defaults domain + TCC service.
    private let bundleIdentifier: String
    /// The running bundle — the Trash + relaunch targets.
    private let bundleURL: URL

    /// Creates the reset seam over the app's own locations.
    public init(
        dataFolder: URL,
        bundleIdentifier: String,
        bundleURL: URL
    ) {
        self.dataFolder = dataFolder
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
    }

    /// `~/Library/Application Support/SuperYap` — deleted as a whole.
    public func deleteDataFolder() throws(AppDataError) {
        do {
            try FileManager.default.removeItem(at: dataFolder)
        } catch {
            throw AppDataError.stepFailed("delete data folder")
        }
    }

    /// The app's own defaults domain + every KeyboardShortcuts entry —
    /// reset lands a clean fresh install (`docs/ui.md` "About · Storage").
    public func clearDefaults() throws(AppDataError) {
        UserDefaults.standard.removePersistentDomain(forName: bundleIdentifier)
        KeyboardShortcuts.reset(KeyboardShortcuts.Name("toggleDictation"))
    }

    /// `tccutil reset All <bundle-id>` — the app's own mic + AX rows.
    public func resetPermissions() throws(AppDataError) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "All", bundleIdentifier]
        do {
            try process.run()
        } catch {
            throw AppDataError.stepFailed("tccutil reset All")
        }
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw AppDataError.stepFailed("tccutil reset All")
        }
    }

    /// The app bundle → Trash.
    public func trashApp() throws(AppDataError) {
        do {
            try FileManager.default.trashItem(at: bundleURL, resultingItemURL: nil)
        } catch {
            throw AppDataError.stepFailed("trash app")
        }
    }

    /// A fresh instance of the bundle — this process then terminates.
    public func relaunch() throws(AppDataError) {
        // A new instance: the running one terminates right after.
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration)
    }

}

/// One step's failure — the alert names it (`docs/ui.md` "About · Storage").
public enum AppDataError: LocalizedError, Equatable, Sendable {

    /// Which operation failed — the user-facing detail.
    case stepFailed(String)

    /// The alert's detail line.
    public var step: String {
        switch self {
        case let .stepFailed(step): step
        }
    }

    /// The alert's detail line.
    public var errorDescription: String? {
        step
    }

}
