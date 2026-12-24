//
//  PracticeMicMeter.swift
//  Main window module: Live mic-level dot meter for the Practice tab.
//

import Foundation
import OSLog

/// Live mic-level source for the Practice tab's dot meter.
///
/// Small by design (`docs/ui.md`: "a live mic-level dot meter"): starts
/// `AudioCapturing` on appear, folds each chunk's RMS through a
/// `LevelMeter` envelope follower, publishes `level`; stops on disappear.
@MainActor
@Observable
public final class PracticeMicMeter {

    private let capture: any AudioCapturing

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "main-window"
    )
    private var meter = LevelMeter()
    private var consumerTask: Task<Void, Never>?

    /// Current smoothed level 0…1 for the dots.
    public private(set) var level: Float = 0
    /// Whether capture is actually running (`start` can fail silently —
    /// e.g. no input device — and the meter then just stays dark).
    public private(set) var isCapturing = false

    /// Creates the meter over an injected capture.
    public init(capture: any AudioCapturing) {
        self.capture = capture
    }

    /// Starts capture and the chunk consumer. Idempotent.
    public func start() {
        guard isCapturing == false else { return }
        do {
            try capture.start()
        } catch {
            logger.error("practice capture start failed: \(error, privacy: .private)")
            return
        }
        isCapturing = true
        consumerTask = Task { [capture, weak self] in
            for await chunk in capture.chunks {
                guard Task.isCancelled == false else { break }
                self?.push(rms: chunk.rms)
            }
        }
    }

    /// Stops capture and the consumer. Idempotent.
    public func stop() {
        consumerTask?.cancel()
        consumerTask = nil
        guard isCapturing else { return }
        isCapturing = false
        _ = capture.stop()
        level = 0
        meter.reset()
    }

    private func push(rms: Float) {
        _ = meter.push(rms: rms)
        level = meter.level
    }

}
