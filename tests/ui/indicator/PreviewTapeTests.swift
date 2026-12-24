//
//  PreviewTapeTests.swift
//  Indicator module tests.
//

import AppKit
@testable import SuperYap
import Testing

/// `PreviewTape` — the quiet line that fills the live-words zone before
/// speech and returns after a long pause (`docs/ui.md` live preview).
@Suite("Preview tape")
struct PreviewTapeTests {

    private let speed = PreviewTape.speed

    @Test("a fresh session starts with the zone full of line")
    func startsFull() {
        let tape = PreviewTape(now: 10, fill: 180)
        #expect(tape.openGap == PreviewTape.Gap(offset: 0, width: 180, travel: 180))
        #expect(tape.gaps.isEmpty)
    }

    @Test("the opening line keeps moving until the first word lands")
    func openingLineMoves() {
        var tape = PreviewTape(now: 10, fill: 180)
        tape.update(text: "", now: 11)
        #expect(tape.openGap?.width == 180 + speed)
        #expect(tape.openGap?.travel == 180 + speed)
    }

    @Test("a long quiet caps the drawn width but the line keeps travelling")
    func longQuietKeepsTravelling() {
        var tape = PreviewTape(now: 0, fill: 100)
        let farPast = Double(PreviewTape.maxGapWidth / speed) + 60
        tape.update(text: "", now: farPast)
        #expect(tape.openGap?.width == PreviewTape.maxGapWidth)
        let before = tape.openGap?.travel ?? 0
        tape.update(text: "", now: farPast + 1)
        #expect(tape.openGap?.width == PreviewTape.maxGapWidth)
        #expect(abs((tape.openGap?.travel ?? 0) - (before + speed)) < 0.001)
    }

    @Test("a word after a long quiet freezes the capped stretch with its travel")
    func longQuietCloses() {
        var tape = PreviewTape(now: 0, fill: 100)
        let farPast = Double(PreviewTape.maxGapWidth / speed) + 60
        tape.update(text: "", now: farPast)
        tape.update(text: "Finally", now: farPast)
        #expect(tape.openGap == nil)
        #expect(tape.gaps.last?.width == PreviewTape.maxGapWidth)
        #expect((tape.gaps.last?.travel ?? 0) > PreviewTape.maxGapWidth)
    }

    @Test("the dot phase follows the travel, so a capped stretch still carries its dots")
    func dotPhase() {
        let pitch: CGFloat = 4
        // Uncapped: the dots sit exactly where a left-anchored strip would put them.
        let open = PreviewTape.Gap(offset: 0, width: 100, travel: 100)
        #expect(open.dotPhase(innerWidth: 92, inset: 4, pitch: pitch) == 0)
        // Capped: every extra point of travel shifts the dots left by one point.
        let capped = PreviewTape.Gap(offset: 0, width: 600, travel: 601.5)
        #expect(abs(capped.dotPhase(innerWidth: 592, inset: 4, pitch: pitch) - 2.5) < 0.001)
        let further = PreviewTape.Gap(offset: 0, width: 600, travel: 603)
        #expect(abs(further.dotPhase(innerWidth: 592, inset: 4, pitch: pitch) - 1) < 0.001)
    }

    @MainActor
    @Test("staged text and its opening gap change on the same display frame")
    func frameHandoff() {
        let view = PreviewTapeView()
        view.reset(now: 10, fill: 180)
        view.setText(NSAttributedString(string: "First words"))
        #expect(view.tape.openGap != nil)
        #expect(view.tape.gaps.isEmpty)
        #expect(view.accessibilityValue() as? String == "")
        view.advance(now: 10.5)
        #expect(view.tape.openGap == nil)
        #expect(view.tape.gaps.count == 1)
        #expect(view.accessibilityValue() as? String == "First words")
    }

    @Test("the first word freezes the line at its own time, not the last frame's")
    func closeFreezesAtWordTime() {
        var tape = PreviewTape(now: 10, fill: 180)
        tape.update(text: "", now: 10.3)
        tape.update(text: "First words", now: 10.5)
        #expect(tape.openGap == nil)
        #expect(abs((tape.gaps.last?.travel ?? 0) - (180 + speed * 0.5)) < 0.001)
    }

    @Test("the first words close the opening line to the left of the text")
    func firstWordsClose() {
        var tape = PreviewTape(now: 10, fill: 180)
        tape.update(text: "Meeting notes", now: 10.5)
        #expect(tape.openGap == nil)
        #expect(tape.gaps.count == 1)
        #expect(tape.gaps.first?.offset == 0)
    }

    @Test("no line returns before three seconds without a new word")
    func quietBelowThreshold() {
        var tape = PreviewTape(now: 0, fill: 100)
        tape.update(text: "Ship it", now: 1)
        tape.update(text: "Ship it", now: 3.9)
        #expect(tape.openGap == nil)
    }

    @Test("after three quiet seconds the line grows from the end of the text at tail speed")
    func quietLineGrows() {
        var tape = PreviewTape(now: 0, fill: 100)
        tape.update(text: "Ship it", now: 1)
        tape.update(text: "Ship it", now: 5)
        #expect(tape.openGap?.offset == "Ship it".utf16.count)
        #expect(abs((tape.openGap?.width ?? 0) - speed) < 0.001)
    }

    @Test("a revision without new words keeps the line growing")
    func revisionKeepsLine() {
        var tape = PreviewTape(now: 0, fill: 100)
        tape.update(text: "ship it", now: 1)
        tape.update(text: "ship it", now: 4.5)
        tape.update(text: "Ship it.", now: 5)
        #expect(tape.openGap != nil)
    }

    @Test("a revision that drops a word and restores it does not freeze the line")
    func dropRestoreKeepsLine() {
        var tape = PreviewTape(now: 0, fill: 100)
        tape.update(text: "ship the new pill", now: 1)
        tape.update(text: "ship the new pill", now: 4.5)
        tape.update(text: "ship the pill", now: 4.6)
        tape.update(text: "ship the new pill", now: 4.7)
        #expect(tape.openGap != nil)
        // Only the session's opening line has closed.
        #expect(tape.gaps.count == 1)
    }

    @Test("the next word freezes the line between the two phrases")
    func nextWordFreezes() {
        var tape = PreviewTape(now: 0, fill: 100)
        tape.update(text: "Ship it", now: 1)
        tape.update(text: "Ship it", now: 6)
        tape.update(text: "Ship it then", now: 6)
        #expect(tape.openGap == nil)
        #expect(tape.gaps.last?.offset == "Ship it".utf16.count)
        #expect(abs((tape.gaps.last?.width ?? 0) - 2 * speed) < 0.001)
        tape.update(text: "Ship it then", now: 7)
        #expect(abs((tape.gaps.last?.width ?? 0) - 2 * speed) < 0.001)
    }

    @Test("a shortened transcript pulls gap offsets back inside the text")
    func offsetsClamp() {
        var tape = PreviewTape(now: 0, fill: 100)
        tape.update(text: "Ship it now", now: 1)
        tape.update(text: "Ship it now", now: 5)
        tape.update(text: "Ship", now: 5.1)
        #expect(tape.openGap?.offset == 4)
    }

    @Test("a gap offset inside a word moves back to the word's start")
    func wordBoundary() {
        #expect(PreviewTape.wordBoundary(in: "Ship the pill", at: 7) == 5)
        #expect(PreviewTape.wordBoundary(in: "Ship the pill", at: 5) == 5)
        #expect(PreviewTape.wordBoundary(in: "Ship the pill", at: 13) == 13)
        #expect(PreviewTape.wordBoundary(in: "Ship", at: 0) == 0)
        // At a word's end (the gap after a phrase) the offset stays.
        #expect(PreviewTape.wordBoundary(in: "pill design. Meeting", at: 12) == 12)
    }

    @Test("old closed gaps are dropped past the cap")
    func gapCap() {
        var tape = PreviewTape(now: 0, fill: 100)
        var text = ""
        var now = 0.0
        for index in 0 ..< PreviewTape.maxGaps + 4 {
            text += " word\(index)"
            now += 1
            tape.update(text: text, now: now)
            // A quiet frame past the threshold opens the next gap.
            now += 3.5
            tape.update(text: text, now: now)
        }
        #expect(tape.gaps.count == PreviewTape.maxGaps)
    }

}
