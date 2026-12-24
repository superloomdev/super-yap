//
//  AppResetting.swift
//  App data module: The irreversible reset/uninstall operations behind Overview's Remove All Data.
//

import Foundation

/// The irreversible reset/uninstall operations behind the Overview tab's
/// Storage buttons (`docs/ui.md` "About · Storage"). Every step is a
/// method so tests can assert the order and fake a failure.
public protocol AppResetting: Sendable {

    /// Deletes the data folder — `appData.removeAll()`.
    func deleteDataFolder() throws(AppDataError)
    /// Clears the app's own `UserDefaults` domain plus the
    /// KeyboardShortcuts entries (`docs/ui.md` "About · Storage").
    func clearDefaults() throws(AppDataError)
    /// `tccutil reset All co.superloom.superyap` — its own rows only.
    func resetPermissions() throws(AppDataError)
    /// Moves the app bundle to the Trash.
    func trashApp() throws(AppDataError)
    /// Launches a fresh instance of the own bundle (the reset path then
    /// terminates this one).
    func relaunch() throws(AppDataError)

}
