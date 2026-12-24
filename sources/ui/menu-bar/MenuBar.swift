//
//  MenuBar.swift
//  Menu bar module: Owns the menu bar presence (`docs/ui.md` "Menu bar item").
//

import Foundation

/// Owns the menu bar presence (`docs/ui.md` "Menu bar item").
///
/// `MenuBarController` is the AppKit implementation; tests never touch it —
/// they drive `MenuBarViewModel` directly.
@MainActor
public protocol MenuBarControlling: AnyObject {

    /// Creates the status item and menu. Idempotent.
    func install()
    /// Removes the status item. Idempotent.
    func remove()

}

/// Terminates the application — the seam behind `NSApplication.terminate`
/// so view models (and their tests) never call AppKit.
@MainActor
public protocol ApplicationQuitting: AnyObject {

    /// Quits SuperYap.
    func terminate()

}

/// The icon variant drawn in the menu bar, mapped from `DictationState`
/// (`docs/ui.md` "Icon states").
public enum MenuIconState: Equatable, Sendable {

    /// Standard mic glyph — idle, and the transient result notices
    /// (`pasted`/`copied`/`tooShort`) which the indicator already narrates.
    case idle
    /// Filled mic — `starting`/`listening`.
    case recording
    /// Progress variant — `working`.
    case transcribing
    /// Badge/tinted variant — `error`/`noPermission`, the states that need
    /// the user. Auto-clears when the coordinator returns to `idle`.
    case attention

}

/// Pure formatting for the menu's non-interactive status line
/// (`docs/ui.md`: `Idle` / `Recording · 0:07` / `Transcribing…`).
public enum MenuStatusText {

    /// The status-line text for a coordinator state.
    ///
    /// Result/notice states collapse to `Idle`: their text lives in the
    /// indicator's own result dwell, and the menu line's vocabulary is
    /// fixed to the three spec strings.
    public static func line(state: DictationState, elapsed: Duration) -> String {
        switch state {
        case .starting, .listening:
            String(localized: "Recording · \(elapsedText(elapsed))")
        case .working:
            String(localized: "Transcribing…")
        case let .error(message):
            message
        case .noPermission:
            String(localized: "Allow Accessibility in Settings to dictate")
        case .idle, .pasted, .copied, .tooShort, .secureInput:
            String(localized: "Ready")
        }
    }

    /// `m:ss` elapsed text — the same rule the indicator timer uses
    /// (`docs/ui.md`: `Recording · 0:07`).
    public static func elapsedText(_ duration: Duration) -> String {
        let totalSeconds = Int(duration.components.seconds)
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    /// One-line menu title for an utterance: whitespace collapsed, capped
    /// at `limit` characters with a trailing ellipsis.
    public static func truncatedTitle(_ text: String, limit: Int = 60) -> String {
        let collapsed = text
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        guard collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(limit - 1)) + "…"
    }

}
