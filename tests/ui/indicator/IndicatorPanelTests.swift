//
//  IndicatorPanelTests.swift
//  Indicator module tests.
//

import AppKit
@testable import SuperYap
import Testing

/// `IndicatorPanel` hover geometry — the pill never resizes on hover,
/// the bare zone glyphs fade in place while the timer stays, and
/// outside listening the buttons stay hidden (`docs/ui-motion.md`
/// "hover never resizes").
@MainActor
@Suite("Indicator panel hover")
struct IndicatorPanelTests {

    private func makePanel(
        state: DictationState,
        style: IndicatorStyle = .waveform,
        reduceMotion: Bool = false
    ) -> (viewModel: IndicatorViewModel, panel: IndicatorPanel) {
        let dictation = FakeDictation()
        dictation.state = state
        let settings = FakeSettings()
        settings.indicatorPlacement = .bottom
        settings.indicatorStyle = style
        let viewModel = IndicatorViewModel(
            dictation: dictation,
            settings: settings,
            reduceMotion: FakeReduceMotion(shouldReduceMotion: reduceMotion),
            announcer: FakeAnnouncer()
        )
        let panel = IndicatorPanel(viewModel: viewModel) {}
        return (viewModel, panel)
    }

    @Test("hovering in listening shows the zone buttons while the timer stays visible without resizing the pill")
    func hoverKeepsFrame() {
        let (viewModel, panel) = makePanel(state: .listening)
        panel.applyState()
        let before = panel.frame
        viewModel.hovered = true
        panel.applyHover()
        #expect(panel.frame == before)
        #expect(panel.stopButton.isEnabled)
        #expect(panel.cancelButton.isEnabled)
        #expect(panel.waveformView.hoverTarget == 1)
        #expect(panel.timerLabel.alphaValue == 1)
    }

    @Test("hovering outside listening keeps the buttons hidden")
    func hoverOutsideListening() {
        let (viewModel, panel) = makePanel(state: .working)
        panel.applyState()
        viewModel.hovered = true
        panel.applyHover()
        #expect(panel.stopButton.isHidden)
        #expect(panel.cancelButton.isHidden)
    }

    @Test("every sample reaches the waveform exactly once past the ring cap")
    func cappedRingConsumesAll() {
        var last: Double?
        var ring: [LevelSample] = []
        var delivered: [LevelSample] = []
        // 40 batches × 9 samples — 360 samples over a 200-sample ring.
        for batch in 0 ..< 40 {
            let chunk = (0 ..< 9).map {
                LevelSample(time: Double(batch * 9 + $0) * 0.01, level: 0.5)
            }
            ring.append(contentsOf: chunk)
            if ring.count > 200 {
                ring.removeFirst(ring.count - 200)
            }
            delivered.append(contentsOf: IndicatorPanel.freshSamples(ring, after: last))
            last = chunk.last?.time
        }
        #expect(delivered.count == 360)
        #expect(delivered.map(\.time) ==
            (0 ..< 360).map { Double($0) * 0.01 })
    }

    /// A frame time one second after the session opened, sitting 50 ms
    /// past a reduced-motion step boundary.
    private var frameTime: Double {
        let step = DockLayout.reducedMotionStep
        return ((CACurrentMediaTime() + 1) / step).rounded(.down) * step + 0.05
    }

    @Test("with Live words the quiet line scrolls every frame")
    func quietLineScrolls() {
        let (_, panel) = makePanel(state: .listening, style: .liveWords)
        panel.applyState()
        let start = panel.previewTape.tape.openGap?.travel ?? 0
        let now = frameTime
        panel.previewFrame(now: now)
        let first = panel.previewTape.tape.openGap?.travel ?? 0
        panel.previewFrame(now: now + 0.01)
        #expect(first > start)
        #expect((panel.previewTape.tape.openGap?.travel ?? 0) > first)
    }

    @Test("under reduced motion the quiet line advances in quarter-second steps")
    func quietLineSteps() {
        let (_, panel) = makePanel(state: .listening, style: .liveWords, reduceMotion: true)
        panel.applyState()
        let now = frameTime
        panel.previewFrame(now: now)
        let stepped = panel.previewTape.tape.openGap?.travel ?? 0
        panel.previewFrame(now: now + 0.19)
        #expect(panel.previewTape.tape.openGap?.travel == stepped)
        panel.previewFrame(now: now + 0.2)
        #expect((panel.previewTape.tape.openGap?.travel ?? 0) > stepped)
    }

    @Test("the live preview puts one space between committed and in-flight words")
    func previewSpacing() {
        #expect(IndicatorPanel.previewText(committed: "ship the", interim: "pill").string == "ship the pill")
        #expect(IndicatorPanel.previewText(committed: "ship the ", interim: "pill").string == "ship the pill")
        #expect(IndicatorPanel.previewText(committed: "", interim: "pill").string == "pill")
        #expect(IndicatorPanel.previewText(committed: "ship", interim: "").string == "ship")
    }

}
