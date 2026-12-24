//
//  FakeRecordingStore.swift
//  In-memory `RecordingStoring` — counts and bytes, no filesystem.
//

import Foundation
@testable import SuperYap

/// Call-counting fake — `begin` hands out writers that just add up
/// the samples pushed at them.
final class FakeRecordingStore: RecordingStoring, @unchecked Sendable {

    /// `begin` calls in order (id).
    private(set) var begun: [UUID] = []
    /// `delete` calls in order.
    private(set) var deleted: [UUID] = []
    /// Scripted `list()` answer.
    var listed: [StoredRecording] = []
    /// Scripted `fileURL` answers per id.
    var fileURLs: [UUID: URL] = [:]
    /// Sample counts appended per `begin`, in order.
    private var writers: [FakeRecordingWriter] = []
    /// Sample counts appended per `begin`, in order.
    var appendedCounts: [[Int]] {
        writers.map(\.appended)
    }

    /// The last writer's `finish` flag.
    var lastWriterFinished: Bool {
        writers.last?.finished ?? false
    }

    func begin(id: UUID, date _: Date) throws -> any RecordingWriting {
        begun.append(id)
        let writer = FakeRecordingWriter()
        writers.append(writer)
        return writer
    }

    func list() -> [StoredRecording] {
        listed
    }

    func fileURL(id: UUID) -> URL? {
        fileURLs[id]
    }

    func delete(id: UUID) throws {
        deleted.append(id)
    }

    /// Writer that counts appended sample counts.
    final class FakeRecordingWriter: RecordingWriting {

        var appended: [Int] = []
        var finished = false

        func append(_ samples: [Float]) throws {
            appended.append(samples.count)
        }

        func finish() throws {
            finished = true
        }

    }

}
