//
//  FileRevealing.swift
//  Reveals a kept recording in Finder (`docs/ui.md` History).
//

import AppKit
import Foundation

/// Reveals a file in Finder — the row action stays testable.
public protocol FileRevealing: Sendable {

    /// Shows `url` selected in a Finder window.
    func reveal(url: URL)

}

/// `FileRevealing` over `NSWorkspace`.
public struct WorkspaceFileRevealer: FileRevealing {

    /// Creates the revealer.
    public init() {}

    public func reveal(url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

}
