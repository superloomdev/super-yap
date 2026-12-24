//
//  SampleBench.swift
//  Sample module: Runs a local benchmark.
//

import AVFoundation
import Foundation

/// Benchmark mode — `Super Yap Sample -bench <16 kHz mono wav>` runs
/// the REAL Parakeet engine from the installed model folder: model
/// load, a live-preview session fed at real-time pace in 85 ms chunks,
/// then the final whole-take transcribe. Writes a JSON report to
/// /tmp/sy-bench.json and exits (`tests/perf/bench.sh`).
@MainActor
enum SampleBench {

    /// The path after `-bench`, if present.
    static var requestedFile: URL? {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "-bench"),
              arguments.indices.contains(flag + 1)
        else { return nil }
        return URL(fileURLWithPath: arguments[flag + 1])
    }

    static func run(file: URL) {
        Task {
            let report = await measure(file: file)
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: URL(fileURLWithPath: "/tmp/sy-bench.json"))
            }
            exit(0)
        }
    }

    // MARK: - measurement

    private static func measure(file: URL) async -> [String: Any] {
        var report: [String: Any] = ["file": file.lastPathComponent]
        guard let samples = load(file) else {
            return ["error": "could not read \(file.path)"]
        }
        report["audioSeconds"] = Double(samples.count) / 16000
        report["footprintStartMB"] = footprintMB()

        let models = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/SuperYap/models/parakeet")
        let engine = ParakeetEngine(modelDirectory: models)
        let cpuBeforeLoad = cpuSeconds()
        var clock = ContinuousClock.now
        do {
            try await engine.prepare { _ in }
        } catch {
            return ["error": "prepare failed: \(error)"]
        }
        report["loadSeconds"] = seconds(since: clock)
        report["loadCPUSeconds"] = cpuSeconds() - cpuBeforeLoad
        report["footprintLoadedMB"] = footprintMB()

        // Live preview at real-time pace; every update is timed.
        guard let preview = await engine.makePreview() else {
            return ["error": "no preview session"]
        }
        // Each update records (seconds fed, committed words) so the
        // report can estimate how far committed text trails the audio.
        let fed = FedSeconds()
        let updates = Task { () -> (count: Int, last: PreviewUpdate?, trail: [(Double, Int)]) in
            var count = 0
            var last: PreviewUpdate?
            var trail: [(Double, Int)] = []
            for await update in preview.updates {
                count += 1
                last = update
                trail.append((fed.value, update.committed.split(separator: " ").count))
            }
            return (count, last, trail)
        }
        let chunk = 1360
        let cpuBeforePreview = cpuSeconds()
        clock = ContinuousClock.now
        var peak = footprintMB()
        var index = 0
        while index < samples.count {
            let end = min(samples.count, index + chunk)
            await preview.feed(Array(samples[index ..< end]))
            index = end
            fed.value = Double(index) / 16000
            try? await Task.sleep(for: .milliseconds(85))
            peak = max(peak, footprintMB())
        }
        let previewWall = seconds(since: clock)
        let previewCPU = cpuSeconds() - cpuBeforePreview
        if let parakeet = preview as? ParakeetPreview {
            let stats = await parakeet.stats
            report["decodes"] = stats.decodes
            report["decodesSkipped"] = stats.skipped
            report["meanWindowSeconds"] = stats.decodes == 0 ? 0 : stats.windowSeconds / Double(stats.decodes)
        }
        await preview.end()
        let result = await updates.value
        report["previewWallSeconds"] = previewWall
        report["previewCPUSeconds"] = previewCPU
        report["previewCPUPercent"] = previewCPU / previewWall * 100
        report["previewUpdates"] = result.count
        report["previewCommittedWords"] = result.last?.committed.split(separator: " ").count ?? 0
        report["footprintPeakDuringPreviewMB"] = peak

        // Final transcribe — the pasted text.
        let cpuBeforeFinal = cpuSeconds()
        clock = ContinuousClock.now
        let transcript = try? await engine.transcribe(samples)
        report["finalSeconds"] = seconds(since: clock)
        report["finalCPUSeconds"] = cpuSeconds() - cpuBeforeFinal
        let finalWords = transcript?.text.split(separator: " ").count ?? 0
        report["finalWords"] = finalWords
        report["finalText"] = transcript?.text ?? ""
        // Committed text's lag behind the audio, assuming an even speech
        // rate: fed seconds minus the time the committed words cover.
        let rate = Double(finalWords) / (Double(samples.count) / 16000)
        let lags = result.trail.filter { $0.1 > 0 }.map { $0.0 - Double($0.1) / rate }
        report["commitLagSeconds"] = lags.isEmpty ? 0 : lags.reduce(0, +) / Double(lags.count)
        report["previewWordErrorRate"] = wordErrorRate(
            result.last?.committed ?? "", against: transcript?.text ?? ""
        )
        report["footprintAfterMB"] = footprintMB()
        return report
    }

    // MARK: - helpers

    /// Seconds of audio fed so far — shared with the update reader.
    @MainActor
    private final class FedSeconds {

        var value = 0.0

    }

    /// Word-level edit distance of `text` against `reference`, over the
    /// reference length — punctuation and case ignored.
    private static func wordErrorRate(_ text: String, against reference: String) -> Double {
        func words(_ string: String) -> [String] {
            string.lowercased().split(separator: " ")
                .map { String($0.filter { $0.isLetter || $0.isNumber }) }
                .filter { $0.isEmpty == false }
        }
        let hypothesis = words(text), truth = words(reference)
        guard truth.isEmpty == false else { return 0 }
        var row = Array(0 ... hypothesis.count)
        for (index, word) in truth.enumerated() {
            var previous = row[0]
            row[0] = index + 1
            for column in 1 ... max(1, hypothesis.count) where column <= hypothesis.count {
                let substitution = previous + (hypothesis[column - 1] == word ? 0 : 1)
                previous = row[column]
                row[column] = min(substitution, row[column] + 1, row[column - 1] + 1)
            }
        }
        return Double(row[hypothesis.count]) / Double(truth.count)
    }

    /// 16 kHz mono float samples from a WAV/CAF/M4A file.
    private static func load(_ url: URL) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: url),
              let format = AVAudioFormat(
                  commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false
              ),
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)
              ),
              (try? file.read(into: buffer)) != nil,
              let converter = AVAudioConverter(from: file.processingFormat, to: format)
        else { return nil }
        let ratio = 16000 / file.processingFormat.sampleRate
        guard let output = AVAudioPCMBuffer(
            pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1024
        ) else { return nil }
        var fed = false
        _ = converter.convert(to: output, error: nil) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard let channel = output.floatChannelData?[0] else { return nil }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }

    private static func seconds(since start: ContinuousClock.Instant) -> Double {
        let elapsed = ContinuousClock.now - start
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    }

    /// User + system CPU seconds of this process so far.
    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
        return user + system
    }

    /// The process's physical footprint (what Activity Monitor's
    /// Memory column shows), in MB.
    private static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1_048_576
    }

}
