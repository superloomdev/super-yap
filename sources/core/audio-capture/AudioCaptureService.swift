//
//  AudioCaptureService.swift
//  Audio capture module: `AudioCapturing` over `AVAudioEngine` — the only place the microphone.
//

import AVFoundation
import Foundation

/// `AudioCapturing` over `AVAudioEngine` — the only place the microphone
/// pipeline is touched.
///
/// `@unchecked Sendable`: the tap callback runs on CoreAudio's realtime
/// thread, so every shared mutable (`samples`, `streamPair`, `running`)
/// is guarded by `lock` rather than an actor — awaiting an actor hop in
/// the tap would violate realtime constraints.
public final class AudioCaptureService: AudioCapturing, @unchecked Sendable {

    /// Format every chunk is converted to: 16 kHz mono Float32, the
    /// engine input contract (`SPEC §4`). Optional because the
    /// `AVAudioFormat` initializer is failable — a nil here surfaces as
    /// `.converterUnavailable` at `start()`.
    private let outputFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16000,
        channels: 1,
        interleaved: false
    )

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    /// Every captured 16 kHz mono sample, in order — returned by `stop()`.
    private var samples: [Float] = []
    /// The `.AVAudioEngineConfigurationChange` observer — removed by
    /// `stop()` (`docs/flows.md`).
    private var configObserver: NSObjectProtocol?
    /// Current chunk stream + its continuation; rebuilt on each `start()`
    /// so a finished stream never sees a second dictation.
    private var streamPair = AsyncStream.makeStream(of: AudioChunk.self)
    /// True between `start()` and `stop()` — `start()` is not re-entrant.
    private var running = false

    /// Creates the service. Nothing touches the input device until
    /// `start()`.
    public init() {}

    /// Latest chunk stream — read after `start()` to follow this
    /// dictation's audio.
    public var chunks: AsyncStream<AudioChunk> {
        lock.withLock { streamPair.stream }
    }

    /// Validates the input format, builds the converter, resets state,
    /// installs the tap, and starts the engine.
    public func start() throws(AudioCaptureError) {
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw AudioCaptureError.noInputDevice
        }
        guard let outputFormat,
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat)
        else {
            throw AudioCaptureError.converterUnavailable
        }
        let alreadyRunning = lock.withLock { () -> Bool in
            if running {
                return true
            }
            running = true
            samples.removeAll()
            streamPair = AsyncStream.makeStream(of: AudioChunk.self)
            return false
        }
        guard alreadyRunning == false else {
            throw AudioCaptureError.alreadyRunning
        }
        inputNode.installTap(
            onBus: 0, bufferSize: 4096, format: inputFormat
        ) { [weak self, converter, outputFormat] buffer, _ in
            self?.handleTap(buffer: buffer, converter: converter, format: outputFormat)
        }
        do {
            try engine.start()
        } catch {
            throw AudioCaptureError.startFailed(String(describing: error))
        }
        // A device or sample-rate change drops the tap mid-recording —
        // reinstall it and keep the samples (`docs/flows.md`).
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine, queue: nil
        ) { [weak self] _ in
            self?.reinstallAfterConfigurationChange()
        }
    }

    /// Rebuilds the tap against the new input format after a device or
    /// sample-rate change — the already-captured `samples` survive.
    /// `.AVAudioEngineConfigurationChange` fires mid-recording on
    /// AirPods connect / device switch (`docs/flows.md`).
    public func reinstallAfterConfigurationChange() {
        guard lock.withLock({ running }) else { return }
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0,
              let outputFormat,
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat)
        else { return }
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(
            onBus: 0, bufferSize: 4096, format: inputFormat
        ) { [weak self, converter, outputFormat] buffer, _ in
            self?.handleTap(buffer: buffer, converter: converter, format: outputFormat)
        }
        engine.stop()
        try? engine.start()
    }

    /// Removes the tap, stops the engine, finishes the chunk stream, and
    /// returns the accumulated samples for transcription.
    public func stop() -> [Float] {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        return lock.withLock {
            running = false
            streamPair.continuation.finish()
            let captured = samples
            samples.removeAll()
            return captured
        }
    }

    /// Tap callback — runs on CoreAudio's realtime thread.
    ///
    /// Realtime-safety note (`docs/architecture.md` "Concurrency model"):
    /// the ideal tap body does no allocation, but converting to 16 kHz
    /// mono forces one `AVAudioPCMBuffer` allocation per callback — the
    /// smallest work that satisfies the contract, traded against
    /// duplicating the conversion off-thread. Beyond that the body only
    /// computes RMS, lock-appends to `samples`, and yields into the
    /// stream — no locks held across conversion, no Objective-C calls
    /// that could block.
    private func handleTap(
        buffer: AVAudioPCMBuffer,
        converter: AVAudioConverter,
        format: AVAudioFormat
    ) {
        let capacity = AVAudioFrameCount(
            (Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate)
                .rounded(.up)
        ) + 64
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)
        else { return }
        var supplied = false
        var conversionError: NSError?
        // `.outputRanOut` is the expected non-error outcome: the
        // converted buffer fills before the input is exhausted.
        let status = converter.convert(to: converted, error: &conversionError) { _, statusOut in
            if supplied {
                statusOut.pointee = .noDataNow
                return nil
            }
            supplied = true
            statusOut.pointee = .haveData
            return buffer
        }
        guard status != .error, conversionError == nil,
              let channelData = converted.floatChannelData,
              converted.frameLength > 0
        else { return }
        let chunkSamples = Array(
            UnsafeBufferPointer<Float>(start: channelData[0], count: Int(converted.frameLength))
        )
        let rms = LevelMeter.rms(chunkSamples)
        let continuation = lock.withLock { () -> AsyncStream<AudioChunk>.Continuation in
            samples.append(contentsOf: chunkSamples)
            return streamPair.continuation
        }
        continuation.yield(AudioChunk(samples: chunkSamples, rms: rms))
    }

}
