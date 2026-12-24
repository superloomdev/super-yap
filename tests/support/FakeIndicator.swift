//
//  FakeIndicator.swift
//  Test support: Recorded-call `IndicatorPresenting` for composition-root tests —.
//

import Foundation
@testable import SuperYap

/// Recorded-call `IndicatorPresenting` for composition-root tests —
/// asserts that `start`/`stop` were driven, never touches a window.
@MainActor
final class FakeIndicator: IndicatorPresenting {

    /// Every call, in order.
    enum Call: Equatable {

        case start
        case stop

    }

    private(set) var calls: [Call] = []

    func start() {
        calls.append(.start)
    }

    func stop() {
        calls.append(.stop)
    }

}
