//
//  FakeAnnouncer.swift
//  Test support: Recorded-call `AccessibilityAnnouncing` — collects the announced texts.
//

@testable import SuperYap

/// Recorded-call `AccessibilityAnnouncing`: `texts` collects every
/// announced string in order.
final class FakeAnnouncer: AccessibilityAnnouncing, @unchecked Sendable {

    /// Every announced text, in order.
    var texts: [String] = []

    /// Records `text`.
    func announce(_ text: String) {
        texts.append(text)
    }

}
