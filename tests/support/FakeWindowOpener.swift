//
//  FakeWindowOpener.swift
//  Test support: Recorded-call `WindowOpening` for UI view-model tests — captures every.
//

import Foundation
@testable import SuperYap

/// Recorded-call `WindowOpening` for UI view-model tests — captures every
/// `open(tab:)` so tests can assert navigation (banner → Models tab,
/// menu → Home tab) without a window.
@MainActor
final class FakeWindowOpener: WindowOpening {

    /// Every tab passed to `open(tab:)`, in order.
    private(set) var openedTabs: [WindowTab] = []

    func open(tab: WindowTab) {
        openedTabs.append(tab)
    }

}
