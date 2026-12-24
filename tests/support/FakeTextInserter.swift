//
//  FakeTextInserter.swift
//  Test support: Recorded-call `TextInserting` for modules that consume the protocol.
//

import Foundation
@testable import SuperYap

/// Recorded-call `TextInserting` for modules that consume the protocol
/// (dictation coordinator, menu commands) — queued results, captured
/// texts.
@MainActor
final class FakeTextInserter: TextInserting {

    /// Every `insert` call's text, in order.
    private(set) var insertedTexts: [String] = []

    /// Results consumed one per `insert`; when the queue empties the fake
    /// reports `.pasted`.
    var results: [InsertionResult] = []

    /// Every `insert` call's destination, in order.
    private(set) var destinations: [PasteDestination] = []

    func insert(
        text: String, destination: PasteDestination
    ) async -> InsertionResult {
        insertedTexts.append(text)
        destinations.append(destination)
        if results.isEmpty {
            return .pasted
        }
        return results.removeFirst()
    }

    /// Number of `pressReturn` calls.
    private(set) var pressReturnCalls = 0

    /// Destinations `pressReturn` was asked to post into.
    private(set) var returnDestinations: [PasteDestination] = []

    func pressReturn(destination: PasteDestination) async {
        pressReturnCalls += 1
        returnDestinations.append(destination)
    }

}
