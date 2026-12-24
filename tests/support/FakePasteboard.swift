//
//  FakePasteboard.swift
//  Test support: Recorded-call `PasteboardAccessing` — an in-memory clipboard.
//

import AppKit
@testable import SuperYap

/// Recorded-call `PasteboardAccessing`: an in-memory clipboard that
/// models the real one's semantics — `snapshot()` captures `items`,
/// `write(text:)` replaces them, `restore(_:)` puts a snapshot back.
final class FakePasteboard: PasteboardAccessing, @unchecked Sendable {

    /// Every call, in order.
    enum Call: Equatable {

        case snapshot
        case write(String)
        case restore(PasteboardSnapshot)

    }

    private(set) var calls: [Call] = []

    /// Optional shared log for cross-fake ordering assertions
    /// (`snapshot`/`write`/`restore` entries).
    var log: CallLog?

    /// Current clipboard contents — seed it to script "the user had X on
    /// their clipboard", inspect it after `restore` to prove the contents
    /// came back byte-identical.
    var items: [[String: Data]] = []

    /// Scripts "somebody else wrote while the snapshot was being read" —
    /// fires inside `snapshot()` after the items were frozen.
    var onSnapshot: (() -> Void)?

    /// Text of the most recent `write(text:)`; cleared by `restore`, so
    /// tests can assert "the transcript is what's on the clipboard".
    private(set) var writtenText: String?

    /// Mirrors `NSPasteboard.changeCount` — bumps on every mutation.
    private(set) var changeCount = 0

    /// Scripts "somebody else wrote to the clipboard" mid-insert.
    func simulateForeignWrite() {
        changeCount += 1
    }

    func snapshot() -> PasteboardSnapshot {
        calls.append(.snapshot)
        log?.append("snapshot")
        let snapshot = PasteboardSnapshot(items: items)
        onSnapshot?()
        return snapshot
    }

    func write(text: String) {
        calls.append(.write(text))
        log?.append("write")
        writtenText = text
        changeCount += 1
        items = [[NSPasteboard.PasteboardType.string.rawValue: Data(text.utf8)]]
    }

    func restore(_ snapshot: PasteboardSnapshot) {
        calls.append(.restore(snapshot))
        log?.append("restore")
        writtenText = nil
        changeCount += 1
        items = snapshot.items
    }

}
