//
//  FakeAppData.swift
//  Test support: Recorded-call `AppDataManaging` — no filesystem involved.
//

import Foundation
@testable import SuperYap

/// Recorded-call `AppDataManaging` — no filesystem involved.
final class FakeAppData: AppDataManaging, @unchecked Sendable {

    /// Every call, in order.
    enum Call: Equatable {

        case removeAll
        case sizeOnDisk

    }

    private let lock = NSLock()
    private var _calls: [Call] = []
    /// Every call, in order.
    var calls: [Call] {
        lock.withLock { _calls }
    }

    /// Error thrown by `removeAll` when set.
    var removeAllError: AppDataError?

    /// Values `sizeOnDisk` returns, in order; the last one repeats.
    var sizeResults: [UInt64] = [0]

    func removeAll() throws(AppDataError) {
        lock.withLock { _calls.append(.removeAll) }
        if let removeAllError {
            throw removeAllError
        }
    }

    func sizeOnDisk() -> UInt64 {
        lock.withLock {
            _calls.append(.sizeOnDisk)
            if sizeResults.count > 1 {
                return sizeResults.removeFirst()
            }
            return sizeResults.first ?? 0
        }
    }

}
