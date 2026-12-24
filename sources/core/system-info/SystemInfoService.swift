//
//  SystemInfoService.swift
//  System info module: `SystemInfoBackend` over `sysctlbyname`, `ProcessInfo`, and `task_info`.
//

import Foundation

/// `SystemInfoBackend` over `sysctlbyname`, `ProcessInfo`, and
/// `task_info`.
public final class FoundationSystemInfoBackend: SystemInfoBackend {

    /// Creates the live backend.
    public init() {}

    /// Reads a NUL-terminated string sysctl; `nil` on any failure or an
    /// empty result.
    public func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let nul = buffer.firstIndex(of: 0) ?? buffer.count
        return String(bytes: buffer.prefix(nul).map(UInt8.init), encoding: .utf8)
    }

    public var physicalMemory: UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    public var operatingSystemVersion: OperatingSystemVersion {
        ProcessInfo.processInfo.operatingSystemVersion
    }

    /// `task_info(TASK_VM_INFO).phys_footprint` — the number Activity
    /// Monitor shows as "Memory". Returns 0 when the kernel call fails.
    public func appMemoryFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return info.phys_footprint
    }

}

/// `SystemInfoProviding` — formats the backend's raw values into the
/// display strings (`docs/ui.md` "Overview tab · This Mac").
public final class SystemInfoService: SystemInfoProviding {

    private let backend: any SystemInfoBackend

    /// Creates the service.
    public init(backend: any SystemInfoBackend = FoundationSystemInfoBackend()) {
        self.backend = backend
    }

    public var info: SystemInfo {
        SystemInfo(
            chip: backend.sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon",
            memory: Self.memoryText(backend.physicalMemory),
            macOS: Self.macOSText(
                version: backend.operatingSystemVersion,
                build: backend.sysctlString("kern.osversion")
            )
        )
    }

    /// The app's resident footprint in bytes, straight from the backend.
    public func appMemoryFootprint() -> UInt64 {
        backend.appMemoryFootprint()
    }

    /// Whole-GB rounding — 38 654 705 664 bytes reads "36 GB".
    static func memoryText(_ bytes: UInt64) -> String {
        "\(Int((Double(bytes) / 1_073_741_824).rounded())) GB"
    }

    /// `"15.1 (24B83)"` — build dropped when the sysctl is unavailable.
    /// A nonzero patch is appended so 15.1.1 can never read as 15.1.
    static func macOSText(version: OperatingSystemVersion, build: String?) -> String {
        var text = "\(version.majorVersion).\(version.minorVersion)"
        if version.patchVersion != 0 {
            text += ".\(version.patchVersion)"
        }
        if let build {
            text += " (\(build))"
        }
        return text
    }

}
