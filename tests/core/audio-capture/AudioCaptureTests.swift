//
//  AudioCaptureTests.swift
//  Audio capture module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `AudioCapturing` over `FakeAudioCapture` — chunk delivery and ordering,
/// RMS passthrough, `stop()`'s sample concatenation and stream finish.
/// The production service wraps `AVAudioEngine`, which tests must not
/// touch, so production coverage is conformance only.
struct AudioCaptureTests {

    @Test("fed samples arrive as chunks in order")
    func chunksInOrder() async {
        let capture = FakeAudioCapture()
        var iterator = capture.chunks.makeAsyncIterator()
        capture.feed([0.1, 0.2], rms: 0.15)
        capture.feed([0.3], rms: 0.3)
        #expect(await iterator.next() == AudioChunk(samples: [0.1, 0.2], rms: 0.15))
        #expect(await iterator.next() == AudioChunk(samples: [0.3], rms: 0.3))
    }

    @Test("each chunk carries the RMS it was fed")
    func rmsPassthrough() async {
        let capture = FakeAudioCapture()
        var iterator = capture.chunks.makeAsyncIterator()
        capture.feed([0.5], rms: 0.42)
        #expect(await iterator.next()?.rms == 0.42)
    }

    @Test("stop returns every fed sample concatenated in order")
    func stopReturnsConcatenation() {
        let capture = FakeAudioCapture()
        capture.feed([0.1, 0.2], rms: 0.1)
        capture.feed([0.3, 0.4, 0.5], rms: 0.2)
        #expect(capture.stop() == [0.1, 0.2, 0.3, 0.4, 0.5])
    }

    @Test("stop finishes the chunk stream")
    func stopFinishesStream() async {
        let capture = FakeAudioCapture()
        var iterator = capture.chunks.makeAsyncIterator()
        capture.feed([0.1], rms: 0.1)
        #expect(await iterator.next() != nil)
        _ = capture.stop()
        #expect(await iterator.next() == nil)
    }

    @Test("a canned stop result replaces the fed samples")
    func cannedStopResult() {
        let capture = FakeAudioCapture()
        capture.feed([0.1], rms: 0.1)
        capture.stopResult = [9, 9, 9]
        #expect(capture.stop() == [9, 9, 9])
    }

    @Test("stop clears the accumulation for the next dictation")
    func stopResetsSamples() {
        let capture = FakeAudioCapture()
        capture.feed([0.1], rms: 0.1)
        _ = capture.stop()
        capture.feed([0.7], rms: 0.7)
        #expect(capture.stop() == [0.7])
    }

    @Test("start propagates its canned error")
    func startError() {
        let capture = FakeAudioCapture()
        capture.startError = AudioCaptureError.noInputDevice
        #expect(throws: AudioCaptureError.noInputDevice) {
            try capture.start()
        }
    }

    @Test("start and stop calls are recorded")
    func callsRecorded() throws {
        let capture = FakeAudioCapture()
        try capture.start()
        _ = capture.stop()
        #expect(capture.calls == [.start, .stop])
    }

    @Test("the production service conforms to AudioCapturing")
    func productionConforms() {
        let capture: any AudioCapturing = AudioCaptureService()
        #expect(type(of: capture) == AudioCaptureService.self)
    }

    @Test("start while running throws alreadyRunning")
    func secondStartThrows() throws {
        let capture = FakeAudioCapture()
        try capture.start()
        #expect(throws: AudioCaptureError.alreadyRunning) {
            try capture.start()
        }
    }

}
