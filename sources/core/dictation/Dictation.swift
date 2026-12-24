//
//  Dictation.swift
//  Dictation module: The visible state of a dictation — the single source the indicator renders.
//

import Foundation

/// The visible state of a dictation — the single source the indicator,
/// menu bar, and window read (`docs/ui.md` "State machine").
public enum DictationState: Equatable, Sendable {

    /// Nothing happening; no indicator on screen.
    case idle
    /// Capsule sprung in showing the hotkey hint (`800 ms` → `listening`).
    case starting
    /// Recording: app icon + live waveform + timer.
    case listening
    /// Engine is transcribing; visible for at least `600 ms`.
    case working
    /// Text was pasted at the cursor. Carries the pasted word count.
    case pasted(wordCount: Int)
    /// Paste failed but the transcript is on the clipboard.
    case copied
    /// Secure input is on — keys were not posted; the transcript is
    /// on the clipboard (`docs/edge-cases.md` secure input).
    case secureInput
    /// Recording was under the minimum utterance length.
    case tooShort
    /// Generic failure — a one-line human-readable reason.
    case error(message: String)
    /// Accessibility trust missing: transcript copied, needs manual ⌘V.
    case noPermission

}

/// Every fixed dwell/limit the coordinator owns (`docs/ui.md` timing table
/// + SPEC §3). Injected so tests can shrink them; defaults are the spec.
public struct DictationTimings: Sendable {

    /// Hotkey-hint dwell before `listening` — `800 ms`.
    public var startDwell: Duration = .milliseconds(800)
    /// Minimum `working` visibility so fast engines don't flicker — `600 ms`.
    public var workingMin: Duration = .milliseconds(200)
    /// `pasted` result dwell — `1.2 s`, an absolute deadline
    /// (hover never pauses it).
    public var pastedDwell: Duration = .milliseconds(1200)
    /// `copied` result dwell — `2.4 s`.
    public var copiedDwell: Duration = .milliseconds(2400)
    /// `tooShort` notice dwell — `1.4 s`.
    public var tooShortDwell: Duration = .milliseconds(1400)
    /// `error` notice dwell — `1.5 s`.
    public var errorDwell: Duration = .milliseconds(1500)
    /// `noPermission` notice dwell — `30 s` (needs the user).
    public var noPermissionDwell: Duration = .seconds(30)
    /// Internal recording safety stop — `60 min`, not configurable,
    /// Fine-print only (SPEC §3: no product maximum).
    public var safetyStop: Duration = .seconds(3600)
    /// Minimum utterance length — `0.5 s` of captured audio.
    public var minimumUtterance: Duration = .milliseconds(500)

    /// Extra capture after a user stop so the last word lands — only
    /// user stops get it (`docs/flows.md` post-roll).
    public var postRoll: Duration = .milliseconds(250)
    /// Poll interval for the elapsed ticker
    /// granularity is `elapsedTick`; the dwell loop's step.
    public var dwellTick: Duration = .milliseconds(50)
    /// How often `elapsed` refreshes while recording — once per second.
    public var elapsedTick: Duration = .seconds(1)

    /// The spec defaults.
    public init() {}

}

/// The one orchestrator (`docs/architecture.md` module rules).
///
/// UI modules observe the coordinator's state and call back through these
/// verbs; everything else — hotkey presses, escapes, capture, engine,
/// insertion, stats — is driven by the coordinator itself.
@MainActor
public protocol DictationCoordinating: AnyObject {

    /// Current visible state.
    var state: DictationState { get }

    /// Confirmed live-preview words so far — empty when the engine
    /// has no streaming path (`docs/ui.md` "Live transcript preview").
    var previewCommitted: String { get }
    /// Volatile live-preview words at the head.
    var previewInterim: String { get }
    /// Recording time so far (updates once per second while recording).
    var elapsed: Duration { get }
    /// Smoothed waveform bar heights from the live `LevelMeter`.
    var levelSamples: [LevelSample] { get }
    /// The app that was frontmost when recording began — the paste target.
    var targetApp: FrontmostApp? { get }
    /// Subscribes to the hotkey/escape streams. Called once at launch.
    func start()
    /// Indicator stop button — same effect as a second hotkey press.
    func requestStop()
    /// Indicator cancel button — same effect as Esc.
    func requestCancel()
    /// Dismisses a result/notice state back to idle immediately.
    func dismiss()

    /// Re-runs a kept take's transcription — never pastes; returns
    /// whether it completed (`docs/flows.md` recordings).
    func transcribeKept(id: UUID) async -> Bool

}
