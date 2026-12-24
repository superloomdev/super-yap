//
//  DictationCoordinatorRecordings.swift
//  Kept-take plumbing — writer lifecycle, outcomes, retry.
//

import Foundation

/// The "keep recordings until transcribed" wiring (`docs/flows.md`).
extension DictationCoordinator {

    /// Closes the take's WAV — called from every capture-stop path.
    func closeRecordingWriter() {
        try? recordingWriter?.finish()
        recordingWriter = nil
    }

    /// Transcription landed — reap the file.
    func recordingSucceeded() {
        deleteRecording()
    }

    /// Deletes the take's folder, if any.
    func deleteRecording() {
        KeptRecording.delete(recordings: recordings, id: recordingID)
        recordingID = nil
    }

    /// Failure notice text via the bookkeeping helper.
    func recordingFailedMessage() -> String {
        KeptRecording.failedMessage(
            recordings: recordings, stats: stats,
            id: recordingID, date: recordingDate
        )
    }

    /// Cancels every task belonging to the active session.
    func endSessionTasks() {
        for task in sessionTasks {
            task.cancel()
        }
        sessionTasks = []
    }

    /// Esc/×: kills session work, keeps the take in History (`docs/flows.md`).
    func cancelSession() {
        let recording = state == .starting || state == .listening
        generation += 1
        preview = nil
        endSessionTasks()
        let samples = capture.stop()
        closeRecordingWriter()
        let engine = activeEngine
        resetToIdle()
        if recording, samples.count >= Self.minimumSampleCount(timings), let engine {
            // Detached so it outlives the session's cancellation.
            Task.detached { [self] in
                await keepCancelled(samples: samples, engine: engine)
            }
        }
    }

    /// A cancel keeps the take: transcribe + History, never pasted (`docs/flows.md` Esc/×).
    func keepCancelled(samples: [Float], engine: any TranscriptionEngine) async {
        do {
            // The press-time readiness gate means the engine is loaded —
            // no first-time load in the stop path (`docs/models.md`).
            let transcript = try await Self.transcribeLimited(
                engine: engine, clock: clock, samples: samples,
                limit: Self.transcribeLimit(samples: samples.count)
            )
            guard transcript.text.isEmpty == false else { return }
            stats.record(text: transcript.text, wordCount: transcript.wordCount)
            deleteRecording()
        } catch {
            logger.error("cancelled transcribe failed: \(error, privacy: .private)")
            _ = recordingFailedMessage()
        }
    }

    /// Resets to idle — clears session state.
    func resetToIdle() {
        state = .idle
        elapsed = .zero
        levelSamples = []
        activeEngine = nil
        finishStarted = false
        recordingWriter = nil
        recordingID = nil
        recordingDate = nil
    }

    /// Retries a kept take — never pastes (`docs/flows.md` recordings).
    public func transcribeKept(id: UUID) async -> Bool {
        let model = engines.defaultModel()
        guard engines.readiness(of: model) == .downloaded,
              let raw = try? engines.engine(for: model)
        else { return false }
        return await KeptRecording.transcribeKept(
            id: id, recordings: recordings, stats: stats,
            engine: ResilientTranscriber(engine: raw), clock: clock
        )
    }

}
