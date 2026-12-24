//
//  RecordingStore.swift
//  Kept takes: 16 kHz mono Int16 WAV under `<app support>/recordings/`.
//

import AVFoundation
import Foundation

/// One take on disk — its id, when it landed, the file, its duration.
public struct StoredRecording: Equatable, Sendable {

    /// The take's id — also its folder name.
    public let id: UUID
    /// When the recording was finished, parsed from the file name.
    public let date: Date
    /// The WAV file.
    public let fileURL: URL
    /// Audio length from the file's frames / 16 kHz.
    public let duration: Duration

}

/// Writes one take: append 16 kHz mono `Float` samples, then `finish`.
public protocol RecordingWriting {

    /// Converts `samples` (Float, [-1, 1]) to Int16 and appends them.
    func append(_ samples: [Float]) throws

    /// Closes the file — writes the header with the final frame count.
    func finish() throws

}

/// Keeps takes on disk until transcribed (`docs/architecture.md`).
public protocol RecordingStoring {

    /// Opens a new take's writer under `id`'s folder.
    func begin(id: UUID, date: Date) throws -> any RecordingWriting

    /// Every stored take, newest first; malformed folders are skipped.
    func list() -> [StoredRecording]

    /// The WAV `fileURL` for a stored take, if present.
    func fileURL(id: UUID) -> URL?

    /// Deletes the take's whole folder.
    func delete(id: UUID) throws

}

/// `RecordingStoring` over the filesystem — one folder per take named
/// after its id, holding `<id>_<yyyy-MM-dd'T'HH-mm-ssZ>.wav` (local
/// time). Root: `<app support>/recordings/` (`SY_APP_SUPPORT_DIR`
/// DEBUG override via `JSONFileStore.defaultFileURL`).
public final class RecordingStore: RecordingStoring, @unchecked Sendable {

    /// File-system root for all takes.
    private let root: URL
    /// Date formatter for file names — local zone, second precision.
    private let nameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ssZ"
        return formatter
    }()

    /// Creates the store under `root` (`defaultRoot()` in production).
    public init(root: URL = RecordingStore.defaultRoot()) {
        self.root = root
    }

    /// `<app support>/recordings/` — honors `SY_APP_SUPPORT_DIR`.
    public static func defaultRoot() -> URL {
        JSONFileStore.defaultFileURL()
            .deletingLastPathComponent()
            .appendingPathComponent("recordings", isDirectory: true)
    }

    public func begin(id: UUID, date: Date) throws -> any RecordingWriting {
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(
            id.uuidString + "_" + nameFormatter.string(from: date) + ".wav"
        )
        return try RecordingWriter(url: url)
    }

    public func list() -> [StoredRecording] {
        guard let folders = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil
        ) else { return [] }
        return folders.compactMap { stored(in: $0) }
            .sorted { $0.date > $1.date }
    }

    public func fileURL(id: UUID) -> URL? {
        stored(in: root.appendingPathComponent(id.uuidString, isDirectory: true))?.fileURL
    }

    public func delete(id: UUID) throws {
        try FileManager.default.removeItem(
            at: root.appendingPathComponent(id.uuidString, isDirectory: true)
        )
    }

    /// Parses `<id>_<date>.wav` inside `folder`; nil on any mismatch.
    private func stored(in folder: URL) -> StoredRecording? {
        guard let file = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil
        ).first(where: { $0.pathExtension == "wav" }) else { return nil }
        let stem = file.deletingPathExtension().lastPathComponent
        guard let separator = stem.firstIndex(of: "_") else { return nil }
        let idString = String(stem[stem.startIndex ..< separator])
        let dateString = String(stem[stem.index(after: separator)...])
        guard let id = UUID(uuidString: idString),
              let date = nameFormatter.date(from: dateString)
        else { return nil }
        // A crash may leave stale size fields — repair, then read the
        // frames; unreadable files fall back to the size estimate.
        Self.repairHeader(at: file)
        if let audio = try? AVAudioFile(forReading: file) {
            return StoredRecording(
                id: id, date: date, fileURL: file,
                duration: .seconds(Double(audio.length) / 16000)
            )
        }
        let bytes = (try? FileManager.default
            .attributesOfItem(atPath: file.path)[.size] as? Int) ?? 44
        return StoredRecording(
            id: id, date: date, fileURL: file,
            duration: .seconds(Double(max(0, bytes - 44)) / 32000)
        )
    }

    /// Loads a stored WAV as 16 kHz mono Float samples.
    public static func samples(at url: URL) throws -> [Float] {
        repairHeader(at: url)
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(file.length)
        ) else { return [] }
        try file.read(into: buffer)
        let frames = Int(buffer.frameLength)
        var samples = [Float](repeating: 0, count: frames)
        if let channel = buffer.int16ChannelData {
            for index in 0 ..< frames {
                samples[index] = Float(channel[0][index]) / Float(Int16.max)
            }
        } else if let channel = buffer.floatChannelData {
            for index in 0 ..< frames {
                samples[index] = channel[0][index]
            }
        }
        return samples
    }

    /// Rewrites a WAV's size fields from the real file size — a
    /// force-quit can leave zeros (`docs/edge-cases.md` crash mid-take).
    static func repairHeader(at url: URL) {
        guard let handle = try? FileHandle(forUpdating: url),
              let riff = try? handle.read(upToCount: 4),
              riff == Data("RIFF".utf8),
              let bytes = try? FileManager.default
                  .attributesOfItem(atPath: url.path)[.size] as? Int,
              bytes >= 44
        else { return }
        let dataBytes = UInt32(max(0, bytes - 44)) & ~UInt32(1)
        var fields = Data(count: 0)
        fields.appendLE(36 + dataBytes)
        fields.appendLE(dataBytes)
        try? handle.seek(toOffset: 4)
        try? handle.write(contentsOf: fields.prefix(4))
        try? handle.seek(toOffset: 40)
        try? handle.write(contentsOf: fields.suffix(4))
        try? handle.close()
    }

}

/// `RecordingWriting` over `FileHandle`: Float samples in, a 16 kHz mono
/// Int16 PCM WAV on disk. The header is written up front and its two
/// size fields are patched every ~second of audio, so a force quit
/// leaves a playable file (`docs/edge-cases.md` crash mid-take).
final class RecordingWriter: RecordingWriting {

    /// One second of 16-bit mono audio — the header patch cadence.
    private static let patchEveryBytes = 32000

    /// Open handle until `finish()`.
    private var handle: FileHandle?
    /// PCM bytes written so far.
    private var dataBytes: UInt32 = 0
    /// `dataBytes` as of the last header patch.
    private var patchedBytes: UInt32 = 0

    /// Creates the writer at `url` with a placeholder WAV header.
    init(url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        self.handle = handle
        try handle.write(contentsOf: Self.header())
    }

    /// The 44-byte RIFF/WAVE/fmt/data header, both size fields zero.
    private static func header() -> Data {
        var header = Data()
        header.append(contentsOf: "RIFF".utf8)
        header.appendLE(UInt32(0))
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        header.appendLE(UInt32(16))
        header.appendLE(UInt16(1))
        header.appendLE(UInt16(1))
        header.appendLE(UInt32(16000))
        header.appendLE(UInt32(32000))
        header.appendLE(UInt16(2))
        header.appendLE(UInt16(16))
        header.append(contentsOf: "data".utf8)
        header.appendLE(UInt32(0))
        return header
    }

    func append(_ samples: [Float]) throws {
        guard let handle, samples.isEmpty == false else { return }
        var chunk = Data(capacity: samples.count * 2)
        for sample in samples {
            let clamped = max(-1.0, min(1.0, sample))
            chunk.appendLE(Int16(clamped * Float(Int16.max)))
        }
        try handle.write(contentsOf: chunk)
        dataBytes += UInt32(chunk.count)
        if dataBytes - patchedBytes >= Self.patchEveryBytes {
            patchHeader()
        }
    }

    /// Rewrites the riff size (offset 4) and data size (offset 40).
    private func patchHeader() {
        guard let handle else { return }
        var fields = Data(count: 0)
        fields.appendLE(36 + dataBytes)
        fields.appendLE(dataBytes)
        try? handle.seek(toOffset: 4)
        try? handle.write(contentsOf: fields.prefix(4))
        try? handle.seek(toOffset: 40)
        try? handle.write(contentsOf: fields.suffix(4))
        _ = try? handle.seekToEnd()
        patchedBytes = dataBytes
    }

    func finish() throws {
        patchHeader()
        try handle?.close()
        handle = nil
    }

}

/// Little-endian appends for the WAV writer.
private extension Data {

    /// Appends a signed 16-bit sample little-endian.
    mutating func appendLE(_ value: Int16) {
        var leBytes = value.littleEndian
        Swift.withUnsafeBytes(of: &leBytes) { append(contentsOf: $0) }
    }

    /// Appends a 16-bit value little-endian.
    mutating func appendLE(_ value: UInt16) {
        var leBytes = value.littleEndian
        Swift.withUnsafeBytes(of: &leBytes) { append(contentsOf: $0) }
    }

    /// Appends a 32-bit value little-endian.
    mutating func appendLE(_ value: UInt32) {
        var leBytes = value.littleEndian
        Swift.withUnsafeBytes(of: &leBytes) { append(contentsOf: $0) }
    }

}
