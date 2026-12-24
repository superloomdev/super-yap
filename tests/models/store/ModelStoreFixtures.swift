//
//  ModelStoreFixtures.swift
//  Store module tests.
//

import CryptoKit
import Foundation
@testable import SuperYap

/// Shared builders for the `ModelStore` suites — kept internal so both
/// `ModelStoreTests` and `ModelStoreVerifyTests` use them.
enum ModelStoreFixtures {

    /// A `parakeet`-engine descriptor the tests control — distinct ids
    /// keep call assertions unambiguous while every file lands in the
    /// store's one `parakeet/` directory.
    static func engineModel(
        id: String = "parakeet-test",
        sizeBytes: Int64? = nil,
        sha256: String? = nil,
        version: String = "7"
    ) -> ModelDescriptor {
        ModelDescriptor(
            id: id,
            engine: .parakeet,
            displayName: "Test Parakeet",
            sizeBytes: sizeBytes,
            version: version,
            url: nil,
            sha256: sha256,
            isDefault: false
        )
    }

    /// A `ModelStore` test rig — the store, its install root, and the
    /// fake engine downloader wired into it.
    @MainActor
    struct StoreRig {

        /// The store under test.
        let store: ModelStore
        /// The `models/` install root.
        let root: URL
        /// The injected `FakeEngineModelDownload`.
        let downloader: FakeEngineModelDownload

    }

    /// A `ModelStore` over a fresh temp install root (or `installRoot`
    /// when supplied). The engine downloader defaults to a fake that
    /// installs into the store's `parakeet/` directory.
    @MainActor
    static func makeStore(
        engineDownloader: FakeEngineModelDownload? = nil,
        settings: FakeSettings = FakeSettings(),
        installRoot: URL? = nil
    ) -> StoreRig {
        let root = installRoot ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-store-\(UUID().uuidString)")
        let downloader = engineDownloader ?? FakeEngineModelDownload(
            installDirectory: root.appendingPathComponent("parakeet", isDirectory: true)
        )
        return StoreRig(
            store: ModelStore(
                installRoot: root,
                activeModelStore: settings,
                engineDownloader: downloader
            ),
            root: root,
            downloader: downloader
        )
    }

    /// Lowercase-hex SHA-256 of `data`, matching `ModelStore`'s digest
    /// format for checksum assertions.
    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { byte in String(format: "%02x", byte) }.joined()
    }

}

@MainActor
extension ModelStore {

    /// Polls the published status until it reaches `status` —
    /// bounded, no sleeps; a stuck transition fails the `#expect`
    /// that follows.
    func waitForStatus(_ status: ModelStatus, of model: ModelDescriptor) async {
        for _ in 0 ..< 2000 where self.status(of: model) != status {
            await Task.yield()
        }
    }

}
