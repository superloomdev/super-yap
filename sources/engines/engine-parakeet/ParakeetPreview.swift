//
//  ParakeetPreview.swift
//  Engine-parakeet module: Live preview via rolling re-decode.
//

import FluidAudio

/// The live-preview session for one dictation (`docs/ui.md` "Live
/// transcript preview"). Decode-ahead: re-transcribe a rolling window
/// of the take on a 0.5 s cadence and hand each hypothesis's word
/// timings to `RollingTranscript`, which commits by absolute audio
/// time — committed text only grows, the tail solidifies as decodes
/// converge.
actor ParakeetPreview: EnginePreviewing {

    // MARK: - Dependencies

    /// The shared ASR manager — same weights `transcribe` uses.
    private let manager: AsrManager

    // MARK: - State

    /// Retained audio — compacted behind the frontier the transcript
    /// still re-decodes after every pass.
    private var samples: [Float] = []
    /// Absolute sample index of `samples[0]` — the compaction frontier.
    private var baseOffset = 0
    /// The commit ledger — owns every commit decision.
    private var transcript = RollingTranscript()
    /// The single decode loop — `nil` while it isn't running.
    private var drainTask: Task<Void, Never>?
    /// Set by `end()` — nothing schedules or yields past it.
    private var ended = false
    /// The last snapshot yielded — unchanged updates don't emit.
    private var lastYielded: PreviewUpdate?
    /// Decode counters for the benchmark (`tests/perf/bench.sh`).
    private(set) var stats = DecodeStats()

    /// Absolute end of the previous planned window — the start of the
    /// audio that arrived since.
    private var lastWindowEnd = 0
    /// RMS below which new audio counts as silence. Speech sits around
    /// 0.03–0.1, a quiet room near 0.001–0.005.
    private static let quietRMS: Float = 0.008

    /// The update stream — `let` so it reads off-actor like any
    /// sequence.
    nonisolated let updates: AsyncStream<PreviewUpdate>
    private let continuation: AsyncStream<PreviewUpdate>.Continuation

    // MARK: - Init

    /// Creates a session over the model set `prepare` loaded.
    /// - Parameter models: the loaded `AsrModels`.
    init(models: AsrModels) {
        manager = AsrManager(models: models)
        let (stream, continuation) = AsyncStream<PreviewUpdate>.makeStream()
        updates = stream
        self.continuation = continuation
    }

    // MARK: - Public API

    /// Feeds one captured chunk — never waits on a decode. The first
    /// chunk starts the drain loop; a running loop picks the new
    /// audio up on its next pass.
    func feed(_ chunk: [Float]) async {
        guard ended == false else { return }
        samples.append(contentsOf: chunk)
        if drainTask == nil {
            drainTask = Task { await self.drain() }
        }
    }

    /// Instant close — the pasted text comes from the whole-take
    /// `transcribe`, so no settle decode runs here; the drain is
    /// cancelled and the stream finishes.
    func end() async {
        ended = true
        drainTask?.cancel()
        drainTask = nil
        continuation.finish()
    }

    // MARK: - Private helpers

    /// The decode loop: plan a window, transcribe it as one
    /// self-contained pass, feed the word timings into the
    /// transcript, yield the snapshot when it changed, then compact
    /// the buffer. Exits when `end()` lands or no new window is due.
    private func drain() async {
        while true {
            guard ended == false, Task.isCancelled == false,
                  let window = transcript.nextWindow(end: baseOffset + samples.count)
            else { break }
            // Nothing to settle and only silence since the last pass:
            // a re-decode would return the same words, so skip it (the
            // biggest saving in pauses; the window still covers this
            // audio once speech resumes).
            let fresh = max(lastWindowEnd, window.start)
            defer { lastWindowEnd = window.end }
            if transcript.interim.isEmpty, isQuiet(from: fresh, to: window.end) {
                stats.skipped += 1
                compact()
                continue
            }
            stats.decodes += 1
            stats.windowSeconds += Double(window.end - window.start) / 16000
            // Decode the planned window with a fresh decoder state —
            // decoder state never leaks across windows.
            let slice = Array(
                samples[(window.start - baseOffset) ..< (window.end - baseOffset)]
            )
            var state = TdtDecoderState.make()
            do {
                let result = try await manager.transcribe(
                    slice, decoderState: &state
                )
                let words = buildWordTimings(
                    from: result.tokenTimings ?? []
                ).map { timing in
                    RollingTranscript.Word(
                        text: timing.word,
                        start: window.start + Int((timing.startTime * 16000).rounded()),
                        end: window.start + Int((timing.endTime * 16000).rounded())
                    )
                }
                guard ended == false else { break }
                transcript.apply(words, window: window)
                let update = PreviewUpdate(
                    committed: transcript.committed,
                    interim: transcript.interim
                )
                if update != lastYielded {
                    lastYielded = update
                    continuation.yield(update)
                }
            } catch {
                // A failed decode just continues the loop — the next
                // window wins.
            }
            compact()
        }
        drainTask = nil
    }

    /// Drops the audio the transcript no longer re-decodes so a long
    /// take can't grow the buffer without bound.
    private func compact() {
        let retained = transcript.retainedStart(end: baseOffset + samples.count)
        if retained > baseOffset {
            samples.removeFirst(retained - baseOffset)
            baseOffset = retained
        }
    }

    /// `true` when the absolute range `[start, end)` is silence.
    private func isQuiet(from start: Int, to end: Int) -> Bool {
        let lower = max(start - baseOffset, 0), upper = min(end - baseOffset, samples.count)
        guard upper > lower else { return true }
        var sum: Float = 0
        for index in lower ..< upper {
            sum += samples[index] * samples[index]
        }
        return (sum / Float(upper - lower)).squareRoot() < Self.quietRMS
    }

}

/// How much decoding a preview session did — decodes run, quiet passes
/// skipped, and the total audio re-decoded.
struct DecodeStats: Equatable, Sendable {

    var decodes = 0
    var skipped = 0
    var windowSeconds = 0.0

}
