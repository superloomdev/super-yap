//
//  FakeStaleCopyCleaner.swift
//  Test support: Recorded-call `StaleCopyCleaning` — counts launches' cleanup runs.
//

import Foundation
@testable import SuperYap

/// Recorded-call `StaleCopyCleaning` — counts launches' cleanup runs
/// instead of touching LaunchServices.
final class FakeStaleCopyCleaner: StaleCopyCleaning, @unchecked Sendable {

    private let lock = NSLock()
    private var _calls = 0

    /// Number of `cleanStaleCopies` calls.
    var calls: Int {
        lock.withLock { _calls }
    }

    func cleanStaleCopies() async {
        lock.withLock { _calls += 1 }
    }

}
