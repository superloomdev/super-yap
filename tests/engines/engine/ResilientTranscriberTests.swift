//
//  ResilientTranscriberTests.swift
//  Engine module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ResilientTranscriber` — the long-recording fallback: one shot
/// first, quiet-block segmentation past 120 s, partial failures keep
/// the survivors, all-fail rethrows (`docs/flows.md`).
struct ResilientTranscriberTests {

    /// 16 kHz — matches the engine contract.
    private let rate = 16000

    /// An engine that fails on buffers longer than `failAbove` and
    /// returns a fixed word per call — segments always succeed.
    private struct ThresholdEngine: TranscriptionEngine {

        let id = "parakeet-v3"
        let displayName = "Parakeet v3"

        var status: ModelStatus {
            .downloaded
        }

        var isLoaded: Bool {
            get async { true }
        }

        var failAbove = 0
        var failBelow = -1
        let word = "hello"

        func prepare(progress _: @Sendable (Double) -> Void) async throws(TranscriptionError) {}

        func transcribe(_ samples: [Float]) async throws(TranscriptionError) -> Transcript {
            if samples.count > failAbove || samples.count < failBelow {
                throw TranscriptionError.notPrepared
            }
            return Transcript(text: word)
        }

    }

    /// Audio with a quiet 1 s gap at `quietStart` seconds.
    private func audio(
        seconds: Double, quietStart: Double? = nil
    ) -> [Float] {
        var out = [Float](
            repeating: 0.8, count: Int(seconds) * rate
        )
        if let quietStart {
            let from = Int(quietStart) * rate
            let to = min(out.count, from + rate)
            for index in from ..< to {
                out[index] = 0
            }
        }
        return out
    }

    @Test("short audio rethrows — no segmentation")
    func shortRethrows() async {
        let engine = ThresholdEngine(failAbove: 0)
        let transcriber = ResilientTranscriber(engine: engine)
        await #expect(throws: Error.self) {
            _ = try await transcriber.transcribe(audio(seconds: 30))
        }
    }

    @Test("a failed whole call segments and joins the survivors")
    func segmentationJoins() async throws {
        // Fails above ~121 s of frames — the ~120 s segments succeed.
        let engine = ThresholdEngine(
            failAbove: 121 * 16000
        )
        let transcriber = ResilientTranscriber(engine: engine)
        let transcript = try await transcriber.transcribe(
            audio(seconds: 250)
        )
        #expect(transcript.text.split(separator: " ").count == 3)
    }

    @Test("one failed segment still returns the others")
    func partialFailure() async throws {
        // The middle ~120 s segment is engineered to fail: a small
        // window of "bad" audio fails only that segment.
        let engine = ThresholdEngine(failAbove: 121 * 16000)
        _ = engine
        // Fail any segment whose peak is exactly 0.9 — mark the middle
        // of the audio so only that segment fails.
        let failer = PeakFailEngine()
        let transcriber = ResilientTranscriber(engine: failer)
        var bad = audio(seconds: 250)
        // Inject a 0.9-peak burst ~150 s in — lands inside segment 2.
        bad[150 * 16000] = 0.9
        let transcript = try await transcriber.transcribe(bad)
        #expect(transcript.text.split(separator: " ").count == 2)
    }

    /// Engine that fails on the whole buffer or any segment containing
    /// a 0.9 peak; returns a word otherwise.
    private struct PeakFailEngine: TranscriptionEngine {

        let id = "parakeet-v3"
        let displayName = "Parakeet v3"

        var status: ModelStatus {
            .downloaded
        }

        var isLoaded: Bool {
            get async { true }
        }

        var calls = 0

        func prepare(progress _: @Sendable (Double) -> Void) async throws(TranscriptionError) {}

        func transcribe(_ samples: [Float]) async throws(TranscriptionError) -> Transcript {
            let hasPeak = samples.contains { abs($0) >= 0.85 }
            if samples.count > 121 * 16000 || hasPeak {
                throw TranscriptionError.notPrepared
            }
            return Transcript(text: "word")
        }

    }

    @Test("boundaries land on the quietest block")
    func quietBoundary() {
        // 250 s with a 1 s silence at 122 s — the cut slides there.
        let samples = audio(seconds: 250, quietStart: 122)
        let segments = ResilientTranscriber.segments(of: samples)
        #expect(segments.count == 3)
        // Segment 1's end sits inside the quiet second.
        let end = segments[0].count
        #expect(end >= 121 * 16000)
        #expect(end <= 123 * 16000)
        // The quiet block opens segment 2 — its first frames are silence.
        let peak = segments[1].prefix(160).reduce(0 as Float) {
            max($0, abs($1))
        }
        #expect(peak == 0)
    }

}

/// Real-engine smoke — ~12 minutes of `say`-synthesized speech through
/// the installed Parakeet model. Skipped unless `SY_LONG_AUDIO_SMOKE=1`.
@MainActor
struct LongAudioSmokeTests {

    @Test(
        "twelve minutes of speech transcribes end to end",
        .enabled(if: ProcessInfo.processInfo.environment["SY_LONG_AUDIO_SMOKE"] == "1")
    )
    func longAudio() async throws {
        let pcm = ProcessInfo.processInfo.environment["SY_LONG_PCM"]
            .map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: "/tmp/sy-long.f32")
        let data = try Data(contentsOf: pcm)
        let samples = data.withUnsafeBytes { pointer in
            Array(pointer.bindMemory(to: Float.self))
        }
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Library/Application Support/SuperYap/models",
                isDirectory: true
            )
        let store = ModelStore(
            installRoot: root,
            activeModelStore: FakeSettings()
        )
        let engine = ParakeetEngine(store: store)
        try await engine.prepare { _ in }
        let started = Date()
        let transcript = try await ResilientTranscriber(
            engine: engine
        ).transcribe(samples)
        let wall = Date().timeIntervalSince(started)
        let words = transcript.text.split(whereSeparator: { $0 == " " }).count
        try "SMOKE audio=\(Double(samples.count) / 16000)s wall=\(wall)s words=\(words)\n".write(
            toFile: "/tmp/sy-smoke.txt", atomically: true, encoding: .utf8
        )
        #expect(words > 0)
    }

}
