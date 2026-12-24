//
//  SystemInfoTests.swift
//  System info module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `SystemInfoService` formatting — chip/memory/macOS composition plus
/// the app-footprint pass-through, over the fake backend.
struct SystemInfoTests {

    private let backend = FakeSystemInfoBackend()

    private func makeService() -> SystemInfoService {
        SystemInfoService(backend: backend)
    }

    @Test("chip comes from the brand_string sysctl")
    func chipFromSysctl() {
        backend.sysctls["machdep.cpu.brand_string"] = "Apple M4 Max"
        #expect(makeService().info.chip == "Apple M4 Max")
    }

    @Test("a missing sysctl falls back to Apple Silicon")
    func chipFallback() {
        #expect(makeService().info.chip == "Apple Silicon")
    }

    @Test("memory rounds to whole GB")
    func memory() {
        backend.physicalMemory = 38_654_705_664
        #expect(makeService().info.memory == "36 GB")
    }

    @Test("macOS combines marketing version and build")
    func macOS() {
        backend.operatingSystemVersion = OperatingSystemVersion(
            majorVersion: 15, minorVersion: 1, patchVersion: 0
        )
        backend.sysctls["kern.osversion"] = "24B83"
        #expect(makeService().info.macOS == "15.1 (24B83)")
    }

    @Test("a patch version is never dropped")
    func macOSPatch() {
        backend.operatingSystemVersion = OperatingSystemVersion(
            majorVersion: 15, minorVersion: 1, patchVersion: 1
        )
        backend.sysctls["kern.osversion"] = "24B91"
        #expect(makeService().info.macOS == "15.1.1 (24B91)")
    }

    @Test("a missing build leaves just the version")
    func macOSNoBuild() {
        backend.operatingSystemVersion = OperatingSystemVersion(
            majorVersion: 15, minorVersion: 0, patchVersion: 0
        )
        #expect(makeService().info.macOS == "15.0")
    }

    @Test("the app footprint passes through from the backend")
    func footprint() {
        backend.footprint = 1_234_567_890
        #expect(makeService().appMemoryFootprint() == 1_234_567_890)
    }

}
