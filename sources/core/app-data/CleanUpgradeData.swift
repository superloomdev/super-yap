//
//  CleanUpgradeData.swift
//  App data module: the keep-or-clean upgrade wipe scoped to the app-support root.
//

import Foundation

/// Why `CleanUpgradeData` refused to run.
enum CleanUpgradeDataError: Error {

    /// The root or a payload path is a symlink pointing elsewhere.
    case redirectedPath

}

/// Filesystem half of the upgrade decision — removes only fixed
/// transcript/settings paths inside `directory` and never removes
/// `stats.json` (a clean only rewrites it counts-only), the model
/// tree, or anything it does not know. Runs before startup opens
/// stats, settings, or recordings.
struct CleanUpgradeData {

    /// The app-support root the clean is scoped to.
    let directory: URL

    /// The running marketing version the decision is recorded for —
    /// a later upgrade asks again, a relaunch or downgrade does not.
    let version: String
    private let fileManager = FileManager.default

    /// Fixed paths a clean upgrade removes inside `directory` — the
    /// model tree and `stats.json` are never in this list.
    private static let removedNames = [
        ".stats-transaction.json", "history.json", "recordings", "settings.json"
    ]

    /// Existing paths that prove an old install wrote data here.
    private static let upgradeEvidence = ["models", "stats.json"] + removedNames

    /// Holds the version the decision was recorded for so the prompt
    /// waits for the next upgrade instead of never reappearing.
    private var marker: URL {
        directory.appendingPathComponent(".clean-upgrade-v1-complete")
    }

    /// True on an existing install until the decision ran for this
    /// version — every later upgrade offers the choice again.
    var shouldOffer: Bool {
        !isVersionRecorded && Self.upgradeEvidence.contains {
            exists(directory.appendingPathComponent($0))
        }
    }

    /// Records this version so `shouldOffer` stays false for it.
    /// Creating `directory` is intentional — a fresh install that never
    /// wrote data still marks the choice done. Refuses a redirected
    /// root or marker so a symlink can never redirect the write.
    func markComplete() throws {
        try validatePaths()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(version.utf8).write(to: marker, options: .atomic)
    }

    /// Marks the decision done for this version — a no-op when the
    /// marker already holds this or a newer version, so a downgrade or
    /// relaunch never rewrites it. Callers can run it on every launch.
    func markCompleteIfNeeded() throws {
        guard !isVersionRecorded else { return }
        try markComplete()
    }

    /// Removes the fixed transcript/settings paths only after every
    /// earlier stage succeeded; refuses redirected paths before
    /// anything is touched. `prepareCounts` decodes counts into a
    /// deferred write and `removeApplicationState` runs the OS-side
    /// resets — both happen before a single file moves, so their
    /// failure leaves all data in place.
    func clean(
        prepareCounts: () throws -> () throws -> Void,
        removeApplicationState: () throws -> Void
    ) throws {
        // Refuse a redirected root or payload link before touching data.
        try validatePaths()
        // Stage counts and run OS removals — either failure aborts the
        // clean before a single file moves.
        let writeCounts = try prepareCounts()
        try removeApplicationState()
        try writeCounts()
        for name in Self.removedNames {
            let path = directory.appendingPathComponent(name)
            if exists(path) {
                try fileManager.removeItem(at: path)
            }
        }
    }

    /// True when the marker names this or a newer version — a symlinked
    /// marker counts as unrecorded, so it can never suppress the offer.
    private var isVersionRecorded: Bool {
        guard (try? fileManager.destinationOfSymbolicLink(atPath: marker.path)) == nil,
              let recorded = try? String(contentsOf: marker, encoding: .utf8),
              !recorded.isEmpty
        else { return false }
        return recorded.compare(version, options: .numeric) != .orderedAscending
    }

    /// Counts dangling symlinks too — a redirected file still proves
    /// owner data exists, and `clean` refuses it via `validatePaths`.
    private func exists(_ url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
            || (try? fileManager.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    /// Rejects a root, marker, or payload path redirected by a symlink —
    /// cleaning must never follow a link outside the app-support root,
    /// and the marker check keeps a clean from failing only after data
    /// was already removed.
    private func validatePaths() throws {
        guard directory.standardizedFileURL.resolvingSymlinksInPath().path
            == directory.standardizedFileURL.path
        else {
            throw CleanUpgradeDataError.redirectedPath
        }
        let mutablePaths = [marker] + (["stats.json"] + Self.removedNames).map {
            directory.appendingPathComponent($0)
        }
        for path in mutablePaths {
            guard (try? fileManager.destinationOfSymbolicLink(atPath: path.path)) == nil
            else {
                throw CleanUpgradeDataError.redirectedPath
            }
        }
    }

}
