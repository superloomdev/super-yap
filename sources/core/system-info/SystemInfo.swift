//
//  SystemInfo.swift
//  System info module: Immutable snapshot of the hardware/OS facts the Overview tab's "This Mac".
//

import Foundation

/// Immutable snapshot of the hardware/OS facts the Overview tab's "This Mac"
/// section displays (`docs/ui.md` "Overview tab"). Strings are preformatted
/// for display — composition happens in `SystemInfoService`, which is
/// unit-tested over `FakeSystemInfoBackend`.
public struct SystemInfo: Equatable, Sendable {

    /// Processor marketing name, e.g. "Apple M4 Max".
    public var chip: String
    /// Physical memory rounded to whole GB, e.g. "36 GB".
    public var memory: String
    /// Version + build, e.g. "15.1 (24B83)".
    public var macOS: String

    /// Creates a snapshot.
    public init(chip: String, memory: String, macOS: String) {
        self.chip = chip
        self.memory = memory
        self.macOS = macOS
    }

}

/// The Overview tab's system-information source (`docs/architecture.md`:
/// system APIs behind protocols; tests never hit the OS).
public protocol SystemInfoProviding {

    /// The formatted snapshot. Computed on each read — cheap sysctls,
    /// and a mid-run read cannot be stale in any way the UI cares about.
    var info: SystemInfo { get }

    /// The app's own resident memory footprint in bytes — the number
    /// Activity Monitor shows as "Memory" (decision 0005 §5).
    func appMemoryFootprint() -> UInt64

}

/// OS seam under `SystemInfoService` — the only place `sysctlbyname` /
/// `ProcessInfo` / `task_info` are touched (same pattern as
/// `HotkeyBackend`).
public protocol SystemInfoBackend {

    /// A string sysctl (`machdep.cpu.brand_string`, `kern.osversion`) or
    /// `nil` when unavailable.
    func sysctlString(_ name: String) -> String?
    /// `ProcessInfo.physicalMemory` — RAM in bytes.
    var physicalMemory: UInt64 { get }
    /// `ProcessInfo.operatingSystemVersion` — marketing version parts.
    var operatingSystemVersion: OperatingSystemVersion { get }
    /// `task_info(TASK_VM_INFO).phys_footprint` — the app's resident
    /// memory in bytes; 0 on failure.
    func appMemoryFootprint() -> UInt64

}
