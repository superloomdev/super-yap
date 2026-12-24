//
//  KeptRecording.swift
//  File + History bookkeeping for takes kept until transcribed.
//

import Foundation

/// Recording lifecycle helpers — pure functions over the injected
/// stores (`docs/flows.md` recordings). Main-actor like the coordinator.
@MainActor
enum KeptRecording {

    /// Deletes the take's folder when `id` exists.
    static func delete(recordings: any RecordingStoring, id: UUID?) {
        guard let id else { return }
        try? recordings.delete(id: id)
    }

    /// Deletes every evicted take's folder.
    static func deleteAll(recordings: any RecordingStoring, ids: [UUID]) {
        for id in ids {
            try? recordings.delete(id: id)
        }
    }

    /// Failure outcome: a file on disk gets the History marker +
    /// "saved" notice; without one the plain failure text applies.
    static func failedMessage(
        recordings: any RecordingStoring,
        stats: any StatsRecording,
        id: UUID?,
        date: Date?
    ) -> String {
        guard let id, let date, let url = recordings.fileURL(id: id)
        else { return DictationCoordinator.transcriptionFailedMessage }
        let seconds = Double((try? RecordingStore.samples(at: url).count) ?? 0)
            / 16000
        let evicted = stats.recordFailed(
            id: id, date: date, duration: .seconds(seconds)
        )
        deleteAll(recordings: recordings, ids: evicted)
        return "Transcribe failed · saved"
    }

    /// Retries a kept take: completes its History row and reaps the
    /// folder on success; keeps both on failure. Never pastes.
    static func transcribeKept(
        id: UUID,
        recordings: any RecordingStoring,
        stats: any StatsRecording,
        engine: any TranscriptionEngine,
        clock: any Clocking
    ) async -> Bool {
        guard let url = recordings.fileURL(id: id),
              let samples = try? RecordingStore.samples(at: url)
        else { return false }
        do {
            // Callers gate on store readiness — the engine is loaded;
            // a kept take never triggers a first-time load.
            let transcript = try await DictationCoordinator.transcribeLimited(
                engine: engine, clock: clock, samples: samples,
                limit: DictationCoordinator.transcribeLimit(samples: samples.count)
            )
            guard transcript.text.isEmpty == false else { return false }
            stats.complete(
                id: id, text: transcript.text, wordCount: transcript.wordCount
            )
            try? recordings.delete(id: id)
            return true
        } catch {
            return false
        }
    }

}
