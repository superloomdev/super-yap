//
//  SettingsTests.swift
//  Settings module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `SettingsService` over `FakeKeyValueStore`: defaults, round-trips, and
/// independence between keys.
struct SettingsTests {

    private func makeService(_ store: FakeKeyValueStore = FakeKeyValueStore()) -> SettingsService {
        SettingsService(store: store)
    }

    @Test("the floating mic button defaults to off")
    func floatingMicDefaultsOff() {
        #expect(makeService().showsFloatingMicButton == false)
    }

    @Test("an enabled floating mic button round-trips through a second service on the same store")
    func floatingMicRoundTrip() {
        let store = FakeKeyValueStore()
        let writer = makeService(store)
        writer.showsFloatingMicButton = true
        #expect(makeService(store).showsFloatingMicButton)
    }

    @Test("resetToDefaults restores the floating mic default and keeps unrelated settings")
    func floatingMicReset() {
        let service = makeService()
        service.showsFloatingMicButton = true
        service.activeModelID = "parakeet-v3"
        service.resetToDefaults()
        #expect(service.showsFloatingMicButton == false)
        #expect(service.indicatorPlacement == .bottom)
        // The model pick and onboarding survive a reset.
        #expect(service.activeModelID == "parakeet-v3")
    }

}
