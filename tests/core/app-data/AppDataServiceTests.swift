//
//  AppDataServiceTests.swift
//  App data module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `AppDataService` behavior over temp directories — `removeAll` deletes
/// the folder, a missing folder is a no-op, `sizeOnDisk` sums the
/// recursive file sizes (`docs/decisions/0004` §3, `docs/ui.md` About).
struct AppDataServiceTests {

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("superyap-appdata-\(UUID().uuidString)", isDirectory: true)
    }

    @Test("removeAll deletes the data folder")
    func removeAll() throws {
        let directory = makeDirectory()
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("models", isDirectory: true),
            withIntermediateDirectories: true
        )
        try Data("x".utf8).write(to: directory.appendingPathComponent("settings.json"))

        try AppDataService(directory: directory).removeAll()
        #expect(FileManager.default.fileExists(atPath: directory.path) == false)
    }

    @Test("removeAll on a missing folder is a no-op")
    func removeAllMissing() throws {
        try AppDataService(directory: makeDirectory()).removeAll()
    }

    @Test("sizeOnDisk sums nested regular files")
    func sizeOnDisk() throws {
        let directory = makeDirectory()
        let nested = directory.appendingPathComponent("models/parakeet", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 100)
            .write(to: directory.appendingPathComponent("stats.json"))
        try Data(repeating: 1, count: 50)
            .write(to: nested.appendingPathComponent("bundle.marker"))

        #expect(AppDataService(directory: directory).sizeOnDisk() == 150)
    }

    @Test("a missing folder sizes as zero")
    func sizeOnDiskMissing() {
        #expect(AppDataService(directory: makeDirectory()).sizeOnDisk() == 0)
    }

}
