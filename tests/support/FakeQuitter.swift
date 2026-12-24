//
//  FakeQuitter.swift
//  Test support: Recorded-call `ApplicationQuitting` for UI view-model tests — counts.
//

import Foundation
@testable import SuperYap

/// Recorded-call `ApplicationQuitting` for UI view-model tests — counts
/// `terminate()` calls instead of ending the test process.
@MainActor
final class FakeQuitter: ApplicationQuitting {

    /// Number of `terminate()` calls.
    private(set) var terminateCalls = 0

    func terminate() {
        terminateCalls += 1
    }

}
