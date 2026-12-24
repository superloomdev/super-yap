//
//  TextInserterService.swift
//  Text inserter module: `PasteboardAccessing` over `NSPasteboard.general` — the only pasteboard seam.
//

// `text-inserter` is one of the three explicitly AppKit-bound core
// modules (`docs/architecture.md` "Module rules") — this is the only
// file allowed to touch `NSPasteboard` / `CGEvent`.
import AppKit
import Carbon
import os

/// `PasteboardAccessing` over `NSPasteboard.general` — the only place the
/// real pasteboard is touched.
public struct SystemPasteboard: PasteboardAccessing {

    /// Creates the live pasteboard accessor.
    public init() {}

    public var changeCount: Int {
        NSPasteboard.general.changeCount
    }

    /// Captures every item × type as raw `Data`, so a later `restore`
    /// rebuilds byte-identical items no matter what they carry
    /// (styled text, images, file URLs — not just plain strings).
    public func snapshot() -> PasteboardSnapshot {
        let items = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            var types: [String: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    types[type.rawValue] = data
                }
            }
            return types
        }
        return PasteboardSnapshot(items: items)
    }

    public func write(text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// Rebuilds each captured item with `setData` per type — the simplest
    /// restore that preserves rich content byte-for-byte.
    public func restore(_ snapshot: PasteboardSnapshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let items = snapshot.items.map { types -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in types {
                item.setData(data, forType: NSPasteboard.PasteboardType(type))
            }
            return item
        }
        if items.isEmpty == false {
            pasteboard.writeObjects(items)
        }
    }

}

/// `KeyEventPosting` over `CGEvent` — the only place synthetic key events
/// are posted.
public struct PasteShortcutPoster: KeyEventPosting {

    /// Virtual key code for `V` (`kVK_ANSI_V`).
    private static let keyCodeV: CGKeyCode = 9

    /// Creates the poster.
    public init() {}

    /// The live macOS Secure Event Input flag, not a query about the
    /// focused field. Another app can still be holding it.
    public var secureEventInputEnabled: Bool {
        IsSecureEventInputEnabled()
    }

    /// Posts ⌘V as a down+up pair into the HID event tap (SPEC §3 — the
    /// paste the frontmost app receives). ⌘ rides on both events' flags
    /// so the pair reads as a real chord.
    public func postPasteShortcut() throws(TextInserterError) {
        guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: Self.keyCodeV, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: Self.keyCodeV, keyDown: false)
        else {
            throw TextInserterError.eventCreationFailed
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    /// Posts Return (`kVK_Return` = 36) with no modifiers — the same
    /// HID tap the paste shortcut uses.
    public func postReturn() throws(TextInserterError) {
        let keyCodeReturn: CGKeyCode = 36
        guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: keyCodeReturn, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: keyCodeReturn, keyDown: false)
        else {
            throw TextInserterError.eventCreationFailed
        }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

}

/// `TextInserting` — the SPEC §3 paste-at-cursor flow.
@MainActor
public final class TextInserter: TextInserting {

    private let settings: any SettingsProviding
    private let permissions: any PermissionChecking
    private let pasteboard: any PasteboardAccessing
    private let poster: any KeyEventPosting
    private let clock: any Clocking
    private let frontmost: any FrontmostAppProviding

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "text-inserter"
    )

    /// Delay between posting ⌘V and restoring the clipboard — the window
    /// the target app gets to read the transcript off the pasteboard.
    /// Fixed at 500 ms (`docs/architecture.md` "Data flow"); public so
    /// the Overview tab's Limits can quote the real constant.
    public let settleDelay: Duration

    /// Creates the inserter.
    /// - Parameters:
    ///   - settings: reads `leaveTranscriptOnClipboard`.
    ///   - permissions: `recheck()`ed before every insert — a grant or
    ///     revocation can land while the app runs.
    ///   - pasteboard: clipboard seam (`SystemPasteboard` in production).
    ///   - poster: ⌘V seam (`PasteShortcutPoster` in production).
    ///   - clock: timing seam (`SystemClock` in production).
    ///   - settleDelay: restore delay (default 500 ms).
    public init(
        settings: any SettingsProviding,
        permissions: any PermissionChecking,
        pasteboard: any PasteboardAccessing = SystemPasteboard(),
        poster: any KeyEventPosting = PasteShortcutPoster(),
        clock: any Clocking = SystemClock(),
        frontmost: any FrontmostAppProviding = FrontmostAppService(),
        settleDelay: Duration = .milliseconds(500)
    ) {
        self.settings = settings
        self.permissions = permissions
        self.pasteboard = pasteboard
        self.poster = poster
        self.clock = clock
        self.frontmost = frontmost
        self.settleDelay = settleDelay
    }

    /// A `.captured` destination still names the frontmost app: same
    /// bundle ID AND same process — name and icon are display data,
    /// never identity. `.current` (explicit Paste Last) always matches.
    private func matches(_ destination: PasteDestination) -> Bool {
        switch destination {
        case .current:
            return true
        case let .captured(expected):
            guard let expected, let current = frontmost.frontmostApp(),
                  expected.processID != nil
            else { return false }
            return expected.bundleID == current.bundleID
                && expected.processID == current.processID
        }
    }

    /// SPEC §3 insert flow:
    ///
    /// 1. `permissions.recheck()` — Accessibility state can have changed
    ///    while the dictation ran.
    /// 2. Not `.trusted` → write the transcript to the clipboard and
    ///    leave it there (no snapshot, no restore) → `.copiedOnly`.
    /// 3. Trusted → verify `destination` still names the frontmost app
    ///    (`.captured` only) — a moved target refuses before anything
    ///    touches the clipboard, even when Secure Input is on → Secure
    ///    Input on → write the transcript and report `.secureInput`
    ///    (copy-only, no keys) → snapshot → refuse if the clipboard
    ///    moved mid-read → write transcript → re-verify → refuse if a
    ///    foreign write landed → recheck Secure Input immediately
    ///    before ⌘V (on → `.secureInput`: the transcript is already
    ///    ours on the clipboard — not restored over, nothing posted)
    ///    → post ⌘V → sleep `settleDelay` → restore the snapshot unless
    ///    `leaveTranscriptOnClipboard` or another write arrived
    ///    (`changeCount` moved) → `.pasted`.
    /// 4. A failed destination check, a moved clipboard
    ///    (`.clipboardChanged`) or a thrown post → `.failed` — and the
    ///    snapshot is restored only while we still own the clipboard,
    ///    never over somebody else's write.
    ///
    /// Secure Input is never toggled or worked around — the next take
    /// re-evaluates the live flag once the system clears it. A
    /// cancelled settle (`try?`) still restores: dropping the sleep is
    /// not a reason to leave the transcript on the clipboard.
    public func insert(
        text: String, destination: PasteDestination
    ) async -> InsertionResult {
        permissions.recheck()
        guard permissions.accessibility == .trusted else {
            pasteboard.write(text: text)
            return .copiedOnly
        }
        // A moved or unverifiable target never gets a synthetic paste —
        // the transcript stays untouched for History instead of
        // clobbering a different app's clipboard.
        guard matches(destination) else {
            return .failed(.targetChanged)
        }
        guard poster.secureEventInputEnabled == false else {
            pasteboard.write(text: text)
            return .secureInput
        }
        let snapshotChangeCount = pasteboard.changeCount
        let snapshot = pasteboard.snapshot()
        guard pasteboard.changeCount == snapshotChangeCount else {
            return .failed(.clipboardChanged)
        }
        pasteboard.write(text: text)
        let writtenChangeCount = pasteboard.changeCount
        guard matches(destination) else {
            if pasteboard.changeCount == writtenChangeCount {
                pasteboard.restore(snapshot)
            }
            return .failed(.targetChanged)
        }
        guard pasteboard.changeCount == writtenChangeCount else {
            return .failed(.clipboardChanged)
        }
        guard poster.secureEventInputEnabled == false else {
            return .secureInput
        }
        do {
            try poster.postPasteShortcut()
        } catch {
            logger.error("paste shortcut failed: \(error, privacy: .private)")
            if pasteboard.changeCount == writtenChangeCount {
                pasteboard.restore(snapshot)
            }
            return .failed(error)
        }
        try? await clock.sleep(for: settleDelay)
        if settings.leaveTranscriptOnClipboard == false, pasteboard.changeCount == writtenChangeCount {
            pasteboard.restore(snapshot)
        }
        return .pasted
    }

    /// Posts Return through the event poster — failures are ignored:
    /// the paste shortcut was already posted, a lost Return must not
    /// turn the dictation into an error. Permission, cancellation, secure input
    /// and the paste target are re-verified immediately before posting.
    public func pressReturn(destination: PasteDestination) async {
        permissions.recheck()
        guard permissions.accessibility == .trusted,
              Task.isCancelled == false,
              poster.secureEventInputEnabled == false,
              matches(destination)
        else { return }
        try? poster.postReturn()
    }

}
