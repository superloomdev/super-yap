//
//  SampleServices.swift
//  Sample module: Provides sample data and services.
//

import AppKit
import KeyboardShortcuts
import Observation

/// Sample-mode settings — in-memory, no disk writes. `@Observable`
/// so the launcher and menu badge track writes from any surface.
@Observable
final class SampleSettings: SettingsProviding, @unchecked Sendable {

    /// The indicator's edge — the real Settings row and the controls'
    /// picker both write here.
    var indicatorPlacement: IndicatorPlacement = .top
    var indicatorStyle: IndicatorStyle = .liveWords
    var showsFloatingMicButton = false
    var leaveTranscriptOnClipboard = false
    var launchAtLogin = false
    var playsSounds = true
    var escapeCancels = true
    var pressReturnAfterPaste = false
    var keepsRecordingsUntilTranscribed = true
    var activeModelID: String?
    var hasCompletedOnboarding = true
    var hotkeyShortcut: Data?
    var microphonePromptedBefore = false
    var accessibilityPromptedBefore = false

    func resetToDefaults() {
        indicatorPlacement = .bottom
        indicatorStyle = .liveWords
        leaveTranscriptOnClipboard = false
        launchAtLogin = false
        playsSounds = true
        escapeCancels = true
        pressReturnAfterPaste = false
        keepsRecordingsUntilTranscribed = true
        showsFloatingMicButton = false
        hotkeyShortcut = nil
    }

}

/// Mutable permission values — the controls flip them live.
final class SamplePermissions: PermissionChecking {

    var microphone: MicrophonePermission = .granted
    var accessibility: AccessibilityPermission = .trusted
    private(set) var microphoneRequestedOnce = false
    private(set) var accessibilityPromptCount = 0

    func requestMicrophone() async -> Bool {
        microphoneRequestedOnce = true
        return microphone == .granted
    }

    func resolve(_ kind: PermissionKind) async {
        if kind == .accessibility {
            accessibilityPromptCount += 1
        }
    }

    func recheck() {}

    func openSystemSettings(for _: PermissionKind) {}

}

/// Hotkey streams the controls drive by hand.
final class SampleHotkey: HotkeyMonitoring {

    private var pressContinuation: AsyncStream<Void>.Continuation?
    private var escapeContinuation: AsyncStream<Void>.Continuation?
    private var pressStorage: AsyncStream<Void>?
    private var escapeStorage: AsyncStream<Void>?

    var presses: AsyncStream<Void> {
        if let pressStorage {
            return pressStorage
        }
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        pressContinuation = continuation
        pressStorage = stream
        return stream
    }

    var escapes: AsyncStream<Void> {
        if let escapeStorage {
            return escapeStorage
        }
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        escapeContinuation = continuation
        escapeStorage = stream
        return stream
    }

    var escapeMonitoringEnabled = false
    var menuOpen = false
    var menuTrackingCancel: (() -> Void)?
    var shortcutDescription = "⌥ Space"
    var currentShortcut: KeyboardShortcuts.Shortcut? = .toggleDefault

    func start() {}
    func stop() {}
    func set(shortcutData _: Data) {}
    func resetShortcut() {}

    /// Feeds one toggle press into the stream — controls call this.
    func firePress() {
        pressContinuation?.yield()
    }

    /// Feeds one Escape press into the stream.
    func fireEscape() {
        escapeContinuation?.yield()
    }

}

/// Chunks the controls feed — synthetic speech-like audio.
final class SampleCapture: AudioCapturing, @unchecked Sendable {

    private var streamPair = AsyncStream.makeStream(of: AudioChunk.self)
    private var captured: [Float] = []
    /// When `start()` ran — the engine's real first-buffer delay (~250
    /// ms) is reproduced by holding early chunks until then.
    private var startedAt: Date?
    /// Chunks received inside the first-buffer window, replayed at once
    /// when it elapses — the engine delivers the backlog on its first
    /// callback.
    private var early: [AudioChunk] = []

    var chunks: AsyncStream<AudioChunk> {
        streamPair.stream
    }

    func start() throws(AudioCaptureError) {
        captured = []
        startedAt = Date()
        early = []
        // A fresh stream per session — an `AsyncStream` iterates once.
        streamPair = AsyncStream.makeStream(of: AudioChunk.self)
    }

    func stop() -> [Float] {
        streamPair.continuation.finish()
        return captured
    }

    /// Pushes a chunk of PCM — `samples` count decides duration. Chunks
    /// arriving inside the first 250 ms buffer and flush together, the
    /// way a real engine's first callback does.
    func feed(_ samples: [Float], rms: Float = 0.4) {
        captured.append(contentsOf: samples)
        let chunk = AudioChunk(samples: samples, rms: rms)
        if let startedAt, Date().timeIntervalSince(startedAt) < 0.25 {
            early.append(chunk)
            return
        }
        for pending in early {
            streamPair.continuation.yield(pending)
        }
        early = []
        streamPair.continuation.yield(chunk)
    }

}

/// One canned-transcript engine — status flippable for the controls.
final class SampleEngine: TranscriptionEngine, @unchecked Sendable {

    let id = "parakeet-v3"
    let displayName = "Parakeet v3"
    var status: ModelStatus = .downloaded
    var transcript = "the quick brown fox jumps over the lazy dog"
    var shouldFail = false

    var isLoaded: Bool {
        get async { true }
    }

    func prepare(progress _: @Sendable (Double) -> Void) async throws(TranscriptionError) {}

    func transcribe(_: [Float]) async throws(TranscriptionError) -> Transcript {
        if shouldFail {
            throw TranscriptionError.transcriptionFailed(reason: "sample failure")
        }
        return Transcript(text: transcript)
    }

    /// The sample previews through the real pipeline — the simulated
    /// session feeds words on feed ticks, same cadence as before.
    func makePreview() async -> (any EnginePreviewing)? {
        SamplePreview()
    }

}

/// The sample's simulated live-preview session — emits a word every
/// few feed ticks so the marquee marches through the real pipeline
/// (`decision 0007`: sample-first).
final class SamplePreview: EnginePreviewing, @unchecked Sendable {

    /// Words the simulated stream cycles through — committed words
    /// accumulate, the newest one stays in-flight.
    private let words =
        "the quick brown fox jumps over the lazy dog every morning"
            .split(separator: " ").map(String.init)
    private var index = 0
    private var tick = 0

    private(set) var updates: AsyncStream<PreviewUpdate>
    private let continuation: AsyncStream<PreviewUpdate>.Continuation

    init() {
        let (stream, continuation) = AsyncStream<PreviewUpdate>.makeStream()
        updates = stream
        self.continuation = continuation
    }

    /// One word per ~0.5 s of synthetic speech — the real engine emits
    /// partials on its own clock; the sample approximates it by feed
    /// ticks.
    func feed(_ samples: [Float]) async {
        let energy = samples.reduce(0 as Float) { $0 + $1 * $1 }
            / Float(max(1, samples.count))
        guard energy.squareRoot() > 0.02 else { return }
        tick += 1
        guard tick % 6 == 0 else { return }
        let count = index % words.count + 1
        continuation.yield(
            PreviewUpdate(
                committed: words.prefix(count - 1).joined(separator: " "),
                interim: words[count - 1]
            )
        )
        index += 1
    }

}

enum SampleError: Error {

    case transcription

}

/// `EngineSelecting` over a single sample engine.
final class SampleSelector: EngineSelecting {

    let engine = SampleEngine()
    private let descriptor = ModelDescriptor(
        id: "parakeet-v3", engine: .parakeet, displayName: "Parakeet v3",
        sizeBytes: 503_316_480, version: "3", url: nil, sha256: nil,
        isDefault: true, approximateSizeText: "480 MB"
    )

    func engine(for _: ModelDescriptor) throws -> any TranscriptionEngine {
        engine
    }

    func defaultModel() -> ModelDescriptor {
        descriptor
    }

}

/// `ModelManaging` the controls flip — one catalog row, all verbs no-ops.
final class SampleModelStore: ModelManaging, @unchecked Sendable {

    var statuses: [String: ModelStatus] = ["parakeet-v3": .downloaded]
    let installRoot = URL(fileURLWithPath: "/tmp/super-yap-sample")

    private let descriptor = ModelDescriptor(
        id: "parakeet-v3", engine: .parakeet, displayName: "Parakeet v3",
        sizeBytes: 503_316_480, version: "3", url: nil, sha256: nil,
        isDefault: true, approximateSizeText: "480 MB"
    )

    var activeModel: ModelDescriptor? {
        descriptor
    }

    func status(of _: ModelDescriptor) -> ModelStatus {
        statuses["parakeet-v3"] ?? .notDownloaded
    }

    func installedVersion(of _: ModelDescriptor) -> String? {
        "3"
    }

    func download(_: ModelDescriptor) async throws {}
    func cancel(_: ModelDescriptor) {}
    /// The sample's `.preparing` is the local engine load — no Cancel
    /// affordance; only an in-flight transfer can be cancelled.
    func canCancelDownload(_ model: ModelDescriptor) -> Bool {
        switch status(of: model) {
        case .downloading, .updating:
            true
        default:
            false
        }
    }

    func retryPreparation(_: ModelDescriptor) {}
    func verify(_: ModelDescriptor) -> ModelStatus {
        statuses["parakeet-v3"] ?? .downloaded
    }

    func repair(_: ModelDescriptor) async throws {}
    func redownload(_: ModelDescriptor) async throws {}
    func delete(_: ModelDescriptor) throws(ModelStoreError) {}
    func setActive(_: ModelDescriptor) {}
    func fileURL(for _: ModelDescriptor) -> URL {
        installRoot
    }

    func refreshStatuses() {}

}

/// Seven believable utterances + stats.
final class SampleStats: StatsRecording, @unchecked Sendable {

    /// Kept-take ids scripted in `recent` — `keptOutcomes` drives the
    /// ScriptedDictation result for each.
    static let keptFailedID = UUID()
    static let keptRecoveredID = UUID()

    var recent: [Utterance] = []
    private var summaryValue: StatsSummary

    init() {
        let now = Date()
        recent = [
            Utterance(id: UUID(), text: "The sky is clear today.", wordCount: 5, date: now.addingTimeInterval(-120)),
            Utterance(id: UUID(), text: "This is a sample sentence.", wordCount: 5, date: now.addingTimeInterval(-3600)),
            Utterance(id: UUID(), text: "The room is quiet.", wordCount: 4, date: now.addingTimeInterval(-7200)),
            Utterance(id: UUID(), text: "A short note for later.", wordCount: 5, date: now.addingTimeInterval(-28800)),
            Utterance(id: UUID(), text: "The trail follows the river.", wordCount: 5, date: now.addingTimeInterval(-86400)),
            Utterance(id: UUID(), text: "The sun is up.", wordCount: 4, date: now.addingTimeInterval(-172_800)),
            Utterance(id: UUID(), text: "The page is ready.", wordCount: 4, date: now.addingTimeInterval(-259_200)),
            Utterance(
                id: Self.keptFailedID, text: "", wordCount: 0,
                date: now.addingTimeInterval(-300),
                audio: .failed, duration: .seconds(42)
            ),
            Utterance(
                id: Self.keptRecoveredID, text: "", wordCount: 0,
                date: now.addingTimeInterval(-5400),
                audio: .recovered, duration: .seconds(70)
            )
        ].sorted { $0.date > $1.date }
        summaryValue = StatsSummary(
            todayWords: 12, last7DaysWords: 41, totalWords: 1862
        )
    }

    func record(text _: String, wordCount _: Int) {}
    func recordFailed(id _: UUID, date _: Date, duration _: Duration) -> [UUID] {
        []
    }

    func recordRecovered(id _: UUID, date _: Date, duration _: Duration) -> [UUID] {
        []
    }

    func complete(id: UUID, text: String, wordCount: Int) {
        guard let index = recent.firstIndex(where: { $0.id == id }) else { return }
        recent[index] = Utterance(id: id, text: text, wordCount: wordCount, date: recent[index].date)
    }

    func remove(id: UUID) {
        recent.removeAll { $0.id == id }
    }

    func summary() -> StatsSummary {
        summaryValue
    }

    func clearRecent() {
        recent = []
    }

    func resetStats() {
        summaryValue = StatsSummary()
    }

}

/// In-memory pasteboard.
final class SamplePasteboard: PasteboardAccessing, @unchecked Sendable {

    private(set) var writtenText = ""

    private(set) var changeCount = 0

    func snapshot() -> PasteboardSnapshot {
        PasteboardSnapshot()
    }

    func write(text: String) {
        writtenText = text
        changeCount += 1
    }

    func restore(_: PasteboardSnapshot) {
        changeCount += 1
    }

}

/// Inserter — mode driven by the controls.
final class SampleInserter: TextInserting {

    var copiesOnly = false
    /// Simulates "the dictation's target app left focus": the captured
    /// destination never matches, so the paste is refused.
    var targetChanged = false

    func insert(text _: String, destination: PasteDestination) async -> InsertionResult {
        if copiesOnly { return .copiedOnly }
        if targetChanged, destination != .current {
            return .failed(.targetChanged)
        }
        return .pasted
    }

    func pressReturn(destination _: PasteDestination) async {}

}

/// Always reports the same believable frontmost app.
/// Language choice — a trivial in-memory list for the sample.
final class SampleAppLanguage: AppLanguageControlling {

    let available = ["en", "fr", "de"]
    var selected: String?
    var systemResolved = "en"
    var systemIsSupported = true

    func select(_ code: String?) {
        selected = code
    }

}

/// Always reports the same believable frontmost app.
final class SampleFrontmost: FrontmostAppProviding, @unchecked Sendable {

    var result = FrontmostApp(
        bundleID: "com.apple.TextEdit", name: "TextEdit",
        icon: NSWorkspace.shared.icon(forFile: "/System/Applications/TextEdit.app")
    )

    func frontmostApp() -> FrontmostApp? {
        result
    }

    var activations: AsyncStream<FrontmostApp?> {
        .init { _ in }
    }

}

/// No-op launch-at-login.
final class SampleLaunchAtLogin: LaunchAtLoginControlling, @unchecked Sendable {

    var isEnabled = false
    func set(_ enabled: Bool) throws(LaunchAtLoginError) {
        isEnabled = enabled
    }

}

/// Opens the sample window — controls use it for onboarding.
final class SampleWindowProxy: WindowOpening {

    var target: (any WindowOpening)?

    func open(tab: WindowTab) {
        target?.open(tab: tab)
    }

}

/// No-op quitter/policy/activation seams.
final class SampleQuitter: ApplicationQuitting {

    func terminate() {}

}

final class SampleActivationPolicy: ActivationPolicyControlling {

    func setDockVisible(_: Bool) {}

}

final class SampleReduceMotion: ReduceMotionChecking, @unchecked Sendable {

    var shouldReduceMotion = false

}

/// Frozen `SystemInfoProviding` for release captures — the Overview's
/// Runs-on row must not leak the capture Mac's real chip/memory/OS.
struct SampleSystemInfo: SystemInfoProviding {

    let info = SystemInfo(chip: "Apple M1", memory: "16 GB", macOS: "26.0")

    func appMemoryFootprint() -> UInt64 {
        128 * 1024 * 1024
    }

}

/// Inert `AppResetting` for the sample — the buttons record but do
/// nothing.
final class SampleAppReset: AppResetting, @unchecked Sendable {

    private(set) var calls: [String] = []
    func deleteDataFolder() throws(AppDataError) {
        calls.append("deleteDataFolder")
    }

    func clearDefaults() throws(AppDataError) {
        calls.append("clearDefaults")
    }

    func resetPermissions() throws(AppDataError) {
        calls.append("resetPermissions")
    }

    func trashApp() throws(AppDataError) {
        calls.append("trashApp")
    }

    func relaunch() throws(AppDataError) {
        calls.append("relaunch")
    }

}
