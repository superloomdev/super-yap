//
//  FakeAppLanguage.swift
//  Test support: scripted `AppLanguageControlling` — records selects.
//

import Foundation
@testable import SuperYap

/// Recorded-call `AppLanguageControlling` — a fixed list plus the
/// last `select` call, never touching `UserDefaults`.
final class FakeAppLanguage: AppLanguageControlling {

    /// The codes `available` reports.
    var available: [String] = ["en", "fr", "de"]

    /// The code `selected` reports.
    var selected: String?

    /// The code `systemResolved` reports.
    var systemResolved: String = "de"

    /// The value `systemIsSupported` reports.
    var systemIsSupported = true

    /// Every `select` argument, in order.
    private(set) var selects: [String?] = []

    func select(_ code: String?) {
        selects.append(code)
        selected = code
    }

}
