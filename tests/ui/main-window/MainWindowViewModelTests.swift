//
//  MainWindowViewModelTests.swift
//  Main window module tests.
//

import Foundation
import Observation
@testable import SuperYap
import Testing

/// `MainWindowViewModel` behavior — tab selection, the session-scoped
/// onboarding gate (`docs/permissions.md`, decision 0004 §4), activation
/// recheck. Fakes only.
@MainActor
struct MainWindowViewModelTests {

    /// Mutable readiness the `isReady` closure reads — flippable
    /// mid-test. `@Observable` so the view model's readiness
    /// observation actually tracks the flip.
    @Observable
    final class ReadinessFlag {

        var value = false

    }

    private let permissions = FakePermissions()
    private let clock = TestClock()

    private func makeViewModel(
        isReady: @escaping @MainActor () -> Bool = { false }
    ) -> MainWindowViewModel {
        MainWindowViewModel(permissions: permissions, isReady: isReady, clock: clock)
    }

    @Test("the window starts on Settings while anything is missing")
    func startTabNotReady() {
        #expect(makeViewModel().selectedTab == .settings)
    }

    @Test("the window starts on Overview when everything is ready")
    func startTabReady() {
        #expect(makeViewModel(isReady: { true }).selectedTab == .overview)
    }

    @Test("applyStartTab re-evaluates the rule")
    func applyStartTabReevaluates() {
        let readiness = ReadinessFlag()
        let viewModel = makeViewModel(isReady: { readiness.value })
        #expect(viewModel.selectedTab == .settings)
        readiness.value = true
        viewModel.applyStartTab()
        #expect(viewModel.selectedTab == .overview)
    }

    @Test("readiness flipping true lifts an auto-picked Settings to Overview")
    func readinessFlipLiftsAutoPick() async {
        let readiness = ReadinessFlag()
        let viewModel = makeViewModel(isReady: { readiness.value })
        #expect(viewModel.selectedTab == .settings)
        #expect(viewModel.autoPickedTab)
        viewModel.setWindowVisible(true)
        readiness.value = true
        for _ in 0 ..< 2000 where viewModel.selectedTab != .overview {
            await Task.yield()
        }
        #expect(viewModel.selectedTab == .overview)
    }

    @Test("a hidden window does not lift on a readiness flip")
    func hiddenWindowDoesNotLift() async {
        let readiness = ReadinessFlag()
        let viewModel = makeViewModel(isReady: { readiness.value })
        // Never shown — no observation is armed.
        readiness.value = true
        for _ in 0 ..< 200 {
            await Task.yield()
        }
        #expect(viewModel.selectedTab == .settings)
        viewModel.applyStartTab()
        #expect(viewModel.selectedTab == .overview)
    }

    @Test("a user-picked tab never lifts — reactivation keeps it")
    func userPickedTabNeverLifts() async {
        let readiness = ReadinessFlag()
        let viewModel = makeViewModel(isReady: { readiness.value })
        viewModel.setWindowVisible(true)
        viewModel.noteManualSelection()
        readiness.value = true
        for _ in 0 ..< 200 {
            await Task.yield()
        }
        #expect(viewModel.selectedTab == .settings)
        viewModel.refreshStartTab()
        #expect(viewModel.selectedTab == .settings)
    }

    @Test("a readiness flip while hidden lifts on deminiaturize")
    func hiddenFlipLiftsOnReopen() async {
        let readiness = ReadinessFlag()
        let viewModel = makeViewModel(isReady: { readiness.value })
        viewModel.setWindowVisible(true)
        viewModel.setWindowVisible(false)
        readiness.value = true
        for _ in 0 ..< 200 {
            await Task.yield()
        }
        #expect(viewModel.selectedTab == .settings)
        viewModel.setWindowVisible(true)
        #expect(viewModel.selectedTab == .overview)
    }

    @Test("a manual pick survives minimize and deminiaturize")
    func manualSurvivesMinimize() {
        let readiness = ReadinessFlag()
        let viewModel = makeViewModel(isReady: { readiness.value })
        viewModel.setWindowVisible(true)
        viewModel.selectedTab = .history
        viewModel.noteManualSelection()
        viewModel.setWindowVisible(false)
        readiness.value = true
        viewModel.setWindowVisible(true)
        #expect(viewModel.selectedTab == .history)
    }

    @Test("reopening keeps an explicit tab pick")
    func reopenKeepsExplicitTab() {
        let readiness = ReadinessFlag()
        readiness.value = true
        let viewModel = makeViewModel(isReady: { readiness.value })
        viewModel.selectedTab = .history
        viewModel.noteManualSelection()
        viewModel.setWindowVisible(false)
        viewModel.setWindowVisible(true)
        #expect(viewModel.selectedTab == .history)
    }

    @Test("refreshStartTab resolves the readiness inputs before applying the rule")
    func refreshStartTabResolvesInputs() {
        let readiness = ReadinessFlag()
        var refreshes = 0
        let viewModel = MainWindowViewModel(
            permissions: permissions,
            isReady: { readiness.value },
            refreshReadiness: { refreshes += 1 },
            clock: clock
        )
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        viewModel.refreshStartTab()
        #expect(permissions.calls.contains(.recheck))
        #expect(refreshes > 0)
        #expect(viewModel.selectedTab == .settings)
    }

    @Test("onboarding finishing resolves the readiness inputs")
    func onboardingFinishResolvesInputs() {
        var refreshes = 0
        permissions.microphone = .notDetermined
        let viewModel = MainWindowViewModel(
            permissions: permissions,
            isReady: { true },
            refreshReadiness: { refreshes += 1 },
            clock: clock
        )
        viewModel.onboardingDidFinish()
        #expect(permissions.calls.contains(.recheck))
        #expect(refreshes > 0)
        #expect(viewModel.selectedTab == .overview)
    }

    @Test("onboarding finishing applies the start-tab rule")
    func onboardingFinishAppliesStartTab() {
        permissions.microphone = .notDetermined
        let viewModel = makeViewModel(isReady: { true })
        #expect(viewModel.showsOnboarding)
        viewModel.onboardingDidFinish()
        #expect(viewModel.selectedTab == .overview)
    }

    @Test("onboarding is shown at launch while a permission is missing")
    func needsOnboarding() {
        permissions.microphone = .granted
        permissions.accessibility = .notTrusted
        #expect(makeViewModel().showsOnboarding)
    }

    @Test("onboarding is shown at every launch while a permission is missing")
    func onboardingReturnsEveryLaunch() {
        // The gate is decided once at init from the launch-time
        // permission state (`docs/permissions.md` "Onboarding").
        permissions.microphone = .denied
        permissions.accessibility = .notTrusted
        #expect(makeViewModel().showsOnboarding)
        #expect(MainWindowViewModel(permissions: permissions).showsOnboarding)
    }

    @Test("onboarding is skipped when every permission is already granted")
    func onboardingAllGranted() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        #expect(makeViewModel().showsOnboarding == false)
    }

    @Test("granting every permission while onboarding shows does not dismiss it")
    func grantDoesNotDismiss() {
        permissions.microphone = .notDetermined
        let viewModel = makeViewModel()
        #expect(viewModel.showsOnboarding)
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        permissions.recheck()
        #expect(viewModel.showsOnboarding)
    }

    @Test("dismissing onboarding is session-only")
    func finishIsSessionOnly() {
        permissions.microphone = .notDetermined
        let viewModel = makeViewModel()
        #expect(viewModel.showsOnboarding)
        viewModel.onboardingDidFinish()
        #expect(viewModel.showsOnboarding == false)
        // A fresh launch (new view model, same missing permission)
        // shows onboarding again.
        #expect(makeViewModel().showsOnboarding)
    }

    @Test("the title follows the onboarding gate")
    func windowTitle() {
        permissions.microphone = .notDetermined
        let viewModel = makeViewModel()
        #expect(viewModel.windowTitle == "Set up Super Yap")
        viewModel.onboardingDidFinish()
        #expect(viewModel.windowTitle == "Super Yap")
    }

    @Test("activation re-reads both permissions while visible")
    func recheck() {
        let viewModel = makeViewModel()
        viewModel.setWindowVisible(true)
        viewModel.onWindowActivated()
        #expect(permissions.calls == [.recheck])
    }

    @Test("activation on a hidden window does no recheck")
    func recheckHidden() {
        makeViewModel().onWindowActivated()
        #expect(permissions.calls.isEmpty)
    }

    // MARK: - Permission polling

    @Test("polling re-checks every tick while a permission is missing")
    func pollingRechecks() async {
        permissions.microphone = .denied
        let viewModel = makeViewModel()
        viewModel.setWindowVisible(true)
        await clock.waitForSleepers()
        #expect(permissions.calls.contains(.recheck))
        clock.advance(by: .seconds(1))
        await clock.waitForSleepers()
        clock.advance(by: .seconds(1))
        await clock.waitForSleepers()
        #expect(permissions.calls.filter { $0 == .recheck }.count >= 3)
        viewModel.setWindowVisible(false)
    }

    @Test("polling stops itself once both permissions are granted")
    func pollingSelfTerminates() async {
        permissions.microphone = .notDetermined
        let viewModel = makeViewModel()
        viewModel.setWindowVisible(true)
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        // The loop exits on the next iteration — yield for the hop.
        for _ in 0 ..< 2000 where clock.pendingSleeperCount != 0 {
            await Task.yield()
        }
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test("hiding the window cancels the loop")
    func stopPolling() async {
        permissions.microphone = .denied
        // Ready so the readiness observation stays out of this check.
        let viewModel = makeViewModel(isReady: { true })
        viewModel.setWindowVisible(true)
        await clock.waitForSleepers()
        viewModel.setWindowVisible(false)
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test("a closed window never starts the poll")
    func closedWindowNoPoll() {
        permissions.microphone = .denied
        let viewModel = makeViewModel()
        // Hidden: showing was never requested.
        viewModel.startPermissionPolling()
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test("an unrelated manual tab is out of the poll's scope")
    func manualTabOutOfScope() async {
        permissions.microphone = .denied
        let viewModel = makeViewModel()
        // Onboarding finished; the user picked a non-Settings tab.
        viewModel.onboardingDidFinish()
        viewModel.selectedTab = .history
        viewModel.noteManualSelection()
        viewModel.setWindowVisible(true)
        for _ in 0 ..< 200 {
            await Task.yield()
        }
        #expect(clock.pendingSleeperCount == 0)
    }

}
