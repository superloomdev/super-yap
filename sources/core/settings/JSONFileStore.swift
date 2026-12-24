//
//  JSONFileStore.swift
//  Settings module: `KeyValueStoring` backed by `settings.json` under the app-data folder.
//

import Foundation

/// `KeyValueStoring` backed by `settings.json` under the app-data folder
/// (`docs/decisions/0004` §3 — all app data in one folder).
///
/// Values are held in memory after the initial load; every mutation
/// rewrites the file atomically (`data.write(options: .atomic)`), so a
/// crash mid-write can never leave a truncated file. A corrupt file
/// reads as empty rather than crashing — the same contract the stats
/// store keeps.
///
/// keys are never read again.
public final class JSONFileStore: KeyValueStoring, @unchecked Sendable {

    /// One stored setting value, tagged by type.
    private enum StoredValue: Codable, Equatable {

        case bool(Bool)
        case string(String)
        case data(Data)

    }

    private let fileURL: URL
    private let fileManager: FileManager
    private let lock = NSLock()
    private var values: [String: StoredValue]

    /// Creates the store over `fileURL`.
    /// - Parameters:
    ///   - fileURL: the settings file location.
    ///   - fileManager: filesystem access (tests use temp dirs).
    ///     does not exist yet.
    public init(
        fileURL: URL,
        fileManager: FileManager = .default,
    ) {
        self.fileURL = fileURL
        self.fileManager = fileManager
        values = Self.load(from: fileURL)
    }

    public func bool(forKey key: String) -> Bool? {
        guard case let .bool(value)? = lock.withLock({ values[key] }) else { return nil }
        return value
    }

    public func string(forKey key: String) -> String? {
        guard case let .string(value)? = lock.withLock({ values[key] }) else { return nil }
        return value
    }

    public func data(forKey key: String) -> Data? {
        guard case let .data(value)? = lock.withLock({ values[key] }) else { return nil }
        return value
    }

    public func set(_ value: Bool, forKey key: String) {
        mutate { $0[key] = .bool(value) }
    }

    public func set(_ value: String, forKey key: String) {
        mutate { $0[key] = .string(value) }
    }

    public func set(_ value: Data, forKey key: String) {
        mutate { $0[key] = .data(value) }
    }

    public func remove(forKey key: String) {
        mutate { $0[key] = nil }
    }

    /// Applies `change` under the lock and persists the result atomically.
    private func mutate(_ change: (inout [String: StoredValue]) -> Void) {
        lock.withLock {
            change(&values)
            Self.persist(values, to: fileURL, fileManager: fileManager)
        }
    }

    /// Reads `fileURL` into memory; a missing or corrupt file yields an
    /// empty dictionary.
    private static func load(from fileURL: URL) -> [String: StoredValue] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: StoredValue].self, from: data)) ?? [:]
    }

    /// Writes the whole dictionary with `.atomic` — a reader never sees a
    /// partial file.
    private static func persist(
        _ values: [String: StoredValue],
        to fileURL: URL,
        fileManager: FileManager
    ) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(values) else { return }
        try? fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }

    /// `~/Library/Application Support/SuperYap/settings.json`.
    ///
    /// In DEBUG builds only, `SY_APP_SUPPORT_DIR` replaces the app's
    /// support directory (`docs/dev-environment.md`); release builds
    /// ignore it.
    public static func defaultFileURL(
        fileManager: FileManager = .default
    ) -> URL {
        #if DEBUG
            let override = ProcessInfo.processInfo.environment["SY_APP_SUPPORT_DIR"]
            if let override, !override.isEmpty {
                return URL(fileURLWithPath: override, isDirectory: true)
                    .appendingPathComponent("settings.json")
            }
        #endif
        let appSupport = fileManager
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("SuperYap", isDirectory: true)
            .appendingPathComponent("settings.json")
    }

    /// The production store: `settings.json` at the default location.
    public static func standard() -> JSONFileStore {
        JSONFileStore(fileURL: defaultFileURL())
    }

}
