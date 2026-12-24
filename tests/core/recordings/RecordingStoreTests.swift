//
//  RecordingStoreTests.swift
//  Recordings tests: write, name, list, delete (`docs/architecture.md`).
//

import AVFoundation
import Foundation
@testable import SuperYap
import Testing

/// `RecordingStore` over a temp-directory root.
@Suite("Recording store")
struct RecordingStoreTests {

    /// A temp root the test owns.
    private func makeRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("begin + append + finish writes a readable WAV of the take's length")
    func writesReadableWav() throws {
        let store = try RecordingStore(root: makeRoot())
        let id = UUID()
        let writer = try store.begin(id: id, date: Date())
        try writer.append([Float](repeating: 0.5, count: 16000))
        try writer.finish()
        let file = try #require(store.fileURL(id: id))
        let audio = try AVAudioFile(forReading: file)
        #expect(audio.length == 16000)
        #expect(store.list().first?.duration == .seconds(1))
    }

    @Test("the file name round-trips id and date")
    func nameRoundTrip() throws {
        let store = try RecordingStore(root: makeRoot())
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_762_000_000)
        let writer = try store.begin(id: id, date: date)
        try writer.append([0.1])
        try writer.finish()
        let item = try #require(store.list().first)
        #expect(item.id == id)
        #expect(abs(item.date.timeIntervalSince(date)) < 1)
    }

    @Test("delete removes the take's folder")
    func deleteRemoves() throws {
        let root = try makeRoot()
        let store = RecordingStore(root: root)
        let id = UUID()
        let writer = try store.begin(id: id, date: Date())
        try writer.append([0.1])
        try writer.finish()
        try store.delete(id: id)
        #expect(store.list().isEmpty)
        #expect(store.fileURL(id: id) == nil)
    }

    @Test("a crash-truncated file still lists, timed by its size")
    func truncatedFile() throws {
        let root = try makeRoot()
        let store = RecordingStore(root: root)
        let id = UUID()
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let writer = try store.begin(id: id, date: Date())
        try writer.append([Float](repeating: 0.3, count: 8000))
        // Kill mid-take: overwrite the WAV so AVAudioFile cannot read it.
        let name = try #require(store.list().first).fileURL.lastPathComponent
        let file = folder.appendingPathComponent(name)
        try Data(repeating: 7, count: 6444).write(to: file)
        let item = try #require(store.list().first)
        #expect(item.duration == .seconds(0.2))
    }

    @Test("a finished WAV reads back its frames")
    func finishedWavReads() throws {
        let root = try makeRoot()
        let store = RecordingStore(root: root)
        let writer = try store.begin(id: UUID(), date: Date())
        try writer.append([Float](repeating: 0.25, count: 16000))
        try writer.finish()
        let samples = try RecordingStore.samples(at: store.list()[0].fileURL)
        #expect(samples.count == 16000)
        #expect(abs(samples[100] - 0.25) < 0.001)
    }

    @Test("a take unfinished by a crash still plays after repair")
    func crashFileRepairs() throws {
        let root = try makeRoot()
        let store = RecordingStore(root: root)
        // 2.5 s of a 440 Hz sine, never finished — the writer is alive.
        let sine = (0 ..< 40000).map {
            Float(0.4 * sin(2.0 * .pi * 440.0 * Double($0) / 16000.0))
        }
        let writer = try store.begin(id: UUID(), date: Date())
        try writer.append(sine)
        let file = store.list()[0].fileURL
        _ = writer // still open — simulates the lost take
        RecordingStore.repairHeader(at: file)
        let samples = try RecordingStore.samples(at: file)
        // Header was patched at ≥1 s: the readable count is within a
        // patch interval of the full take.
        #expect(samples.count >= 32000)
        #expect(samples.count <= 40000)
        #expect(abs(samples[5] - sine[5]) < 0.01)
    }

    @Test("zeroed size fields repair to the real length")
    func zeroedHeaderRepairs() throws {
        let root = try makeRoot()
        let store = RecordingStore(root: root)
        let writer = try store.begin(id: UUID(), date: Date())
        try writer.append([Float](repeating: 0.5, count: 48000))
        try writer.finish()
        let file = store.list()[0].fileURL
        // Blank the two size fields like an older build left them.
        var zeros = Data(count: 4)
        let handle = try FileHandle(forUpdating: file)
        try handle.seek(toOffset: 4)
        try handle.write(contentsOf: zeros)
        try handle.seek(toOffset: 40)
        try handle.write(contentsOf: zeros)
        zeros.removeAll(keepingCapacity: false)
        try handle.close()
        RecordingStore.repairHeader(at: file)
        #expect(try RecordingStore.samples(at: file).count == 48000)
    }

    @Test("a malformed folder name is ignored by list")
    func malformedIgnored() throws {
        let root = try makeRoot()
        let folder = root.appendingPathComponent("not-a-uuid", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("x.wav"))
        #expect(RecordingStore(root: root).list().isEmpty)
    }

}
