//
//  FakeActivationPolicy.swift
//  Test support: Recorded-call `ActivationPolicyControlling` — logs Dock-visibility.
//

import Foundation
@testable import SuperYap

/// Recorded-call `ActivationPolicyControlling` — logs Dock-visibility
/// changes instead of touching `NSApplication`.
@MainActor
final class FakeActivationPolicy: ActivationPolicyControlling {

    /// Every `setDockVisible` argument, in order.
    private(set) var calls: [Bool] = []

    func setDockVisible(_ visible: Bool) {
        calls.append(visible)
    }

}
