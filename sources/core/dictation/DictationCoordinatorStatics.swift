//
//  DictationCoordinatorStatics.swift
//  Dictation module: Maps results and counts words.
//

import Foundation

extension DictationCoordinator {

    /// `Duration` → seconds for the sample-count check.
    static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds)
            + Double(duration.components.attoseconds) / 1e18
    }

    /// Captured samples that count as a real take (`timings`).
    static func minimumSampleCount(_ timings: DictationTimings) -> Int {
        Int(
            Double(AudioConstants.sampleRate) * seconds(timings.minimumUtterance)
        )
    }

    /// `InsertionResult` → indicator state. `.copiedOnly` while AX is
    /// missing shows the richer `noPermission` state (deep-link button +
    /// 30 s dwell); a trusted pasteboard-only path degrades to `copied`.
    static func state(
        for insertion: InsertionResult,
        wordCount: Int,
        permissions: any PermissionChecking
    ) -> DictationState {
        switch insertion {
        case .pasted:
            .pasted(wordCount: wordCount)
        case .copiedOnly:
            permissions.accessibility == .trusted ? .copied : .noPermission
        case .secureInput:
            .secureInput
        case .failed(.targetChanged):
            .error(
                message: String(
                    localized: "Paste target changed. Copy the text from History."
                )
            )
        case .failed:
            .error(
                message: String(
                    localized: "Couldn't send paste. Copy the text from History."
                )
            )
        }
    }

    /// True in any result/notice state.
    static func isNotice(_ state: DictationState) -> Bool {
        switch state {
        case .pasted, .copied, .tooShort, .error, .noPermission, .secureInput:
            true
        default:
            false
        }
    }

    /// Transcribe deadline: at least 60 s, or twice the take's length
    /// for long recordings (`docs/edge-cases.md` transcribe limit).
    static func transcribeLimit(samples: Int) -> Duration {
        .seconds(max(60, (samples / 16000) * 2))
    }

    /// A `transcribe` call raced against `limit` — on timeout the task
    /// is cancelled and the failure surfaces (`docs/edge-cases.md`).
    static func transcribeLimited(
        engine: any TranscriptionEngine,
        clock: any Clocking,
        samples: [Float],
        limit: Duration
    ) async throws -> Transcript {
        struct Timeout: Error {}
        // Non-throwing group: a cancelled race still yields a finished
        // transcript so Esc during `working` can file the take.
        let first = await withTaskGroup(of: Transcript?.self) { group -> Transcript? in
            group.addTask { try? await engine.transcribe(samples) }
            group.addTask {
                try? await clock.sleep(for: limit)
                return nil
            }
            var result = await group.next() ?? nil
            // When the race itself is cancelled the timeout child finishes
            // first as nil; wait for the transcript so the take is filed.
            if result == nil, Task.isCancelled {
                result = await group.next() ?? nil
            }
            group.cancelAll()
            return result
        }
        guard let transcript = first else { throw Timeout() }
        return transcript
    }

    // MARK: - housekeeping

}
