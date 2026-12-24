//
//  JSONFileStoreTests.swift
//  Settings module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `JSONFileStore` behavior — typed round-trips, atomic file writes,
/// corrupt-file resilience, and the one-time `UserDefaults` migration
/// (`docs/decisions/0004` §3).
struct JSONFileStoreTests {

    private func makeFileURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-settings-\(UUID().uuidString)")
            .appendingPathComponent("settings.json")
    }

    @Test("values round-trip through a second store over the same file")
    func roundTrip() {
        let url = makeFileURL()
        let first = JSONFileStore(fileURL: url)
        first.set(true, forKey: "flag")
        first.set("top", forKey: "placement")
        first.set(Data([1, 2, 3]), forKey: "shortcut")

        let second = JSONFileStore(fileURL: url)
        #expect(second.bool(forKey: "flag") == true)
        #expect(second.string(forKey: "placement") == "top")
        #expect(second.data(forKey: "shortcut") == Data([1, 2, 3]))
    }

    @Test("remove deletes the key from the file")
    func remove() {
        let url = makeFileURL()
        let store = JSONFileStore(fileURL: url)
        store.set("x", forKey: "key")
        store.remove(forKey: "key")
        #expect(JSONFileStore(fileURL: url).string(forKey: "key") == nil)
    }

    @Test("a missing key reads nil not false")
    func missingKey() {
        #expect(JSONFileStore(fileURL: makeFileURL()).bool(forKey: "nope") == nil)
    }

    @Test("a corrupt file reads as empty and accepts new writes")
    func corruptFile() throws {
        let url = makeFileURL()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data("not json".utf8).write(to: url)
        let store = JSONFileStore(fileURL: url)
        #expect(store.string(forKey: "k") == nil)
        store.set("v", forKey: "k")
        #expect(JSONFileStore(fileURL: url).string(forKey: "k") == "v")
    }

}
