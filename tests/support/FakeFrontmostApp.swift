//
//  FakeFrontmostApp.swift
//  Test support: Recorded-call `FrontmostAppProviding`: a canned snapshot plus a call.
//

import Foundation
@testable import SuperYap

/// Recorded-call `FrontmostAppProviding`: a canned snapshot plus a call
/// count, and an `emit(_:)` seam for `activations`.
final class FakeFrontmostApp: FrontmostAppProviding, @unchecked Sendable {

    /// Snapshot `frontmostApp()` returns; `nil` scripts "no frontmost app".
    var result: FrontmostApp?

    /// Number of times `frontmostApp()` was called.
    private(set) var callCount = 0

    /// Scripts "the world changed mid-check" — fires inside
    /// `frontmostApp()` after the call is counted.
    var onSnapshot: (() -> Void)?

    /// The live activations stream — tests `emit(_:)` into it.
    private(set) var activations: AsyncStream<FrontmostApp?>
    private var continuation: AsyncStream<FrontmostApp?>.Continuation?

    init() {
        var captured: AsyncStream<FrontmostApp?>.Continuation?
        activations = AsyncStream { captured = $0 }
        continuation = captured
    }

    func frontmostApp() -> FrontmostApp? {
        callCount += 1
        onSnapshot?()
        return result
    }

    /// Pushes an activation event — the coordinator's session task
    /// updates `targetApp` from it.
    func emit(_ app: FrontmostApp?) {
        continuation?.yield(app)
    }

}
