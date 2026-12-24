//
//  RollingTranscriptTests.swift
//  Engine Parakeet module tests.
//

@testable import SuperYap
import Testing

/// `RollingTranscript` tests — synthetic word lists only, no model.
///
/// Every hypothesis is a `[RollingTranscript.Word]` plus the window it
/// was decoded from; times are absolute 16 kHz sample indices. The
/// constants under test: `firstDecode` 16_000 (1 s), `step` 8_000
/// (0.5 s), `maxWindow` 224_000 (14 s), `leftContext` 64_000 (4 s),
/// `tailMargin` 16_000 (1 s), `tolerance` 2_560 (0.16 s).
struct RollingTranscriptTests {

    private typealias Word = RollingTranscript.Word
    private typealias Window = RollingTranscript.Window

    private func word(_ text: String, _ start: Int, _ end: Int) -> Word {
        Word(text: text, start: start, end: end)
    }

    @Test("a word commits only after three consecutive agreeing hypotheses and outside the tail margin")
    func aWordCommitsAfterThreeAgreeingHypothesesOutsideTheTailMargin() {
        var transcript = RollingTranscript()
        let words = [word("hello", 0, 8000)]

        // Inside the tail margin (8_000 > 20_000 - 16_000), agreement
        // cannot commit even once three hypotheses agree.
        for _ in 0 ..< 3 {
            transcript.apply(words, window: Window(start: 0, end: 20000))
        }
        #expect(transcript.committed == "")
        #expect(transcript.interim == "hello")

        // Outside the margin (8_000 <= 24_000 - 16_000) the same
        // three-hypothesis agreement commits.
        transcript.apply(words, window: Window(start: 0, end: 24000))
        #expect(transcript.committed == "hello")
        #expect(transcript.interim == "")
        #expect(transcript.committedEnd == 8000)
    }

    @Test("a word inside the tail margin stays interim even when all hypotheses agree")
    func aWordInsideTheTailMarginStaysInterim() {
        var transcript = RollingTranscript()
        let words = [
            word("early", 0, 4000),
            word("edge", 16000, 20000)
        ]
        let window = Window(start: 0, end: 24000)

        for _ in 0 ..< 4 {
            transcript.apply(words, window: window)
        }

        // "early" ends before the margin (4_000 <= 8_000) and
        // commits; "edge" does not (20_000 > 8_000) and stays gray.
        #expect(transcript.committed == "early")
        #expect(transcript.interim == "edge")
        #expect(transcript.committedEnd == 10000)
    }

    @Test("re-punctuated and re-cased committed words never un-commit, duplicate, or reappear in interim")
    func repunctuatedCommittedWordsNeverRevert() {
        var transcript = RollingTranscript()
        let early = Window(start: 0, end: 32000)
        let hypothesis = [
            word("okay", 0, 6000),
            word("so", 8000, 12000)
        ]
        for _ in 0 ..< 3 {
            transcript.apply(hypothesis, window: early)
        }
        #expect(transcript.committed == "okay so")

        // The next decode revises the committed words ("Okay," with
        // punctuation and a capital) and extends the take.
        let revised = [
            word("Okay,", 0, 6000),
            word("so", 8000, 12000),
            word("the", 16000, 20000),
            word("text", 22000, 28000)
        ]
        let later = Window(start: 0, end: 48000)
        for _ in 0 ..< 3 {
            transcript.apply(revised, window: later)
        }

        // The revised words sit at or before committedEnd and are
        // filtered by time — committed only grows forward.
        #expect(transcript.committed == "okay so the text")
        #expect(transcript.interim == "")
    }

    @Test("committed only grows across a sequence of revising hypotheses")
    func committedOnlyGrowsAcrossRevisingHypotheses() {
        var transcript = RollingTranscript()
        let window = Window(start: 0, end: 64000)
        let hypotheses: [[Word]] = [
            [
                word("the", 0, 4000), word("quick", 8000, 12000),
                word("brown", 16000, 20000)
            ],
            [
                word("The", 0, 4000), word("quick,", 8000, 12100),
                word("brown", 16000, 20000), word("fox", 24000, 28000)
            ],
            [
                word("the", 0, 4000), word("quick", 8100, 12000),
                word("brown", 16000, 19900), word("foxes", 24000, 29000)
            ],
            [
                word("the", 100, 4000), word("quick", 8000, 12000),
                word("brown", 16000, 20000), word("fox", 24000, 28000),
                word("jumps", 32000, 36000)
            ],
            [
                word("the", 0, 4000), word("quick", 8000, 12000),
                word("brown,", 16000, 20000), word("fox", 24000, 28000),
                word("jumps", 32000, 36000), word("over", 40000, 44000)
            ],
            [
                word("the", 0, 4000), word("quick", 8000, 12000),
                word("brown", 16000, 20000), word("fox", 24000, 28000),
                word("jumped", 32000, 36500)
            ]
        ]

        var last = ""
        for hypothesis in hypotheses {
            transcript.apply(hypothesis, window: window)
            #expect(transcript.committed.hasPrefix(last))
            last = transcript.committed
        }
        #expect(transcript.committed == "the quick brown fox")
    }

    @Test("an empty hypothesis keeps committed and clears interim")
    func anEmptyHypothesisKeepsCommittedAndClearsInterim() {
        var transcript = RollingTranscript()
        let words = [
            word("hello", 0, 8000),
            word("tail", 20000, 36000)
        ]
        let window = Window(start: 0, end: 48000)
        for _ in 0 ..< 3 {
            transcript.apply(words, window: window)
        }
        #expect(transcript.committed == "hello")
        #expect(transcript.interim == "tail")

        transcript.apply([], window: window)

        #expect(transcript.committed == "hello")
        #expect(transcript.interim == "")
    }

    @Test("repeated identical hypotheses over continued silence commit the whole tail")
    func repeatedHypothesesOverSilenceCommitTheWholeTail() {
        var transcript = RollingTranscript()
        let words = [
            word("one", 0, 4000),
            word("two", 8000, 12000),
            word("three", 16000, 22000)
        ]

        // Window end 24_000: only "one" ends outside the 1 s margin.
        for _ in 0 ..< 3 {
            transcript.apply(words, window: Window(start: 0, end: 24000))
        }
        #expect(transcript.committed == "one")
        #expect(transcript.interim == "two three")

        // Silence keeps arriving; at end 32_000 "two" is outside the
        // margin and both priors already agree on it.
        for _ in 0 ..< 2 {
            transcript.apply(words, window: Window(start: 0, end: 32000))
        }
        #expect(transcript.committed == "one two")
        #expect(transcript.interim == "three")

        // At end 40_000 the tail word commits too.
        transcript.apply(words, window: Window(start: 0, end: 40000))
        #expect(transcript.committed == "one two three")
        #expect(transcript.interim == "")
    }

    @Test("a long take force-commits words leaving the window and keeps earlier committed text")
    func aLongTakeForceCommitsWordsLeavingTheWindow() {
        var transcript = RollingTranscript()
        let words = [
            word("a", 0, 4000),
            word("b", 8000, 12000)
        ]
        for _ in 0 ..< 3 {
            transcript.apply(words, window: Window(start: 0, end: 24000))
        }
        #expect(transcript.committed == "a")
        #expect(transcript.interim == "b")

        // The take reaches 300_000 samples — the window start would
        // slide to 76_000, abandoning "b", so it force-commits first.
        let window = transcript.nextWindow(end: 300_000)

        #expect(transcript.committed == "a b")
        #expect(transcript.interim == "")
        // start = max(0, committedEnd - leftContext, end - maxWindow)
        //       = max(0, -52_000, 76_000).
        #expect(window == Window(start: 76000, end: 300_000))
    }

    @Test("a boundary duplicate straddling committedEnd is dropped")
    func aBoundaryDuplicateIsDropped() {
        var transcript = RollingTranscript()
        let window = Window(start: 0, end: 24000)
        for _ in 0 ..< 3 {
            transcript.apply([word("hello", 0, 8000)], window: window)
        }
        #expect(transcript.committedEnd == 8000)

        // The next decode re-emits "hello" shifted past committedEnd
        // (midpoint 9_250 > 8_000 keeps it relevant, start 8_500 sits
        // inside the 2_560 tolerance) — it must not echo in interim.
        transcript.apply(
            [word("hello", 8500, 10000), word("world", 12000, 16000)],
            window: window
        )

        #expect(transcript.committed == "hello")
        #expect(transcript.interim == "world")
    }

    @Test("nextWindow returns nil before one second and between half-second steps")
    func nextWindowGatesOnFirstDecodeAndCadence() {
        var transcript = RollingTranscript()

        #expect(transcript.nextWindow(end: 15999) == nil)
        #expect(transcript.nextWindow(end: 16000) == Window(start: 0, end: 16000))
        #expect(transcript.nextWindow(end: 23999) == nil)
        #expect(transcript.nextWindow(end: 24000) == Window(start: 0, end: 24000))
    }

}
