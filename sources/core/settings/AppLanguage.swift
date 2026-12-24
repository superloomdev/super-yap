//
//  AppLanguage.swift
//  Settings module: the app's display-language choice seam.
//

import Foundation

/// One picker row — nil code is "System default".
public struct LanguageOption: Equatable, Sendable {

    /// The BCP-47 code, or nil for System default.
    public let code: String?
    /// The label shown — each language in its own words.
    public let name: String

    /// Creates the option.
    public init(code: String?, name: String) {
        self.code = code
        self.name = name
    }

}

/// The app's display language — `select(nil)` restores System default.
/// Write-through to `UserDefaults` "AppleLanguages" is the documented
/// exception to settings.json: the OS reads the key at launch, so the
/// app cannot observe it through its own store (`docs/flows.md`).
public protocol AppLanguageControlling {

    /// The codes the app can show — bundled localizations the model
    /// understands.
    var available: [String] { get }
    /// The chosen code, nil while System default is active.
    var selected: String? { get }
    /// The code the app actually shows under "System default" — the
    /// user-global preferred list matched against `available`, "en"
    /// when nothing matches (`docs/accessibility-and-localization.md`).
    var systemResolved: String { get }
    /// False when the Mac's first language is not in `available` — the
    /// picker's caption then explains the English fallback.
    var systemIsSupported: Bool { get }
    /// Persists the choice; nil removes the override.
    func select(_ code: String?)

}

/// `UserDefaults`-backed `AppLanguageControlling`.
public struct AppLanguageService: AppLanguageControlling {

    /// Parakeet v3 languages — the app can only ship these.
    public static let parakeetLanguages: Set<String> = [
        "bg", "hr", "cs", "da", "nl", "en", "et", "fi", "fr", "de", "el",
        "hu", "it", "lv", "lt", "mt", "pl", "pt", "ro", "sk", "sl", "es",
        "sv", "ru", "uk"
    ]

    private static let key = "AppleLanguages"
    private let bundle: Bundle
    private let defaults: UserDefaults

    /// Creates the service over `bundle`'s localizations.
    public init(bundle: Bundle = .main, defaults: UserDefaults = .standard) {
        self.bundle = bundle
        self.defaults = defaults
    }

    /// Bundled codes minus "Base" minus anything Parakeet cannot do.
    public var available: [String] {
        bundle.localizations
            .filter { $0 != "Base" }
            .filter { Self.parakeetLanguages.contains($0) }
    }

    /// The persisted override — first entry, nil when unset.
    public var selected: String? {
        (defaults.stringArray(forKey: Self.key) ?? []).first
    }

    /// The user-global preference list — read via CFPreferences so our
    /// own app-level `AppleLanguages` override never feeds back
    /// (`Locale.preferredLanguages` would see it).
    private var systemPreferredLanguages: [String] {
        CFPreferencesCopyValue(
            "AppleLanguages" as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) as? [String] ?? []
    }

    public var systemResolved: String {
        Bundle.preferredLocalizations(
            from: available, forPreferences: systemPreferredLanguages
        ).first ?? "en"
    }

    public var systemIsSupported: Bool {
        let first = systemPreferredLanguages.first ?? "en"
        return available.contains(String(first.prefix(2)))
    }

    /// Writes the override or removes it for System default.
    public func select(_ code: String?) {
        if let code {
            defaults.set([code], forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// Picker options: "System default (resolved own name)" first,
    /// then each language in its own words.
    public static func options(
        for codes: [String], resolved: String
    ) -> [LanguageOption] {
        let locale = Locale(identifier: resolved)
        let resolvedName = locale.localizedString(forLanguageCode: resolved)?
            .capitalized(with: locale) ?? resolved
        let systemName = String(localized: "System default")
            + " (\(resolvedName))"
        return [LanguageOption(code: nil, name: systemName)]
            + codes.map { code in
                let locale = Locale(identifier: code)
                let name = locale.localizedString(forLanguageCode: code)?
                    .capitalized(with: locale) ?? code
                return LanguageOption(code: code, name: name)
            }
    }

}
