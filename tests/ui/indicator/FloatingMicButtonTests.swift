//
//  FloatingMicButtonTests.swift
//  Indicator module tests.
//

import AppKit
@testable import SuperYap
import Testing

/// `FloatingMicButton` — the enable gate reads the shared setting,
/// Hidden placement wins, and the unfold/fold handoff clamps the seed
/// diameter to the ring/circle endpoints (`docs/ui.md` "Floating Mic
/// Button").
@MainActor
struct FloatingMicButtonTests {

    private func makeMic(
        state: DictationState = .idle,
        placement: IndicatorPlacement = .top,
        enabled: Bool = false
    ) -> FloatingMicButton {
        let dictation = FakeDictation()
        dictation.state = state
        let settings = FakeSettings()
        settings.showsFloatingMicButton = enabled
        settings.indicatorPlacement = placement
        return FloatingMicButton(
            dictation: dictation,
            settings: settings,
            reduceMotion: FakeReduceMotion(shouldReduceMotion: false),
            fallback: { false },
            onStart: {}
        )
    }

    @Test("the launcher is off by default and follows the shared setting")
    func enableFollowsSetting() {
        #expect(makeMic(enabled: false).isEnabled == false)
        #expect(makeMic(enabled: true).isEnabled)
    }

    @Test("nothing ordered in means no anchor screen")
    func hiddenLauncherHasNoAnchor() {
        #expect(makeMic(enabled: true).anchorScreen == nil)
    }

    @Test("a resting handoff seeds the fold at the ring diameter")
    func restingSeedIsRingSized() {
        let mic = makeMic(enabled: true)
        #expect(mic.pillHasControl == false)
        let seed = mic.beginPillHandoff()
        #expect(mic.pillHasControl)
        #expect(seed == 9)
    }

    @Test("the fold completion hands the center back")
    func foldCompletesHandoff() {
        let mic = makeMic(enabled: true)
        _ = mic.beginPillHandoff()
        mic.completePillHandoff()
        #expect(mic.pillHasControl == false)
    }

    @Test("the morph anchor is the band's exact middle so both halves travel equally")
    func morphCenterIsBandMiddle() {
        let dictation = FakeDictation()
        dictation.state = .listening
        let settings = FakeSettings()
        settings.indicatorPlacement = .bottom
        let viewModel = IndicatorViewModel(
            dictation: dictation,
            settings: settings,
            reduceMotion: FakeReduceMotion(shouldReduceMotion: false),
            announcer: FakeAnnouncer()
        )
        let panel = IndicatorPanel(viewModel: viewModel) {}
        panel.applyState()
        #expect(panel.micMorphCenter.x == panel.band.frame.midX)
    }

}
