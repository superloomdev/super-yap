//
//  AppDataService.swift
//  App data module: `AppDataManaging` over the real filesystem.
//

import Foundation

/// `AppDataManaging` over the real filesystem.
public struct AppDataService: AppDataManaging {

    /// The data folder this service manages.
    public let directory: URL
    private let fileManager: FileManager

    /// Creates the service over `directory`
    /// (`AppDataService.defaultDirectory()` in production).
    public init(directory: URL, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    public func removeAll() throws(AppDataError) {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        do {
            try fileManager.removeItem(at: directory)
        } catch {
            throw AppDataError.stepFailed("remove all data")
        }
    }

    /// Sums regular-file sizes under `directory`; unreadable entries and
    /// a missing folder contribute 0.
    public func sizeOnDisk() -> UInt64 {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: UInt64 = 0
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(
                forKeys: [.fileSizeKey, .isRegularFileKey]
            ), values.isRegularFile == true else { continue }
            total += UInt64(values.fileSize ?? 0)
        }
        return total
    }

    /// `~/Library/Application Support/SuperYap` — the same root
    /// `ModelStore.defaultInstallRoot()` and `JSONFileStore` share.
    ///
    /// In DEBUG builds only, `SY_APP_SUPPORT_DIR` replaces the app's
    /// support directory (`docs/dev-environment.md`); release builds
    /// ignore it.
    public static func defaultDirectory() -> URL {
        #if DEBUG
            let override = ProcessInfo.processInfo.environment["SY_APP_SUPPORT_DIR"]
            if let override, !override.isEmpty {
                return URL(fileURLWithPath: override, isDirectory: true)
            }
        #endif
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
        return appSupport.appendingPathComponent("SuperYap", isDirectory: true)
    }

}

/// `FileManager` is thread-safe for stateless operations, so the thin
/// struct wrapping it is safe to share across actors.
extension AppDataService: @unchecked Sendable {}
