//
//  FakeKeyPoster.swift
//  Test support: Recorded-call `KeyEventPosting`: counts ⌘V posts and throws queued.
//

import Foundation
@testable import SuperYap

/// Recorded-call `KeyEventPosting`: counts ⌘V posts and throws queued
/// errors — no real `CGEvent` traffic.
final class FakeKeyPoster: KeyEventPosting, @unchecked Sendable {

    /// Secure-input flag reported to the inserter.
    var secureEventInputEnabled = false

    /// Every call, in order.
    enum Call: Equatable {

        case postPasteShortcut
        case postReturn

    }

    private(set) var calls: [Call] = []

    /// Optional shared log for cross-fake ordering assertions (`post`).
    var log: CallLog?

    /// Errors consumed one per post; a post succeeds when the queue is
    /// empty.
    var errors: [TextInserterError] = []

    /// Number of times ⌘V was posted.
    var postCount: Int {
        calls.count
    }

    func postPasteShortcut() throws(TextInserterError) {
        calls.append(.postPasteShortcut)
        log?.append("post")
        if errors.isEmpty == false {
            throw errors.removeFirst()
        }
    }

    func postReturn() throws(TextInserterError) {
        calls.append(.postReturn)
        if errors.isEmpty == false {
            throw errors.removeFirst()
        }
    }

}
