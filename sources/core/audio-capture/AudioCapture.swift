//
//  AudioCapture.swift
//  Audio capture module: Constants of the audio contract shared by capture, engines, and the meter.
//

import Foundation

/// Constants of the audio contract shared by capture, engines, and the
/// coordinator (`docs/models.md`: every engine consumes 16 kHz mono).
public enum AudioConstants {

    /// Sample rate in Hz — conversion target for `AudioChunk.samples`.
    public static let sampleRate = 16000

}

/// One converted audio slice: 16 kHz mono Float32 samples plus its RMS
/// level — what the dictation buffer accumulates and the waveform meters
/// (`docs/architecture.md` "Module catalog").
public struct AudioChunk: Equatable, Sendable {

    /// Converted samples at 16 kHz, mono.
    public let samples: [Float]
    /// Root-mean-square of `samples` (0…1 for full-scale PCM).
    public let rms: Float

    /// Creates a chunk.
    public init(samples: [Float], rms: Float) {
        self.samples = samples
        self.rms = rms
    }

}

/// Errors surfaced by `AudioCapturing.start()`.
public enum AudioCaptureError: Error, Equatable, Sendable {

    /// The input node reports no usable format — no input device is
    /// available (e.g. no microphone).
    case noInputDevice
    /// `AVAudioConverter` cannot bridge the input format to 16 kHz mono.
    case converterUnavailable
    /// `start()` while already capturing — a second consumer would
    /// share the stream and its `stop()` would steal the samples.
    case alreadyRunning
    /// `AVAudioEngine.start()` rejected — hardware/graph failure.
    /// The associated value describes the underlying failure
    /// (`String(describing:)` of the thrown error).
    case startFailed(String)

}

/// Microphone capture: start/stop, streaming converted chunks, and the
/// accumulated sample buffer handed to the engine.
///
/// `Sendable` — the tap callback runs on CoreAudio's realtime thread and
/// reaches into the service, so implementations synchronize internally
/// (`AudioCaptureService` uses an `NSLock`).
public protocol AudioCapturing: Sendable {

    /// Converted chunks as the tap delivers them — 16 kHz mono samples
    /// plus per-chunk RMS. Finished by `stop()`.
    var chunks: AsyncStream<AudioChunk> { get }

    /// Installs the input tap, resets the sample buffer, and starts the
    /// engine.
    /// - Throws: `AudioCaptureError` (or the engine's start error) when
    ///   capture cannot begin.
    func start() throws(AudioCaptureError)

    /// Removes the tap, finishes `chunks`, and returns every captured
    /// sample (16 kHz mono) for the engine's `transcribe(_ samples:)`.
    @discardableResult
    func stop() -> [Float]

}
