//
//  RecordingReconciler.swift
//  Launch-time match between kept files and History audio entries.
//

import Foundation

/// Decides what to do with takes found on disk at launch
/// (`docs/flows.md` recordings reconciliation).
enum RecordingReconciler {

    /// The actions to run once at launch.
    struct Plan: Equatable {

        /// Files on disk with no History entry — restore them.
        var recover: [StoredRecording]
        /// History audio entries whose file is gone — drop the row.
        var removeEntries: [UUID]

    }

    /// Matches files to History: a file with no entry is recovered;
    /// an `audio` entry with no file is removed.
    static func reconcile(
        recordings: [StoredRecording], history: [Utterance]
    ) -> Plan {
        let historyIds = Set(history.map(\.id))
        let recordingIds = Set(recordings.map(\.id))
        return Plan(
            recover: recordings.filter { historyIds.contains($0.id) == false },
            removeEntries: history
                .filter { $0.audio != nil && recordingIds.contains($0.id) == false }
                .map(\.id)
        )
    }

}
