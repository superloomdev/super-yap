//
//  StatusBarViewModelTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `StatusBarViewModel` behavior — three items (Microphone, hotkey
/// keycaps, model), green/amber/secondary states, only-amber click
/// routing (`docs/ui.md` "Status bar"). Fakes only.
@MainActor
struct StatusBarViewModelTests {

    private let permissions = FakePermissions()
    private let store = FakeModelStore()
    private let hotkey = FakeHotkey()
    private let windowOpener = FakeWindowOpener()

    private func makeViewModel() -> StatusBarViewModel {
        StatusBarViewModel(
            permissions: permissions,
            store: store,
            hotkey: hotkey,
            windowOpener: windowOpener
        )
    }

    @Test("granted states show green items")
    func granted() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let items = makeViewModel().items
        #expect(items.map(\.tint) == [.green, .green, .green])
        #expect(items[0].icon == "mic.fill")
        #expect(items[0].title == "Microphone")
        #expect(items[1].keycaps == ["⌥", "Space"])
        #expect(items[1].title == nil)
        #expect(items[2].title == "Parakeet v3")
    }

    @Test("missing permissions show amber items")
    func missing() {
        permissions.microphone = .denied
        permissions.accessibility = .notTrusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let items = makeViewModel().items
        #expect(items[0].tint == .amber)
        #expect(items[0].title == "Microphone off")
        #expect(items[1].tint == .amber)
        #expect(items[1].keycaps == ["⌥", "Space"])
        #expect(items[1].title == "Accessibility off")
    }

    @Test("a downloaded model shows the green ready item")
    func modelReady() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let item = makeViewModel().items[2]
        #expect(item.icon == "checkmark.circle.fill")
        #expect(item.tint == .green)
        #expect(item.title == "Parakeet v3")
    }

    @Test("no model shows the amber No speech recognition model item")
    func noModel() {
        let item = makeViewModel().items[2]
        #expect(item.icon == "xmark.circle.fill")
        #expect(item.tint == .amber)
        #expect(item.title == "No speech recognition model")
    }

    @Test("an in-flight download shows the neutral progress item")
    func downloading() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.42)
        let item = makeViewModel().items[2]
        #expect(item.icon == "arrow.down.circle")
        #expect(item.tint == .secondary)
        #expect(item.title == "Downloading Parakeet v3 · 42%")
    }

    @Test("a preparing model shows the indeterminate item")
    func preparing() {
        store.statuses[ModelCatalog.parakeetV3.id] = .preparing
        let item = makeViewModel().items[2]
        #expect(item.icon == "arrow.down.circle")
        #expect(item.tint == .secondary)
        #expect(item.title == "Preparing Parakeet v3")
    }

    @Test("a corrupted model shows the amber repair item")
    func corrupted() {
        store.statuses[ModelCatalog.parakeetV3.id] = .corrupted(reason: "x")
        let item = makeViewModel().items[2]
        #expect(item.icon == "xmark.circle.fill")
        #expect(item.tint == .amber)
        #expect(item.title == "Parakeet v3 needs repair")
    }

    @Test("only items that need attention are clickable and route to Settings")
    func routing() {
        let viewModel = makeViewModel()
        // Missing (amber) items route — every fix lives on Settings.
        let expected: [WindowTab] = [.settings, .settings, .settings]
        for (index, tab) in expected.enumerated() {
            viewModel.open(viewModel.items[index])
            #expect(windowOpener.openedTabs.last == tab)
        }
        // Ready and in-flight items are plain text — a tap does nothing.
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let opensBefore = windowOpener.openedTabs.count
        for item in viewModel.items {
            #expect(item.isClickable == false)
            viewModel.open(item)
        }
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.5)
        #expect(viewModel.items[2].isClickable == false)
        viewModel.open(viewModel.items[2])
        #expect(windowOpener.openedTabs.count == opensBefore)
    }

    @Test("isReady is true only when every item is green")
    func isReady() {
        let viewModel = makeViewModel()
        #expect(viewModel.isReady == false)
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        #expect(viewModel.isReady)
        permissions.microphone = .denied
        #expect(viewModel.isReady == false)
        permissions.microphone = .granted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.5)
        #expect(viewModel.isReady == false)
    }

}
