//
//  FakeSystemInfo.swift
//  Test support: Settable `SystemInfoProviding` — About view-model tests inject canned.
//

import Foundation
@testable import SuperYap

/// Settable `SystemInfoProviding` — About view-model tests inject canned
/// values.
final class FakeSystemInfo: SystemInfoProviding {

    /// The snapshot the provider reports.
    var info = SystemInfo(
        chip: "Apple M4 Max",
        memory: "36 GB",
        macOS: "15.1 (24B83)"
    )

    /// Values `appMemoryFootprint()` returns, in order; the last one
    /// repeats once the queue empties.
    var footprintResults: [UInt64] = [400_000_000]

    func appMemoryFootprint() -> UInt64 {
        if footprintResults.count > 1 {
            return footprintResults.removeFirst()
        }
        return footprintResults.first ?? 0
    }

}

/// Canned `SystemInfoBackend` — sysctl strings by name plus settable
/// memory/version/footprint so service formatting is tested without the
/// OS.
final class FakeSystemInfoBackend: SystemInfoBackend {

    /// Per-name sysctl results; missing keys read as unavailable.
    var sysctls: [String: String] = [:]
    /// RAM in bytes.
    var physicalMemory: UInt64 = 0
    /// Marketing version parts.
    var operatingSystemVersion = OperatingSystemVersion(majorVersion: 15, minorVersion: 1, patchVersion: 0)
    /// App resident footprint in bytes.
    var footprint: UInt64 = 0

    func sysctlString(_ name: String) -> String? {
        sysctls[name]
    }

    func appMemoryFootprint() -> UInt64 {
        footprint
    }

}

/// Recorded-path `FinderRevealing` for the Models-folder action.
final class FakeFinderRevealing: FinderRevealing {

    /// Paths passed to `reveal`, in order.
    private(set) var revealedPaths: [String] = []

    func reveal(_ path: String) {
        revealedPaths.append(path)
    }

}
