//
//  FakeReduceMotion.swift
//  Test support: Scriptable `ReduceMotionChecking` — tests flip `shouldReduceMotion`.
//

import Foundation
@testable import SuperYap

/// Scriptable `ReduceMotionChecking` — tests flip `shouldReduceMotion`
/// instead of touching `NSWorkspace`.
final class FakeReduceMotion: ReduceMotionChecking, @unchecked Sendable {

    /// Value reported by `shouldReduceMotion`.
    var shouldReduceMotion: Bool

    /// Creates the fake; `false` by default (motion allowed).
    init(shouldReduceMotion: Bool = false) {
        self.shouldReduceMotion = shouldReduceMotion
    }

}
