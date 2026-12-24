//
//  CleanUpgradeDataTests.swift
//  App data module tests: the scoped keep-or-clean upgrade wipe.
//

import Foundation
@testable import SuperYap
import Testing

/// `CleanUpgradeData` against synthetic temp roots — real files, fixed
/// paths only; model data and unrecognized files must survive.
struct CleanUpgradeDataTests {

    /// A fresh UUID root under a symlink-normalized temp directory —
    /// `/var` aliases must not trip the redirected-path guard.
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString)
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data(text.utf8).write(to: url)
    }

    /// Seeds every path the clean owns plus the ones it must keep —
    /// fixed targets, the model tree, and an unrecognized file.
    private func seedInstall(at root: URL) throws {
        try write("history", to: root.appendingPathComponent("history.json"))
        try write("settings", to: root.appendingPathComponent("settings.json"))
        try write("wav", to: root.appendingPathComponent("recordings/take.wav"))
        try write("manifest-data", to: root.appendingPathComponent("models/manifest.json"))
        try write("model-data", to: root.appendingPathComponent("models/parakeet/marker"))
        try write("unknown", to: root.appendingPathComponent("unrecognized"))
    }

    @Test("clean keeps newest counts, model files, and unknown files")
    func cleanPreservesCountsAndModels() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        // Legacy combined counts and a newer pending journal.
        try write(
            """
            {"recent":[{"id":"F37A0C2D-498E-4CDF-8095-A61405FE7FD3","text":"old text","wordCount":2,"date":"2026-10-30T14:00:00Z"}],
            "totals":{"words":5},"dailyWords":{"2026-10-30":5}}
            """,
            to: root.appendingPathComponent("stats.json")
        )
        try write(
            """
            {"recent":[{"id":"F37A0C2D-498E-4CDF-8095-A61405FE7FD3","text":"sentinel transcript",
            "wordCount":2,"date":"2026-10-30T14:00:00Z"}],
            "totals":{"words":57},"dailyWords":{"2026-10-30":57}}
            """,
            to: root.appendingPathComponent(".stats-transaction.json")
        )
        try seedInstall(at: root)

        let data = CleanUpgradeData(directory: root, version: "1.0.3")
        #expect(data.shouldOffer)
        try data.clean(
            prepareCounts: {
                try StatsFiles(directory: root).prepareCountsForCleanUpgrade()
            },
            removeApplicationState: {}
        )

        // Counts survive as the newest (journal) values; no transcript.
        let stats = StatsStore(directory: root, clock: FakeStatsClock(Date()))
        #expect(stats.summary().totalWords == 57)
        let counts = try String(
            contentsOf: root.appendingPathComponent("stats.json"), encoding: .utf8
        )
        #expect(counts.contains("sentinel transcript") == false)
        #expect(counts.contains("\"recent\"") == false)

        // Models and unknown paths are never touched.
        #expect(try String(
            contentsOf: root.appendingPathComponent("models/manifest.json"),
            encoding: .utf8
        ) == "manifest-data")
        #expect(try String(
            contentsOf: root.appendingPathComponent("models/parakeet/marker"),
            encoding: .utf8
        ) == "model-data")
        #expect(try String(
            contentsOf: root.appendingPathComponent("unrecognized"), encoding: .utf8
        ) == "unknown")
        for name in [
            ".stats-transaction.json", "history.json", "recordings", "settings.json"
        ] {
            #expect(
                FileManager.default.fileExists(
                    atPath: root.appendingPathComponent(name).path
                ) == false
            )
        }
        #expect(FileManager.default.fileExists(
            atPath: root.appendingPathComponent(".clean-upgrade-v1-complete").path
        ) == false)

        // Marking completes the offer for this version.
        try data.markComplete()
        #expect(data.shouldOffer == false)
    }

    @Test("corrupt authoritative counts refuse cleanup before any removal")
    func corruptCountsRefuseCleanup() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("not json", to: root.appendingPathComponent("stats.json"))
        try write("settings", to: root.appendingPathComponent("settings.json"))
        try write("wav", to: root.appendingPathComponent("recordings/take.wav"))

        let data = CleanUpgradeData(directory: root, version: "1.0.3")
        #expect(throws: (any Error).self) {
            try data.clean(
                prepareCounts: {
                    try StatsFiles(directory: root).prepareCountsForCleanUpgrade()
                },
                removeApplicationState: {}
            )
        }
        #expect(FileManager.default.fileExists(
            atPath: root.appendingPathComponent("settings.json").path
        ))
        #expect(FileManager.default.fileExists(
            atPath: root.appendingPathComponent("recordings/take.wav").path
        ))
        #expect(FileManager.default.fileExists(
            atPath: root.appendingPathComponent(".clean-upgrade-v1-complete").path
        ) == false)
    }

    @Test("a symlinked payload path aborts the clean untouched")
    func symlinkedPayloadRefusesCleanup() throws {
        let parent = makeRoot()
        defer { try? FileManager.default.removeItem(at: parent) }
        let root = parent.appendingPathComponent("nested", isDirectory: true)
        try write("external", to: parent.appendingPathComponent("sentinel.txt"))
        try write("settings", to: root.appendingPathComponent("settings.json"))
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("history.json"),
            withDestinationURL: parent.appendingPathComponent("sentinel.txt")
        )

        let data = CleanUpgradeData(directory: root, version: "1.0.3")
        #expect(throws: CleanUpgradeDataError.redirectedPath) {
            try data.clean(
                prepareCounts: {
                    try StatsFiles(directory: root).prepareCountsForCleanUpgrade()
                },
                removeApplicationState: {}
            )
        }
        #expect(try String(
            contentsOf: parent.appendingPathComponent("sentinel.txt"), encoding: .utf8
        ) == "external")
        #expect(try String(
            contentsOf: root.appendingPathComponent("settings.json"), encoding: .utf8
        ) == "settings")
    }

    @Test("a symlinked marker aborts the clean before any removal")
    func symlinkedMarkerRefusesCleanup() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try seedInstall(at: root)
        let statsJSON = """
        {"recent":[],"totals":{"words":42},"dailyWords":{"2026-10-30":12}}
        """
        try write(statsJSON, to: root.appendingPathComponent("stats.json"))
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent(".clean-upgrade-v1-complete"),
            withDestinationURL: root.appendingPathComponent("unrecognized-marker-target")
        )

        #expect(throws: CleanUpgradeDataError.redirectedPath) {
            try CleanUpgradeData(directory: root, version: "1.0.3").clean(
                prepareCounts: {
                    try StatsFiles(directory: root).prepareCountsForCleanUpgrade()
                },
                removeApplicationState: {}
            )
        }
        #expect(try String(
            contentsOf: root.appendingPathComponent("settings.json"), encoding: .utf8
        ) == "settings")
        #expect(try String(
            contentsOf: root.appendingPathComponent("stats.json"), encoding: .utf8
        ) == statsJSON)
    }

    @Test("a failing OS removal leaves every original file in place")
    func osFailureLeavesOriginalFiles() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let statsJSON = """
        {"recent":[{"id":"F37A0C2D-498E-4CDF-8095-A61405FE7FD3","text":"legacy transcript","wordCount":2,"date":"2026-10-30T14:00:00Z"}],
        "totals":{"words":42},"dailyWords":{"2026-10-30":12}}
        """
        try write(statsJSON, to: root.appendingPathComponent("stats.json"))
        try write("settings", to: root.appendingPathComponent("settings.json"))

        struct StubError: Error {}
        let data = CleanUpgradeData(directory: root, version: "1.0.3")
        #expect(throws: StubError.self) {
            try data.clean(
                prepareCounts: {
                    try StatsFiles(directory: root).prepareCountsForCleanUpgrade()
                },
                removeApplicationState: { throw StubError() }
            )
        }
        // The counts write never ran — the combined file is untouched.
        #expect(try String(
            contentsOf: root.appendingPathComponent("stats.json"), encoding: .utf8
        ) == statsJSON)
        #expect(try String(
            contentsOf: root.appendingPathComponent("settings.json"), encoding: .utf8
        ) == "settings")
    }

    @Test("marking refuses a symlinked root without writing through it")
    func markRefusesSymlinkedRoot() throws {
        let parent = makeRoot()
        defer { try? FileManager.default.removeItem(at: parent) }
        let real = parent.appendingPathComponent("real", isDirectory: true)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: parent.appendingPathComponent("root-link", isDirectory: true),
            withDestinationURL: real
        )

        let data = CleanUpgradeData(
            directory: parent.appendingPathComponent("root-link", isDirectory: true),
            version: "1.0.3"
        )
        #expect(throws: CleanUpgradeDataError.redirectedPath) {
            try data.markComplete()
        }
        #expect(FileManager.default.fileExists(
            atPath: real.appendingPathComponent(".clean-upgrade-v1-complete").path
        ) == false)
    }

    @Test("a fresh install never offers, even after marking")
    func freshRootNeverOffers() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let data = CleanUpgradeData(directory: root, version: "1.0.3")
        #expect(data.shouldOffer == false)

        try data.markComplete()
        try write("legacy", to: root.appendingPathComponent("stats.json"))
        #expect(data.shouldOffer == false)
    }

    @Test("the marker suppresses only up to its recorded version")
    func offerScopesPerVersion() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try seedInstall(at: root)

        try CleanUpgradeData(directory: root, version: "1.0.9").markComplete()
        #expect(CleanUpgradeData(directory: root, version: "1.0.9").shouldOffer == false)
        #expect(CleanUpgradeData(directory: root, version: "1.0.8").shouldOffer == false)
        #expect(CleanUpgradeData(directory: root, version: "1.0.10").shouldOffer)

        try CleanUpgradeData(directory: root, version: "1.0.10").markComplete()
        #expect(CleanUpgradeData(directory: root, version: "1.0.10").shouldOffer == false)

        // An older version never rewrites a newer marker.
        try CleanUpgradeData(directory: root, version: "1.0.9").markCompleteIfNeeded()
        #expect(CleanUpgradeData(directory: root, version: "1.0.10").shouldOffer == false)
    }

}
