//
//  FakeSettings.swift
//  Test support: Recorded-call `KeyValueStoring` — an in-memory dictionary plus call list.
//

import Foundation
@testable import SuperYap

/// Recorded-call `KeyValueStoring`: an in-memory dictionary plus a list of
/// every mutation, so tests can assert exactly which keys were written.
final class FakeKeyValueStore: KeyValueStoring, @unchecked Sendable {

    /// Every `set`/`remove` call, in order.
    enum Call: Equatable {

        case setBool(String, Bool)
        case setString(String, String)
        case setData(String, Data)
        case remove(String)

    }

    private(set) var calls: [Call] = []
    private var bools: [String: Bool] = [:]
    private var strings: [String: String] = [:]
    private var datas: [String: Data] = [:]

    func bool(forKey key: String) -> Bool? {
        bools[key]
    }

    func string(forKey key: String) -> String? {
        strings[key]
    }

    func data(forKey key: String) -> Data? {
        datas[key]
    }

    func set(_ value: Bool, forKey key: String) {
        bools[key] = value
        calls.append(.setBool(key, value))
    }

    func set(_ value: String, forKey key: String) {
        strings[key] = value
        calls.append(.setString(key, value))
    }

    func set(_ value: Data, forKey key: String) {
        datas[key] = value
        calls.append(.setData(key, value))
    }

    func remove(forKey key: String) {
        bools[key] = nil
        strings[key] = nil
        datas[key] = nil
        calls.append(.remove(key))
    }

}

/// Recorded-call `SettingsProviding`: plain stored properties plus a list of
/// which settings were written, for modules that persist through it.
final class FakeSettings: SettingsProviding, @unchecked Sendable {

    /// Names of settings whose setter ran, in order.
    private(set) var setCalls: [String] = []

    var indicatorPlacement: IndicatorPlacement = .bottom {
        didSet { setCalls.append("indicatorPlacement") }
    }

    var indicatorStyle: IndicatorStyle = .liveWords {
        didSet { setCalls.append("indicatorStyle") }
    }

    var leaveTranscriptOnClipboard = false {
        didSet { setCalls.append("leaveTranscriptOnClipboard") }
    }

    var playsSounds = true
    var escapeCancels = true
    var pressReturnAfterPaste = false
    var keepsRecordingsUntilTranscribed = true
    var launchAtLogin = false {
        didSet { setCalls.append("launchAtLogin") }
    }

    var showsFloatingMicButton = false {
        didSet { setCalls.append("showsFloatingMicButton") }
    }

    var activeModelID: String? {
        didSet { setCalls.append("activeModelID") }
    }

    var hasCompletedOnboarding = false {
        didSet { setCalls.append("hasCompletedOnboarding") }
    }

    var hotkeyShortcut: Data? {
        didSet { setCalls.append("hotkeyShortcut") }
    }

    /// How many times `resetToDefaults()` ran.
    private(set) var resetToDefaultsCalls = 0

    func resetToDefaults() {
        resetToDefaultsCalls += 1
        indicatorPlacement = .bottom
        indicatorStyle = .liveWords
        leaveTranscriptOnClipboard = false
        playsSounds = true
        escapeCancels = true
        pressReturnAfterPaste = false
        keepsRecordingsUntilTranscribed = true
        launchAtLogin = false
        showsFloatingMicButton = false
        hotkeyShortcut = nil
        // `activeModelID` and `hasCompletedOnboarding` survive a reset.
    }

}
