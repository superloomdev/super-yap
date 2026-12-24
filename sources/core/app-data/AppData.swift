//
//  AppData.swift
//  App data module: Owns the app's single data folder (`~/Library/Application.
//

import Foundation

/// Owns the app's single data folder (`~/Library/Application
/// Support/SuperYap/`, `docs/decisions/0004` §3).
///
/// `removeAll()` is the complete reset behind About's "Remove All
/// Data…" — deleting the folder drops settings, stats, and models at
/// once so the next launch is a fresh first run. `sizeOnDisk()` feeds
/// About's "Super Yap on disk" row (`docs/ui.md`).
public protocol AppDataManaging: Sendable {

    /// Deletes the whole data folder. A missing folder is a no-op.
    /// - Throws: the `FileManager` removal error.
    func removeAll() throws(AppDataError)

    /// Recursive byte size of the data folder; a missing folder reads 0.
    func sizeOnDisk() -> UInt64

}
