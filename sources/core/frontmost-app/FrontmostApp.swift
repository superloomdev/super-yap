//
//  FrontmostApp.swift
//  Frontmost app module: Snapshot of the app that will receive the paste, taken at stop.
//

import AppKit

/// Snapshot of the app that will receive the paste.
///
/// The indicator draws `icon` + `name` while recording; the inserter
/// verifies a dictation's stop-time target by `bundleID` + `processID`
/// before it posts the synthetic paste — a same-bundle relaunch is not
/// the app the user dictated into. This module is one of the
/// three explicitly AppKit-bound cores (`docs/architecture.md`), so `icon`
/// is an `NSImage` — it never crosses behind a non-AppKit boundary.
///
/// `Sendable`: `NSImage` is immutable here and safe to pass between actors
/// once created, so the conformance is asserted manually.
public struct FrontmostApp: @unchecked Sendable, Equatable {

    /// `CFBundleIdentifier` of the frontmost app (e.g. `com.apple.TextEdit`).
    public let bundleID: String
    /// Localized display name; falls back to `bundleID` when the app has none.
    public let name: String
    /// App icon for the indicator; `nil` when the system has none to give.
    public let icon: NSImage?
    /// The app's process identifier — the paste-target check matches it
    /// so a quit-and-relaunch between stop and paste is not a match.
    public let processID: Int32?

    /// Creates a frontmost-app snapshot.
    public init(
        bundleID: String, name: String, icon: NSImage? = nil,
        processID: Int32? = nil
    ) {
        self.bundleID = bundleID
        self.name = name
        self.icon = icon
        self.processID = processID
    }

}

/// Answers "which app will receive the paste".
///
/// The indicator's icon tracks it live while recording; the coordinator
/// also latches a snapshot when a stop is accepted and the inserter
/// verifies that captured target again at paste time.
public protocol FrontmostAppProviding: Sendable {

    /// Snapshot of the current frontmost application, or `nil` when the
    /// system reports none (or it has no bundle identity).
    func frontmostApp() -> FrontmostApp?

    /// Fires a fresh snapshot on every app activation — the pill's icon
    /// follows the frontmost app live while recording (`docs/ui.md`).
    var activations: AsyncStream<FrontmostApp?> { get }

}
