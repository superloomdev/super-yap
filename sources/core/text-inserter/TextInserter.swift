//
//  TextInserter.swift
//  Text inserter module: Outcome of one transcript insertion — drives the indicator result.
//

import Foundation

/// Outcome of one transcript insertion — drives the indicator's
/// `pasted` / `copied` / error states (`docs/architecture.md` "Data
/// flow", `docs/ui.md` "State machine").
public enum InsertionResult: Equatable, Sendable {

    /// The paste shortcut was posted; the previous clipboard was restored
    /// unless "leave transcript on clipboard" is set.
    case pasted
    /// Accessibility trust is missing, so nothing was pasted — the
    /// transcript was left on the clipboard instead (SPEC §3: never lose
    /// the transcript).
    case copiedOnly
    /// Secure input is on — ⌘V was not posted; the transcript was left
    /// on the clipboard (`docs/edge-cases.md`).
    case secureInput
    /// Posting ⌘V was refused or failed, or the clipboard changed
    /// mid-insert; the snapshot is restored only while the inserter
    /// still owns the clipboard. The typed cause drives the
    /// indicator's error copy.
    case failed(TextInserterError)

}

/// Which app an insert is allowed to paste into.
public enum PasteDestination: Equatable, Sendable {

    /// Explicit menu Paste Last, into the current app.
    case current
    /// A dictation take's stop-time app. Nil means no target could be
    /// verified — the inserter refuses a synthetic paste into an
    /// unknown app and copies instead of clobbering.
    case captured(FrontmostApp?)

}

/// A byte-exact capture of the general pasteboard's contents.
///
/// `items` holds one entry per pasteboard item, each mapping a type
/// identifier (`NSPasteboard.PasteboardType` raw value, e.g.
/// `public.utf8-plain-text`) to its raw bytes — enough to rebuild the
/// identical clipboard state after a paste (SPEC §3 clipboard
/// preservation). Plain `String`/`Data` so tests never touch
/// `NSPasteboard`.
public struct PasteboardSnapshot: Equatable, Sendable {

    /// Every captured pasteboard item as `typeIdentifier → bytes`.
    public var items: [[String: Data]]

    /// Creates a snapshot value.
    public init(items: [[String: Data]] = []) {
        self.items = items
    }

}

/// Read/write/restore the user's clipboard.
///
/// Production wraps `NSPasteboard.general`; tests drive `FakePasteboard`.
/// Calls happen on the main actor — the only caller (`TextInserting`) is
/// `@MainActor` and pasteboard traffic is main-thread by convention.
public protocol PasteboardAccessing: Sendable {

    /// The pasteboard's change counter — a restore is only safe while it
    /// still equals the value read after our own write.
    var changeCount: Int { get }

    /// Captures the current clipboard contents for a later `restore`.
    func snapshot() -> PasteboardSnapshot
    /// Replaces the clipboard contents with `text` (one string item).
    func write(text: String)
    /// Puts a previously captured `snapshot` back onto the clipboard.
    func restore(_ snapshot: PasteboardSnapshot)

}

/// Failure posting a synthetic key event (`KeyEventPosting`), the
/// paste target moving between stop and post, or the clipboard
/// changing under the inserter.
public enum TextInserterError: Error, Equatable, Sendable {

    /// `CGEvent(keyboardEventSource:virtualKey:keyDown:)` returned nil.
    case eventCreationFailed
    /// The app that was frontmost when dictation stopped is no longer
    /// there (or never could be verified) — the synthetic paste is
    /// refused so text cannot land in a different app.
    case targetChanged
    /// The clipboard changed before the paste shortcut could be sent.
    case clipboardChanged

}

/// Posts synthesized key events (production: `CGEvent`).
public protocol KeyEventPosting: Sendable {

    /// The live macOS Secure Event Input flag. It can be on even when a
    /// normal field is focused. Do not post synthetic keys while it is on.
    var secureEventInputEnabled: Bool { get }

    /// Posts a ⌘V key-down/key-up pair at the HID event tap.
    /// - Throws: `TextInserterError` when the event cannot be synthesized.
    func postPasteShortcut() throws(TextInserterError)

    /// Posts Return as a down+up pair through the same tap — used by the
    /// opt-in "Press Return after pasting" setting.
    func postReturn() throws(TextInserterError)

}

/// Inserts a finished transcript at the cursor.
///
/// `@MainActor`: pasteboard access and event posting are main-thread
/// operations, and the coordinator (the only caller) is main-actor too.
@MainActor
public protocol TextInserting {

    /// Runs the SPEC §3 insert flow against `destination`: Accessibility
    /// recheck → copy-only fallback | target check → Secure Input check
    /// → snapshot → write → target recheck → ownership check → Secure
    /// Input recheck → ⌘V → settle → ownership-checked restore. A
    /// clipboard that moves before ⌘V is refused rather than pasted
    /// over (`TextInserterError`).
    func insert(text: String, destination: PasteDestination) async -> InsertionResult

    /// Sends a plain Return key — "Press Return after pasting" calls
    /// this 80 ms after a successful `.pasted` insert, still guarded by
    /// the same destination check.
    func pressReturn(destination: PasteDestination) async

}

public extension TextInserting {

    /// Explicit menu Paste Last — targets the current app.
    func insert(text: String) async -> InsertionResult {
        await insert(text: text, destination: .current)
    }

}
