//
//  OnboardingViewModelTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `OnboardingViewModel` (+ `PracticeMicMeter`) behavior — step badges,
/// continue gating, footer flag semantics, verb routing. Fakes only.
@MainActor
struct OnboardingViewModelTests {

    private let permissions = FakePermissions()
    private let store = FakeModelStore()
    private let settings = FakeSettings()
    private let hotkey = FakeHotkey()
    private let capture = FakeAudioCapture()
    private let dismissal = CallLog()

    private func makeViewModel() -> OnboardingViewModel {
        OnboardingViewModel(
            permissions: permissions,
            store: store,
            settings: settings,
            hotkey: hotkey,
            language: FakeAppLanguage(),
            onDismiss: { [dismissal] in dismissal.append("dismissed") }
        )
    }

    // MARK: - Continue gating

    @Test("continue needs both permissions and a ready model")
    func canContinueGate() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        #expect(makeViewModel().canContinue)
        permissions.accessibility = .notTrusted
        #expect(makeViewModel().canContinue == false)
    }

    @Test("an unready model blocks continue even with grants")
    func canContinueBlockedByModel() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        #expect(makeViewModel().canContinue == false)
        store.statuses[ModelCatalog.parakeetV3.id] = .preparing
        #expect(makeViewModel().canContinue == false)
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        #expect(makeViewModel().canContinue)
    }

    @Test("a model transfer in flight blocks continue")
    func canContinueBlockedWhileDownloading() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.5)
        #expect(makeViewModel().canContinue == false)
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        #expect(makeViewModel().canContinue)
    }

    // MARK: - Step 1 · Model

    @Test("the model step shows the default model with its size")
    func modelDetail() {
        let viewModel = makeViewModel()
        #expect(viewModel.modelDescriptor == ModelCatalog.parakeetV3)
        #expect(viewModel.modelDetail == "Parakeet v3 · About 480 MB · runs on this Mac")
        #expect(viewModel.modelActionTitle == "Download")
        #expect(viewModel.modelInstalled == false)
        #expect(viewModel.modelProgress == nil)
    }

    @Test("the model step shows downloading progress and Cancel")
    func modelDownloading() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.42)
        let viewModel = makeViewModel()
        #expect(viewModel.modelDetail == "Downloading Parakeet v3 · 42%")
        #expect(viewModel.modelProgress == 0.42)
        #expect(viewModel.modelActionTitle == "Cancel")
    }

    @Test("the model step shows preparing with an indeterminate bar")
    func modelPreparing() {
        store.statuses[ModelCatalog.parakeetV3.id] = .preparing
        let viewModel = makeViewModel()
        #expect(viewModel.modelDetail == "Preparing Parakeet v3")
        #expect(viewModel.modelProgress == nil)
        #expect(viewModel.modelBusy)
        #expect(viewModel.modelActionTitle == "Cancel")
    }

    @Test("the model step shows installed once downloaded")
    func modelInstalled() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let viewModel = makeViewModel()
        #expect(viewModel.modelInstalled)
        #expect(viewModel.modelActionTitle == nil)
        #expect(viewModel.modelDetail == "Parakeet v3 · About 480 MB · runs on this Mac")
    }

    @Test("the model action starts the download on the store")
    func modelActionDownloads() async {
        await makeViewModel().modelAction()?.value
        #expect(store.calls.contains(.download("parakeet-v3")))
    }

    @Test("the model action cancels an in-flight download")
    func modelActionCancels() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.5)
        #expect(makeViewModel().modelAction() == nil)
        #expect(store.calls.contains(.cancel("parakeet-v3")))
    }

    // MARK: - Footer

    @Test("skip is session-only and persists no flag")
    func skipPersistsNothing() {
        let viewModel = makeViewModel()
        viewModel.skip()
        #expect(settings.hasCompletedOnboarding == false)
        #expect(settings.setCalls.isEmpty)
    }

    @Test("skip notifies the dismissal hook")
    func skipDismisses() {
        makeViewModel().skip()
        #expect(dismissal.entries == ["dismissed"])
    }

    @Test("continue records has-ever-finished and dismisses")
    func finishSetsFlag() {
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        makeViewModel().finish()
        #expect(settings.hasCompletedOnboarding)
        #expect(dismissal.entries == ["dismissed"])
    }

    // MARK: - Steps 2–3 · Permission rows

    @Test("microphone row requests access when undetermined")
    func micRequest() async {
        permissions.microphone = .notDetermined
        let viewModel = makeViewModel()
        #expect(viewModel.microphoneRow.state == .needed)
        #expect(viewModel.microphoneRow.actionTitle == "Allow…")
        await viewModel.permissionAction(.microphone).value
        #expect(permissions.calls == [.resolve(.microphone)])
    }

    @Test("microphone row resolves, then opens settings when denied")
    func micDenied() async {
        permissions.microphone = .denied
        permissions.requestResult = false
        let viewModel = makeViewModel()
        #expect(viewModel.microphoneRow.state == .denied)
        #expect(viewModel.microphoneRow.actionTitle == "Open System Settings")
        await viewModel.permissionAction(.microphone).value
        #expect(permissions.calls == [.resolve(.microphone), .openSystemSettings(.microphone)])
    }

    @Test("accessibility row resolves and opens its deep link")
    func axAction() async {
        let viewModel = makeViewModel()
        #expect(viewModel.accessibilityRow.state == .needed)
        #expect(viewModel.accessibilityRow.actionTitle == "Allow…")
        await viewModel.permissionAction(.accessibility).value
        #expect(permissions.calls == [.resolve(.accessibility), .openSystemSettings(.accessibility)])
    }

    @Test("accessibility row interpolates the hotkey and carries the hint")
    func axRowCopy() {
        hotkey.shortcutDescription = "⌥ Space"
        permissions.accessibility = .notTrusted
        let row = makeViewModel().accessibilityRow
        #expect(row.why == "So Super Yap can type at your cursor.")
        #expect(row.hint == PermissionRowModel.accessibilityRelaunchHint)
    }

    @Test("the granted row's settings link opens the matching pane")
    func grantedLink() {
        makeViewModel().openSettings(for: .microphone)
        #expect(permissions.calls == [.openSystemSettings(.microphone)])
    }

    @Test("the accessibility row's hint shows while untrusted and clears when trusted")
    func accessibilityHint() {
        permissions.accessibility = .notTrusted
        let viewModel = makeViewModel()
        #expect(viewModel.accessibilityRow.hint
            == PermissionRowModel.accessibilityRelaunchHint)
        permissions.accessibility = .trusted
        #expect(viewModel.accessibilityRow.hint == nil)
    }

    // MARK: - Mic meter

    @Test("the meter starts capture and folds fed levels")
    func meterFeeds() async {
        let meter = PracticeMicMeter(capture: capture)
        meter.start()
        #expect(capture.calls == [.start])
        #expect(meter.isCapturing)
        capture.feed([0.5, 0.5], rms: 0.5)
        // Poll, don't count yields — the consumer task's scheduling order
        // is not guaranteed under parallel-suite load (pitfall P7).
        for _ in 0 ..< 2000 where meter.level == 0 {
            await Task.yield()
        }
        #expect(meter.level > 0)
        meter.stop()
        #expect(capture.calls == [.start, .stop])
        #expect(meter.isCapturing == false)
        #expect(meter.level == 0)
    }

    @Test("the meter stays dark when capture cannot start")
    func meterStartFailure() {
        capture.startError = AudioCaptureError.noInputDevice
        let meter = PracticeMicMeter(capture: capture)
        meter.start()
        #expect(meter.isCapturing == false)
        meter.stop()
        #expect(capture.calls == [.start])
    }

}
