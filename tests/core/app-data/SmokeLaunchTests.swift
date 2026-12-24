//
//  SmokeLaunchTests.swift
//  App data module tests: the smoke launch guard.
//

import Foundation
@testable import SuperYap
import Testing

/// The smoke bundle must use its provisioned home. The production
/// bundle is not subject to the smoke-only guard.
struct SmokeLaunchTests {

    private let bundle = URL(
        filePath: "/Users/example/smoke/Super Yap Smoke.app",
        directoryHint: .isDirectory
    )
    private let home = "/Users/example/smoke/home"
    private let support = URL(
        filePath: "/Users/example/smoke/home/Library/Application Support",
        directoryHint: .isDirectory
    )

    @Test("a smoke copy accepts its provisioned home and support directory")
    func acceptsIsolatedHome() {
        #expect(
            SmokeLaunch.allowsLaunch(
                bundleID: "co.superloom.superyap.smoke",
                bundleURL: bundle, homeOverride: home, supportDirectory: support
            )
        )
    }

    @Test("a smoke copy is rejected without its isolated home")
    func rejectsNonIsolatedLaunch() {
        // Missing environment: the default home resolves the real support.
        let realSupport = URL(
            filePath: "/Users/example/Library/Application Support",
            directoryHint: .isDirectory
        )
        #expect(
            SmokeLaunch.allowsLaunch(
                bundleID: "co.superloom.superyap.smoke",
                bundleURL: bundle, homeOverride: nil, supportDirectory: realSupport
            ) == false
        )
        // Matching environment but a support directory that is not the
        // provisioned one — a wrong launch must still fail closed.
        #expect(
            SmokeLaunch.allowsLaunch(
                bundleID: "co.superloom.superyap.smoke",
                bundleURL: bundle, homeOverride: home, supportDirectory: realSupport
            ) == false
        )
    }

    @Test("the production identity bypasses the smoke-specific check")
    func bypassesProductionIdentity() {
        #expect(
            SmokeLaunch.allowsLaunch(
                bundleID: "co.superloom.superyap",
                bundleURL: bundle, homeOverride: nil, supportDirectory: nil
            )
        )
    }

}
