//
//  ResilientTranscriber.swift
//  Engine module: Segmentation fallback around one engine — a single `transcribe`.
//

import Foundation
import os

/// Segmentation fallback around one engine — a single `transcribe`
/// call first; when it fails on audio longer than `segmentSeconds`,
/// the audio splits at the quietest block near each ~2-minute cut and
/// the surviving segments join (`docs/flows.md` "Long recordings").
public struct ResilientTranscriber: TranscriptionEngine {

    /// Segment length the fallback cuts at — 2 minutes.
    public static let segmentSeconds = 120.0
    /// The audio sample rate — 16 kHz mono (`docs/architecture.md`).
    static let sampleRate = 16000
    /// 10 ms block the boundary search scores.
    static let blockFrames = 160
    /// ±2 s search window around each nominal cut.
    static let windowFrames = 2 * 16000

    private let engine: any TranscriptionEngine

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "engine"
    )

    /// Wraps `engine` — id/status/prepare pass through.
    public init(engine: any TranscriptionEngine) {
        self.engine = engine
    }

    public var id: String {
        engine.id
    }

    public var displayName: String {
        engine.displayName
    }

    public var status: ModelStatus {
        engine.status
    }

    public var isLoaded: Bool {
        get async { await engine.isLoaded }
    }

    public func prepare(progress: @Sendable (Double) -> Void) async throws(TranscriptionError) {
        try await engine.prepare(progress: progress)
    }

    /// One shot first. On failure past `segmentSeconds`, splits at the
    /// quiet blocks and returns the surviving segments joined by one
    /// space; every segment failing rethrows the original error.
    public func transcribe(_ samples: [Float]) async throws(TranscriptionError) -> Transcript {
        do {
            return try await engine.transcribe(samples)
        } catch {
            logger.error("one-shot transcription failed: \(error, privacy: .private)")
            let segmentFrames = Int(Self.segmentSeconds) * Self.sampleRate
            guard samples.count > segmentFrames else { throw error }
            var texts: [String] = []
            for segment in Self.segments(of: samples) {
                if let text = try? await engine.transcribe(segment).text, text.isEmpty == false {
                    texts.append(text)
                }
            }
            guard texts.isEmpty == false else { throw error }
            return Transcript(text: texts.joined(separator: " "))
        }
    }

    /// Cuts `samples` into ~`segmentSeconds` pieces, each boundary moved
    /// to the quietest 10 ms block within ±2 s of the nominal cut.
    static func segments(of samples: [Float]) -> [[Float]] {
        let nominal = Int(segmentSeconds) * sampleRate
        var out: [[Float]] = []
        var start = 0
        while start < samples.count {
            var end = min(start + nominal, samples.count)
            if end < samples.count {
                end = quietestBoundary(samples, nominal: end, start: start)
            }
            out.append(Array(samples[start ..< end]))
            start = end
        }
        return out
    }

    /// The quietest block start inside ±`windowFrames` of `nominal`.
    static func quietestBoundary(
        _ samples: [Float], nominal: Int, start: Int
    ) -> Int {
        let low = max(start + blockFrames, nominal - windowFrames)
        let high = min(samples.count - blockFrames, nominal + windowFrames)
        var best = nominal
        var bestPeak: Float = .infinity
        var cut = low
        while cut <= high {
            let peak = samples[cut ..< cut + blockFrames].reduce(0 as Float) {
                max($0, abs($1))
            }
            if peak < bestPeak {
                bestPeak = peak
                best = cut
            }
            cut += blockFrames
        }
        return best
    }

}
