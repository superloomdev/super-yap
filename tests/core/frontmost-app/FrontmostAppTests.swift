//
//  FrontmostAppTests.swift
//  Frontmost app module tests.
//

import AppKit
import Foundation
@testable import SuperYap
import Testing

/// `FrontmostAppProviding` consumed through fakes — the real
/// `FrontmostAppService` wraps `NSWorkspace`, which tests must not touch,
/// so production coverage here is conformance only.
struct FrontmostAppTests {

    @Test("a nil canned result propagates as nil")
    func nilResult() {
        let provider: any FrontmostAppProviding = FakeFrontmostApp()
        #expect(provider.frontmostApp() == nil)
    }

    @Test("the canned snapshot round-trips through the protocol")
    func snapshotRoundTrips() {
        let fake = FakeFrontmostApp()
        fake.result = FrontmostApp(bundleID: "com.apple.TextEdit", name: "TextEdit")
        let provider: any FrontmostAppProviding = fake
        let snapshot = provider.frontmostApp()
        #expect(snapshot?.bundleID == "com.apple.TextEdit")
        #expect(snapshot?.name == "TextEdit")
        #expect(snapshot?.icon == nil)
    }

    @Test("the snapshot carries the app icon")
    func snapshotCarriesIcon() {
        let icon = NSImage()
        let fake = FakeFrontmostApp()
        fake.result = FrontmostApp(bundleID: "com.example.app", name: "Example", icon: icon)
        #expect(fake.frontmostApp()?.icon === icon)
    }

    @Test("each frontmostApp call is recorded")
    func callsAreCounted() {
        let fake = FakeFrontmostApp()
        _ = fake.frontmostApp()
        _ = fake.frontmostApp()
        #expect(fake.callCount == 2)
    }

    @Test("the production service conforms to FrontmostAppProviding")
    func productionConforms() {
        let provider: any FrontmostAppProviding = FrontmostAppService()
        #expect(type(of: provider) == FrontmostAppService.self)
    }

}
