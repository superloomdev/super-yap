//
//  IndicatorViewModelTests.swift
//  Indicator module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `IndicatorViewModel` over `FakeDictation` / `FakeSettings` /
/// `FakeHotkey` / `FakeReduceMotion` — the whole `docs/ui.md` indicator
/// contract as pure state → layout/label/visibility decisions.
@MainActor
@Suite("Indicator view model")
struct IndicatorViewModelTests {

    private struct Rig {

        let viewModel: IndicatorViewModel
        let dictation: FakeDictation
        let settings: FakeSettings
        let reduceMotion: FakeReduceMotion
        let announcer: FakeAnnouncer

    }

    private func makeRig(
        state: DictationState = .idle,
        placement: IndicatorPlacement = .bottom,
        style: IndicatorStyle = .liveWords,
        elapsed: Duration = .zero,
        shouldReduceMotion: Bool = false
    ) -> Rig {
        let dictation = FakeDictation()
        dictation.state = state
        dictation.elapsed = elapsed
        let settings = FakeSettings()
        settings.indicatorPlacement = placement
        settings.indicatorStyle = style
        let reduceMotion = FakeReduceMotion(shouldReduceMotion: shouldReduceMotion)
        let announcer = FakeAnnouncer()
        let viewModel = IndicatorViewModel(
            dictation: dictation,
            settings: settings,
            reduceMotion: reduceMotion,
            announcer: announcer
        )
        return Rig(
            viewModel: viewModel,
            dictation: dictation,
            settings: settings,
            reduceMotion: reduceMotion,
            announcer: announcer
        )
    }

    // MARK: - visibility & placement

    @Test("idle hides the indicator entirely")
    func idleIsInvisible() {
        #expect(makeRig(state: .idle).viewModel.isVisible == false)
    }

    @Test("every non-idle state shows the indicator")
    func nonIdleIsVisible() {
        let states: [DictationState] = [
            .starting, .listening, .working, .pasted(wordCount: 2),
            .copied, .tooShort, .error(message: "x"), .noPermission
        ]
        for state in states {
            #expect(makeRig(state: state).viewModel.isVisible, "\(state)")
        }
    }

    @Test("hidden placement suppresses the indicator even while listening")
    func hiddenPlacementInvisible() {
        let rig = makeRig(state: .listening, placement: .hidden)
        #expect(rig.viewModel.isVisible == false)
    }

    @Test("top placement anchors to the top edge, bottom to the bottom")
    func anchoring() {
        #expect(makeRig(placement: .top).viewModel.anchoredToTop)
        #expect(makeRig(placement: .bottom).viewModel.anchoredToTop == false)
        #expect(makeRig(placement: .hidden).viewModel.anchoredToTop == false)
    }

    // MARK: - content mapping

    @Test("starting renders the listening strip immediately")
    func startingIsListening() {
        #expect(makeRig(state: .starting).viewModel.content == .listening)
    }

    @Test("listening renders the recording row")
    func listeningContent() {
        #expect(makeRig(state: .listening).viewModel.content == .listening)
    }

    @Test("working renders the transcribing state")
    func workingContent() {
        #expect(makeRig(state: .working).viewModel.content == .working)
    }

    @Test("pasted renders a green check with a plural word count")
    func pastedPlural() {
        let content = makeRig(state: .pasted(wordCount: 3)).viewModel.content
        #expect(content == .result(icon: .checkmark, text: "Pasted · 3 words", style: .green))
    }

    @Test("pasted singularizes a one-word transcript")
    func pastedSingular() {
        let content = makeRig(state: .pasted(wordCount: 1)).viewModel.content
        #expect(content == .result(icon: .checkmark, text: "Pasted · 1 word", style: .green))
    }

    @Test("copied explains the manual paste with a green check")
    func copiedContent() {
        let content = makeRig(state: .copied).viewModel.content
        #expect(content == .result(icon: .checkmark, text: "Copied · press ⌘V", style: .green))
    }

    @Test("too short nudges a longer take in amber with a red mark")
    func tooShortContent() {
        let content = makeRig(state: .tooShort).viewModel.content
        #expect(content == .result(icon: .xmark, text: "Too short", style: .amber))
    }

    @Test("an error passes its message through in amber with a red mark")
    func errorContent() {
        let content = makeRig(state: .error(message: "Transcription failed.")).viewModel.content
        #expect(content == .result(icon: .xmark, text: "Transcription failed", style: .amber))
    }

    @Test("no permission renders the amber notice with a settings button")
    func noPermissionContent() {
        let rig = makeRig(state: .noPermission)
        #expect(rig.viewModel.content == .noPermission)
        #expect(rig.viewModel.showsSettingsButton)
        #expect(rig.viewModel.height == 34)
    }

    @Test("the settings button is exclusive to no permission")
    func settingsButtonExclusive() {
        #expect(makeRig(state: .copied).viewModel.showsSettingsButton == false)
        #expect(makeRig(state: .error(message: "x")).viewModel.showsSettingsButton == false)
    }

    // MARK: - geometry & animation

    @Test("every style uses the fixed 280 dock so the pill never resizes")
    func fixedWidth() {
        let states: [DictationState] = [
            .starting, .listening, .working, .pasted(wordCount: 3),
            .copied, .tooShort, .error(message: "x"), .noPermission
        ]
        for style in [IndicatorStyle.waveform, .particles, .liveWords] {
            for state in states {
                #expect(makeRig(state: state, style: style).viewModel.width == 280, "\(style) \(state)")
            }
        }
    }

    @Test("Live words uses the 280 dock in every state")
    func liveWordsWidth() {
        let states: [DictationState] = [.starting, .listening, .working, .error(message: "x")]
        for state in states {
            #expect(makeRig(state: state).viewModel.width == 280, "\(state)")
        }
    }

    @Test("every state but no permission is a 34 pt capsule")
    func standardHeight() {
        #expect(makeRig(state: .listening).viewModel.height == 34)
        #expect(makeRig(state: .error(message: "x")).viewModel.height == 34)
    }

    @Test("reduced motion snaps instead of springing")
    func reducedMotionDisablesSpring() {
        #expect(makeRig(shouldReduceMotion: true).viewModel.usesSpring == false)
        #expect(makeRig(shouldReduceMotion: false).viewModel.usesSpring)
    }

    // MARK: - timer & hint text

    @Test("the timer formats elapsed time as m:ss")
    func timerFormatting() {
        #expect(makeRig(state: .listening, elapsed: .zero).viewModel.timerText == "0:00")
        #expect(makeRig(state: .listening, elapsed: .seconds(7)).viewModel.timerText == "0:07")
        #expect(makeRig(state: .listening, elapsed: .seconds(65)).viewModel.timerText == "1:05")
    }

    @Test("the formatter is exact, including past one hour")
    func formatExact() {
        #expect(IndicatorViewModel.format(elapsed: .seconds(3599)) == "59:59")
        #expect(IndicatorViewModel.format(elapsed: .seconds(3660)) == "61:00")
        #expect(IndicatorViewModel.format(elapsed: .milliseconds(999)) == "0:00")
    }

    @Test("the style reports the persisted Style setting")
    func styleFromSettings() {
        let rig = makeRig(state: .listening)
        #expect(rig.viewModel.style == .liveWords)
        rig.settings.indicatorStyle = .particles
        #expect(rig.viewModel.style == .particles)
    }

    @Test("the live preview needs Live words and listening")
    func livePreviewGates() {
        let rig = makeRig(state: .listening)
        rig.settings.indicatorStyle = .liveWords
        // The zone is live from the start — empty until the stream
        // lands, never a waveform gap.
        #expect(rig.viewModel.showsLiveWords)
        #expect(rig.viewModel.width == 280)
        rig.settings.indicatorStyle = .waveform
        #expect(rig.viewModel.showsLiveWords == false)
        #expect(rig.viewModel.width == 280)
    }

    // MARK: - verbs & hover

    @Test("hover controls appear only while hovered and listening")
    func hoverControls() {
        let rig = makeRig(state: .listening)
        #expect(rig.viewModel.showsHoverControls == false)
        rig.viewModel.hovered = true
        #expect(rig.viewModel.showsHoverControls)
    }

    @Test("hover controls never appear outside listening")
    func hoverControlsListeningOnly() {
        let rig = makeRig(state: .working)
        rig.viewModel.hovered = true
        #expect(rig.viewModel.showsHoverControls == false)
    }

    @Test("stop, cancel, and dismiss forward to the coordinator verbs")
    func verbsForward() {
        let rig = makeRig(state: .listening)
        rig.viewModel.stop()
        rig.viewModel.cancel()
        rig.viewModel.dismiss()
        #expect(rig.dictation.calls == [.requestStop, .requestCancel, .dismiss])
    }

    @Test("pill messages never end with a period")
    func errorStripsPeriod() {
        let rig = makeRig(state: .error(message: "Transcription failed."))
        if case let .result(_, text, _) = rig.viewModel.content {
            #expect(text == "Transcription failed")
        } else {
            Issue.record("expected a result")
        }
    }

    // MARK: - VoiceOver announcements

    @Test("each result state announces its label once")
    func resultStatesAnnounce() {
        let rig = makeRig(state: .pasted(wordCount: 3))
        rig.viewModel.announceContentIfNeeded()
        rig.viewModel.announceContentIfNeeded()
        #expect(rig.announcer.texts == ["Pasted · 3 words"])
    }

    @Test("copied, tooShort, error, and noPermission announce their labels")
    func noticeStatesAnnounce() {
        for (state, expected) in [
            (DictationState.copied, "Copied · press ⌘V"),
            (DictationState.tooShort, "Too short"),
            (DictationState.error(message: "Transcription failed"), "Transcription failed"),
            (DictationState.noPermission, "Copied · press ⌘V. Open Settings")
        ] {
            let rig = makeRig(state: state)
            rig.viewModel.announceContentIfNeeded()
            #expect(rig.announcer.texts == [expected])
        }
    }

    @Test("listening and working announce nothing")
    func liveStatesSilent() {
        for state in [DictationState.listening, .working] {
            let rig = makeRig(state: state)
            rig.viewModel.announceContentIfNeeded()
            #expect(rig.announcer.texts == [])
        }
    }

    @Test("transcript text never appears in announcements")
    func transcriptNeverAnnounced() {
        let rig = makeRig(state: .pasted(wordCount: 2))
        rig.dictation.previewCommitted = "private words spoken"
        rig.dictation.previewInterim = "still forming"
        rig.viewModel.announceContentIfNeeded()
        for text in rig.announcer.texts {
            #expect(text.contains("private words") == false)
            #expect(text.contains("still forming") == false)
        }
    }

}
