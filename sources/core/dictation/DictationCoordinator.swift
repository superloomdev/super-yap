//
//  DictationCoordinator.swift
//  Dictation module: The dictation loop's state machine and sole orchestrator.
//

import Foundation
import Observation
import os

/// The dictation loop's state machine and sole orchestrator
/// (`docs/ui.md` "State machine", `docs/architecture.md` module rules).
///
/// `@MainActor @Observable`: every transition lands on the main actor so the
/// indicator animates correctly and SwiftUI observes it directly. All
/// dependencies arrive injected as protocols; all timing goes through the
/// injected `Clocking` and `DictationTimings` — no `Task.sleep`, no `Date()`.
/// Concurrency: session work is tagged with a `generation` bumped at
/// `begin`/`cancelSession`; stale continuations check the tag and drop
/// out. Routing table: `docs/ui.md` (press idle → start, starting/
/// listening → stop, working → ignored, notice → dismiss; Esc/× abort).
@MainActor
@Observable
public final class DictationCoordinator: DictationCoordinating {

    /// Fixed message shown when the mic is denied/restricted — the Home
    /// banner carries the fix path; the indicator states the problem.
    static let microphoneNeededMessage = "Microphone access is needed to dictate"

    /// Fixed message shown when no engine model is installed — the Models tab is the fix path.
    static let noModelMessage = String(
        localized: "Open Settings to download the speech recognition model"
    )

    /// Fixed message when the engine itself fails.
    static let transcriptionFailedMessage = "Transcription failed"

    /// The blocked-press message for a not-ready model — names the
    /// phase and the fix path (`docs/models.md`).
    static func blockedModelMessage(_ status: ModelStatus) -> String {
        switch status {
        case .downloading, .updating:
            String(localized: "Model is downloading")
        case .preparing:
            String(localized: "Preparing speech recognition")
        case .preparationFailed:
            String(localized: "Open Settings to retry model preparation")
        case .corrupted:
            String(localized: "Open Settings to repair the model")
        case .downloadFailed:
            String(localized: "Open Settings to retry the model download")
        case .notDownloaded, .downloaded:
            noModelMessage
        }
    }

    /// Fixed message when capture cannot start.
    static let captureFailedMessage = "Could not start recording"

    private let hotkey: any HotkeyMonitoring
    let capture: any AudioCapturing
    let engines: any EngineSelecting
    private let inserter: any TextInserting
    private let permissions: any PermissionChecking
    let stats: any StatsRecording
    private let frontmost: any FrontmostAppProviding
    let clock: any Clocking
    let timings: DictationTimings

    public internal(set) var state: DictationState = .idle
    public internal(set) var elapsed: Duration = .zero
    /// 10 ms timestamped levels, last ~2 s — the waveform's input (`docs/ui-motion.md` "Waveform").
    public internal(set) var levelSamples: [LevelSample] = []

    /// Frames emitted so far this session — `LevelSample.time` source.
    private var emittedFrames = 0
    public private(set) var targetApp: FrontmostApp?

    /// The engine resolved for the active dictation — re-selected per
    /// session so a model change in the Models tab takes effect at the
    /// next press without restarting the app.
    var activeEngine: (any TranscriptionEngine)?

    /// Invalidation tag for a dictation's async work.
    var generation = 0
    /// The take's WAV writer, open while recording (`recordings/`).
    var recordingWriter: (any RecordingWriting)?
    var recordingID: UUID?
    var recordingDate: Date?
    let logger = Logger(
        subsystem: "co.superloom.superyap", category: "dictation"
    )
    /// Recording start instant (for `elapsed` and utterance length).
    private var startedAt: Duration = .zero
    /// Confirmed live-preview words — the engine's streaming path fills them; empty when there is none.
    public private(set) var previewCommitted = ""
    /// Volatile live-preview words at the head.
    public private(set) var previewInterim = ""
    /// The live-preview session for the current dictation — `nil`
    /// until the engine builds one (or never, without a streaming path).
    var preview: (any EnginePreviewing)?

    /// Tasks that live only while recording (dwell, safety, ticker, chunks).
    var sessionTasks: [Task<Void, Never>] = []
    /// Long-lived hotkey/escape stream consumers, created once by `start()`.
    private var consumerTasks: [Task<Void, Never>] = []
    private var started = false
    /// Sound cues around a user-driven recording (`docs/flows.md`).
    private let sounds: any SoundPlaying
    let recordings: any RecordingStoring
    /// `playsSounds` lives here — read at cue time.
    private let settings: any SettingsProviding

    /// Creates the coordinator with every collaborator injected.
    /// `timings` defaults to the spec constants — tests pass a `TestClock`
    /// and may shrink dwells, but the state machine is identical either way.
    public init(
        hotkey: any HotkeyMonitoring,
        capture: any AudioCapturing,
        engines: any EngineSelecting,
        inserter: any TextInserting,
        permissions: any PermissionChecking,
        stats: any StatsRecording,
        frontmost: any FrontmostAppProviding,
        sounds: any SoundPlaying,
        recordings: any RecordingStoring,
        settings: any SettingsProviding,
        clock: any Clocking = SystemClock(),
        timings: DictationTimings = DictationTimings()
    ) {
        self.sounds = sounds
        self.recordings = recordings
        self.settings = settings
        self.hotkey = hotkey
        self.capture = capture
        self.engines = engines
        self.inserter = inserter
        self.permissions = permissions
        self.stats = stats
        self.frontmost = frontmost
        self.clock = clock
        self.timings = timings
    }

    /// Subscribes to the hotkey and escape streams (idempotent).
    public func start() {
        guard started == false else { return }
        started = true
        hotkey.start()
        consumerTasks = [
            Task { [self] in
                for await _ in hotkey.presses {
                    onPress()
                }
            },
            Task { [self] in
                for await _ in hotkey.escapes {
                    onEscape()
                }
            }
        ]
        // The tap watches the chord + Escape for the app's
        // life — a menu-open press yields even while idle.
        hotkey.escapeMonitoringEnabled = true
    }

    /// The per-session tasks: the `.starting` dwell, the 60-minute safety stop, and the elapsed timer.
    private func startSessionTasks(gen: Int) {
        // 800 ms hotkey hint → listening.
        sessionTasks.append(Task { [self] in
            try? await clock.sleep(for: timings.startDwell)
            if generation == gen, state == .starting {
                state = .listening
            }
        })
        // Internal safety stop: behaves exactly like a user stop (SPEC §3).
        sessionTasks.append(Task { [self] in
            try? await clock.sleep(for: timings.safetyStop)
            if generation == gen, state == .starting || state == .listening {
                finish()
            }
        })
        // Elapsed timer for the indicator + menu bar status line.
        sessionTasks.append(Task { [self] in
            while generation == gen, state == .starting || state == .listening {
                elapsed = clock.now() - startedAt
                try? await clock.sleep(for: timings.elapsedTick)
            }
        })
    }

    /// A second stop during post-roll is ignored (`resetToIdle` clears).
    var finishStarted = false

    /// Plays `cue` when the setting allows — read at cue time so a mid-recording toggle still lands (`docs/flows.md`).
    func playCue(_ cue: SoundCue) {
        if settings.playsSounds {
            sounds.play(cue)
        }
    }

    // MARK: - hotkey routing

    /// The press routing table from `docs/ui.md`.
    private func onPress() {
        switch state {
        case .idle:
            Task { [self] in await requestStart() }
        case .starting, .listening:
            playCue(.stop)
            finish(postRoll: true)
        case .working:
            break
        case .pasted, .copied, .tooShort, .error, .noPermission, .secureInput:
            // A press during a result/notice dwell means "dictate
            // now" — the outcome already landed, so reset and begin
            // immediately instead of dropping the press (founder
            // review: hotkey lost during the exit animation).
            dismiss()
            Task { [self] in await requestStart() }
        }
    }

    /// Esc cancels while recording — and, when `escapeCancels` is on,
    /// during `working` too (`docs/flows.md` Esc). Off: ignored.
    private func onEscape() {
        guard settings.escapeCancels, state == .starting || state == .listening || state == .working else { return }
        cancelSession()
    }

    // MARK: - dictation flow

    /// Serializes `begin` — no overlapping sessions while `.idle`.
    private var beginInFlight = false

    /// Mic → Accessibility → model-readiness preflight; nil = notice shown.
    private func preflight() async -> (any TranscriptionEngine)? {
        if permissions.microphone != .granted {
            let granted = await permissions.requestMicrophone()
            guard granted else {
                showNotice(.error(message: Self.microphoneNeededMessage), gen: generation)
                return nil
            }
        }
        if permissions.accessibility != .trusted {
            // `.noPermission` is post-copy text — preflight nothing was
            // copied, so name the fix instead.
            showNotice(
                .error(
                    message: String(
                        localized: "Allow Accessibility in Settings to dictate"
                    )
                ),
                gen: generation
            )
            return nil
        }
        let model = engines.defaultModel()
        let readiness = engines.readiness(of: model)
        // A press before readiness reports the blocker — it never
        // starts audio, never queues a take for later, and never kicks
        // a load or download itself (`docs/models.md`).
        guard readiness == .downloaded,
              let engine = try? engines.engine(for: model)
        else {
            showNotice(.error(message: Self.blockedModelMessage(readiness)), gen: generation)
            return nil
        }
        return engine
    }

    /// Pre-flight checks, then recording + the `starting` dwell.
    func begin() async {
        // Gate before any side effect — a duplicate direct start
        // must be non-mutating.
        guard state == .idle, beginInFlight == false else { return }
        beginInFlight = true
        defer { beginInFlight = false }
        // Re-install the tap — a failed install at launch (AX granted
        // later) must recover, or menu-open presses die permanently.
        hotkey.escapeMonitoringEnabled = true
        permissions.recheck()
        guard let engine = await preflight() else { return }
        // Segmentation fallback wraps the engine — long recordings
        // keep their transcript even when one shot fails (flows.md).
        activeEngine = ResilientTranscriber(engine: engine)
        do {
            try capture.start()
        } catch AudioCaptureError.noInputDevice {
            showNotice(
                .error(
                    message: String(
                        localized: "No microphone input device. Check Sound settings."
                    )
                ),
                gen: generation
            )
            return
        } catch {
            logger.error("capture start failed: \(error, privacy: .private)")
            showNotice(.error(message: Self.captureFailedMessage), gen: generation)
            return
        }
        generation += 1
        let gen = generation
        targetApp = frontmost.frontmostApp()
        trackFrontmostApp(gen: gen)
        levelSamples = []
        emittedFrames = 0
        elapsed = .zero
        startedAt = clock.now()
        state = .starting
        if settings.keepsRecordingsUntilTranscribed {
            let id = UUID()
            recordingID = id
            recordingDate = Date()
            recordingWriter = try? recordings.begin(id: id, date: Date())
        }

        startSessionTasks(gen: gen)
        previewCommitted = ""
        previewInterim = ""
        startPreviewTask(engine: engine, gen: gen)
        // Live waveform levels from converted chunks.
        startChunkConsumerTask(gen: gen)
    }

    /// Live preview: the engine's streaming session mirrors the take
    /// into `previewCommitted` + `previewInterim` (`docs/ui.md`). `nil` sessions are a no-op — the tail keeps drawing.
    private func startPreviewTask(engine: any TranscriptionEngine, gen: Int) {
        sessionTasks.append(Task { [self] in
            guard let session = await engine.makePreview(), generation == gen
            else { return }
            preview = session
            for await update in session.updates {
                if generation != gen {
                    break
                }
                previewCommitted = update.committed
                previewInterim = update.interim
            }
        })
    }

    /// User stop (press, stop button, or safety stop): end capture and run
    /// working → result. Synchronous part runs inline; the async tail is a
    /// session task.
    /// Transcribe → record stats → insert → enforce `workingMin` → result.
    private func finishAsync(
        workingStart: Duration, samples: [Float], gen: Int,
        destination: PasteDestination
    ) async {
        var result: DictationState
        do {
            guard let engine = activeEngine else {
                throw TranscriptionError.notPrepared
            }
            // Readiness was a press-time gate: the engine is already
            // loaded — never load or download in the live stop path
            // (`docs/models.md`).
            let transcript = try await Self.transcribeLimited(
                engine: engine, clock: clock, samples: samples,
                limit: Self.transcribeLimit(samples: samples.count)
            )
            guard let insertion = await recordAndInsert(
                transcript, gen: gen, destination: destination
            ) else { return }
            result = Self.state(
                for: insertion,
                wordCount: transcript.wordCount,
                permissions: permissions
            )
            recordingSucceeded()
        } catch {
            logger.error("dictation pipeline failed: \(error, privacy: .private)")
            result = .error(message: recordingFailedMessage())
        }

        // `working` stays visible at least `workingMin` — a fast engine
        // must not flicker the indicator (docs/ui.md).
        let worked = clock.now() - workingStart
        if worked < timings.workingMin {
            try? await clock.sleep(for: timings.workingMin - worked)
        }
        guard generation == gen, state == .working else { return }
        showNotice(result, gen: gen)

        await sendReturnAfterPaste(result, gen: gen, destination: destination)
    }

    // MARK: - dwell handling

    /// Sets a result/notice state and schedules the return to idle.
    /// `.pasted` carries its word count — supplied by `finishAsync` via
    /// `showNotice(result:gen:)`. The dwell deadline is absolute
    /// (`docs/ui-motion.md`).
    private func showNotice(_ newState: DictationState, gen: Int) {
        state = newState
        let dwell: Duration
        switch newState {
        case .pasted: dwell = timings.pastedDwell
        case .copied: dwell = timings.copiedDwell
        case .secureInput: dwell = timings.copiedDwell
        case .tooShort: dwell = timings.tooShortDwell
        case .error: dwell = timings.errorDwell
        case .noPermission: dwell = timings.noPermissionDwell
        default: return
        }
        sessionTasks.append(Task { [self] in
            await dwellLoop(dwell, gen: gen)
            guard generation == gen, Self.isNotice(state) else { return }
            resetToIdle()
        })
    }

    /// Waits until `duration` has elapsed, then returns — the deadline is
    /// the indicator is hovered the deadline is pushed out — the countdown
    /// holds while hovered and restarts on mouse-out (docs/ui.md — the
    /// absolute. Absolute deadlines keep this exact
    /// under a jumped clock (safety-stop advances, `TestClock`) where a
    /// relative re-sleep could miss its advance.
    private func dwellLoop(_ duration: Duration, gen: Int) async {
        let exitAt = clock.now() + duration
        while true {
            if Task.isCancelled || generation != gen || state == .idle {
                return
            }
            if clock.now() >= exitAt {
                return
            }
            try? await clock.sleep(for: exitAt - clock.now())
        }
    }

    /// The pill icon follows the frontmost app live while recording;
    /// dead generations return immediately.
    private func trackFrontmostApp(gen: Int) {
        sessionTasks.append(Task { [self] in
            for await app in frontmost.activations {
                guard generation == gen, Task.isCancelled == false else { return }
                targetApp = app
            }
        })
    }

}

extension DictationCoordinator {

    /// The start cue fires on the first real audio chunk.
    func cueOnFirstAudio(_ chunk: AudioChunk) {
        guard emittedFrames == 0, chunk.samples.isEmpty == false else { return }
        playCue(.start)
    }

    /// "Press Return after pasting" — real paste only, 80 ms later.
    /// A cancelled/newer session or a result that was already replaced
    /// must never get a late Return.
    func sendReturnAfterPaste(
        _ result: DictationState, gen: Int, destination: PasteDestination
    ) async {
        guard case .pasted = result, settings.pressReturnAfterPaste else { return }
        try? await clock.sleep(for: .milliseconds(80))
        guard Task.isCancelled == false,
              generation == gen, state == result
        else { return }
        await inserter.pressReturn(destination: destination)
    }

    func recordAndInsert(
        _ transcript: Transcript, gen: Int, destination: PasteDestination
    ) async -> InsertionResult? {
        guard generation == gen else {
            // Esc during Transcribing: the take stays in History, no
            // paste (`docs/flows.md` Esc).
            if transcript.text.isEmpty == false {
                stats.record(text: transcript.text, wordCount: transcript.wordCount)
            }
            return nil
        }
        stats.record(text: transcript.text, wordCount: transcript.wordCount)
        return await inserter.insert(
            text: transcript.text, destination: destination
        )
    }

    func startChunkConsumerTask(gen: Int) {
        sessionTasks.append(Task { [self] in
            for await chunk in capture.chunks {
                if generation != gen {
                    break
                }
                cueOnFirstAudio(chunk)
                if let writer = recordingWriter {
                    try? writer.append(chunk.samples)
                }
                await preview?.feed(chunk.samples)
                let batch = LevelMeter.samples(
                    from: chunk, sinceFrames: emittedFrames
                )
                emittedFrames += chunk.samples.count
                levelSamples.append(contentsOf: batch)
                if levelSamples.count > 200 {
                    levelSamples.removeFirst(levelSamples.count - 200)
                }
            }
        })
    }

    func finish(postRoll: Bool = false) {
        guard state == .starting || state == .listening,
              finishStarted == false
        else { return }
        finishStarted = true
        // The paste target is latched ONCE at stop — before any
        // post-roll sleep — so transcription time cannot shift it onto
        // whatever app happens to be frontmost at paste time.
        let destination = PasteDestination.captured(frontmost.frontmostApp())
        if postRoll, timings.postRoll > .zero {
            let gen = generation
            sessionTasks.append(Task { [self] in
                try? await clock.sleep(for: timings.postRoll)
                guard generation == gen else { return }
                completeFinish(destination: destination)
            })
            return
        }
        completeFinish(destination: destination)
    }

    func completeFinish(destination: PasteDestination) {
        guard state == .starting || state == .listening else { return }
        // The pasted text comes from the whole-take transcribe, not
        // the preview — close it.
        let session = preview
        preview = nil
        Task { await session?.end() }
        let gen = generation
        let workingStart = clock.now()
        state = .working
        let samples = capture.stop()
        closeRecordingWriter()
        endSessionTasks()

        // SPEC §3: minimum utterance measured in *captured* audio, not wall
        // time — a starved tap yields few samples and is honestly too short.
        guard samples.count >= Self.minimumSampleCount(timings) else {
            deleteRecording()
            // A capture that ran long enough but produced nothing is a
            // broken stream, not a short press — name it honestly.
            if elapsed >= .seconds(2) {
                showNotice(
                    .error(message: "No audio was captured"), gen: gen
                )
                return
            }
            showNotice(.tooShort, gen: gen)
            return
        }

        sessionTasks.append(Task { [self] in
            await finishAsync(
                workingStart: workingStart, samples: samples, gen: gen,
                destination: destination
            )
        })
    }

}
