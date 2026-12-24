//
//  CallLog.swift
//  Test support: A shared in-order log a test can inject into several fakes to assert.
//

import Foundation
@testable import SuperYap

/// A shared in-order log a test can inject into several fakes to assert
/// cross-module call order — e.g. text-inserter's
/// snapshot → write → post → restore sequence, where no single fake's
/// `calls` array can see the whole flow.
final class CallLog {

    /// Every recorded entry, in order.
    private(set) var entries: [String] = []

    /// Records `entry`.
    func append(_ entry: String) {
        entries.append(entry)
    }

}
