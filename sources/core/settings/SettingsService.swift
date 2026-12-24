//
//  SettingsService.swift
//  Settings module: Minimal key-value store behind `SettingsProviding`.
//

import Foundation
import Observation

/// Minimal key-value store behind `SettingsProviding`.
///
/// in-memory fake so no preference ever touches the real defaults domain.
public protocol KeyValueStoring: Sendable {

    /// Reads a `Bool` written with `set(_:Bool,forKey:)`.
    func bool(forKey key: String) -> Bool?
    /// Reads a `String` written with `set(_:String,forKey:)`.
    func string(forKey key: String) -> String?
    /// Reads `Data` previously written with `set(_:Data,forKey:)`.
    func data(forKey key: String) -> Data?
    /// Writes a `Bool`.
    func set(_ value: Bool, forKey key: String)
    /// Writes a `String`.
    func set(_ value: String, forKey key: String)
    /// Writes `Data`.
    func set(_ value: Data, forKey key: String)
    /// Removes any stored value for `key`.
    func remove(forKey key: String)

}

/// `SettingsProviding` over `settings.json` (`JSONFileStore.standard()`).
///
/// `@Observable` so surfaces bound to `indicatorPlacement` and
/// `showsFloatingMicButton` (the indicator position, the floating mic
/// launcher, the Settings row) refresh on write — the store stays
/// disk-authoritative, so the two computed accessors carry explicit
/// `access`/`withMutation` calls.
@Observable
public final class SettingsService: SettingsProviding, @unchecked Sendable {

    private let store: any KeyValueStoring

    /// Creates the service over `store` (`JSONFileStore.standard()` in
    /// production).
    public init(store: any KeyValueStoring = JSONFileStore.standard()) {
        self.store = store
    }

    public var indicatorPlacement: IndicatorPlacement {
        get {
            access(keyPath: \.indicatorPlacement)
            return store.string(forKey: SettingsKey.indicatorPlacement.rawValue)
                .flatMap(IndicatorPlacement.init(rawValue:)) ?? .bottom
        }
        set {
            withMutation(keyPath: \.indicatorPlacement) {
                store.set(newValue.rawValue, forKey: SettingsKey.indicatorPlacement.rawValue)
            }
        }
    }

    public var indicatorStyle: IndicatorStyle {
        get {
            let raw = store.string(forKey: SettingsKey.indicatorStyle.rawValue)
            if let stored = raw.flatMap(IndicatorStyle.init(rawValue:)) {
                return stored
            }
            return .liveWords
        }
        set {
            store.set(newValue.rawValue, forKey: SettingsKey.indicatorStyle.rawValue)
        }
    }

    public var keepsRecordingsUntilTranscribed: Bool {
        get { store.bool(forKey: SettingsKey.keepsRecordingsUntilTranscribed.rawValue) ?? true }
        set { store.set(newValue, forKey: SettingsKey.keepsRecordingsUntilTranscribed.rawValue) }
    }

    public var leaveTranscriptOnClipboard: Bool {
        get { store.bool(forKey: SettingsKey.leaveTranscriptOnClipboard.rawValue) ?? false }
        set { store.set(newValue, forKey: SettingsKey.leaveTranscriptOnClipboard.rawValue) }
    }

    public var launchAtLogin: Bool {
        get { store.bool(forKey: SettingsKey.launchAtLogin.rawValue) ?? false }
        set { store.set(newValue, forKey: SettingsKey.launchAtLogin.rawValue) }
    }

    public var playsSounds: Bool {
        get { store.bool(forKey: SettingsKey.playsSounds.rawValue) ?? true }
        set { store.set(newValue, forKey: SettingsKey.playsSounds.rawValue) }
    }

    public var escapeCancels: Bool {
        get { store.bool(forKey: SettingsKey.escapeCancels.rawValue) ?? true }
        set { store.set(newValue, forKey: SettingsKey.escapeCancels.rawValue) }
    }

    public var pressReturnAfterPaste: Bool {
        get { store.bool(forKey: SettingsKey.pressReturnAfterPaste.rawValue) ?? false }
        set { store.set(newValue, forKey: SettingsKey.pressReturnAfterPaste.rawValue) }
    }

    public var activeModelID: String? {
        get { store.string(forKey: SettingsKey.activeModelID.rawValue) }
        set {
            if let newValue {
                store.set(newValue, forKey: SettingsKey.activeModelID.rawValue)
            } else {
                store.remove(forKey: SettingsKey.activeModelID.rawValue)
            }
        }
    }

    public var hasCompletedOnboarding: Bool {
        get { store.bool(forKey: SettingsKey.hasCompletedOnboarding.rawValue) ?? false }
        set { store.set(newValue, forKey: SettingsKey.hasCompletedOnboarding.rawValue) }
    }

    public var showsFloatingMicButton: Bool {
        get {
            access(keyPath: \.showsFloatingMicButton)
            return store.bool(forKey: SettingsKey.showsFloatingMicButton.rawValue) ?? false
        }
        set {
            withMutation(keyPath: \.showsFloatingMicButton) {
                store.set(newValue, forKey: SettingsKey.showsFloatingMicButton.rawValue)
            }
        }
    }

    public var hotkeyShortcut: Data? {
        get { store.data(forKey: SettingsKey.hotkeyShortcut.rawValue) }
        set {
            if let newValue {
                store.set(newValue, forKey: SettingsKey.hotkeyShortcut.rawValue)
            } else {
                store.remove(forKey: SettingsKey.hotkeyShortcut.rawValue)
            }
        }
    }

    public func resetToDefaults() {
        for key: SettingsKey in [
            .indicatorStyle, .leaveTranscriptOnClipboard, .launchAtLogin,
            .hotkeyShortcut
        ] {
            store.remove(forKey: key.rawValue)
        }
        // The two observed accessors mutate through `withMutation` so
        // bound surfaces invalidate even when no value was stored.
        withMutation(keyPath: \.indicatorPlacement) {
            store.remove(forKey: SettingsKey.indicatorPlacement.rawValue)
        }
        withMutation(keyPath: \.showsFloatingMicButton) {
            store.remove(forKey: SettingsKey.showsFloatingMicButton.rawValue)
        }
    }

}
