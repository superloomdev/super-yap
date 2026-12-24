//
//  FakeAudioCapture.swift
//  Test support: Recorded-call `AudioCapturing`: `feed` pushes chunks and accumulates.
//

import Foundation
@testable import SuperYap

/// Recorded-call `AudioCapturing`: `feed` pushes chunks and accumulates
/// samples exactly like the real service; `stop` returns the
/// concatenation (or a canned override). No `AVAudioEngine` in tests.
final class FakeAudioCapture: AudioCapturing, @unchecked Sendable {

    /// Every call, in order.
    enum Call: Equatable {

        case start
        case stop

    }

    private(set) var calls: [Call] = []

    /// Error thrown by `start()` when set.
    var startError: AudioCaptureError?

    /// Samples accumulated via `feed` — what `stop()` returns unless
    /// `stopResult` is set. Cleared by `stop()`.
    private(set) var fedSamples: [Float] = []

    /// Canned `stop()` return value; `nil` means "return `fedSamples`".
    var stopResult: [Float]?

    /// True after a successful `start()`, cleared by `stop()` — the
    /// real service throws `alreadyRunning` on a second start.
    private(set) var isRunning = false

    /// Current chunk stream + continuation; rebuilt by `stop()` so a
    /// finished stream is never reused — matching the real service.
    private var streamPair = AsyncStream.makeStream(of: AudioChunk.self)

    var chunks: AsyncStream<AudioChunk> {
        streamPair.stream
    }

    /// Delivers one chunk — appended to `fedSamples` and yielded into
    /// `chunks` with its given RMS, mirroring the real tap.
    func feed(_ samples: [Float], rms: Float) {
        fedSamples.append(contentsOf: samples)
        streamPair.continuation.yield(AudioChunk(samples: samples, rms: rms))
    }

    func start() throws(AudioCaptureError) {
        calls.append(.start)
        if isRunning {
            throw AudioCaptureError.alreadyRunning
        }
        if let startError {
            throw startError
        }
        isRunning = true
    }

    func stop() -> [Float] {
        calls.append(.stop)
        isRunning = false
        streamPair.continuation.finish()
        streamPair = AsyncStream.makeStream(of: AudioChunk.self)
        let result = stopResult ?? fedSamples
        fedSamples.removeAll()
        return result
    }

}
