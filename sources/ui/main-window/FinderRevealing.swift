//
//  FinderRevealing.swift
//  Main window module: Seam over Finder's "Show in Finder" — About's Models-folder action.
//

import AppKit

/// Seam over Finder's "Show in Finder" — About's Models-folder action.
/// `NSWorkspace` stays behind the protocol so tests record paths instead
/// of opening windows.
public protocol FinderRevealing {

    /// Reveals `path` in Finder (selecting it if it exists).
    func reveal(_ path: String)

}

/// `FinderRevealing` over `NSWorkspace.activateFileViewerSelecting`.
public final class WorkspaceFinderRevealing: FinderRevealing {

    /// Creates the live implementation.
    public init() {}

    public func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

}
