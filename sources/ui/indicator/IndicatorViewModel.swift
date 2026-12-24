//
//  IndicatorViewModel.swift
//  Indicator module: The indicator's decision layer — every piece of `docs/ui.md` "The.
//

import AppKit
import Observation

/// The indicator's decision layer — every piece of `docs/ui.md` "The
/// indicator" that is a function of coordinator state, settings, and the
/// reduce-motion preference.
///
/// All view state is derived: the only stored value is `hovered`, set by
/// `IndicatorPanel`'s tracking area. Every computed property re-reads its
/// inputs so the panel can re-render on any change.
///
/// `import AppKit` here is deliberate and minimal: `appIcon` passes an
/// `NSImage` straight through to the panel (this is the AppKit-bound
/// module). No other AppKit type is touched — no views, no panels.
@MainActor
@Observable
public final class IndicatorViewModel {

    private let dictation: any DictationCoordinating
    private let settings: any SettingsProviding
    private let reduceMotion: any ReduceMotionChecking
    private let announcer: any AccessibilityAnnouncing

    /// Whether the cursor is over the capsule — set by
    /// `IndicatorPanel`'s tracking area.
    ///
    /// Whether the cursor is over the capsule — drives the listening
    /// stop/cancel controls (`docs/ui.md`). Exit deadlines are absolute:
    /// hover never pauses them (`docs/ui-motion.md`).
    public var hovered = false

    /// `prefers-reduced-motion`, read live through the injected seam —
    /// the panel feeds it to `WaveformView` and `TranscribingDots`.
    public var shouldReduceMotion: Bool {
        reduceMotion.shouldReduceMotion
    }

    /// What the band shows while listening (`docs/ui.md` "Contents
    /// while listening") — the persisted Style setting, read live so a
    /// change applies to the next dictation (decision 0008).
    public var style: IndicatorStyle {
        settings.indicatorStyle
    }

    /// Creates the view model with every input injected as a protocol.
    /// - Parameters:
    ///   - dictation: the coordinator's visible state and verbs.
    ///   - settings: indicator placement (`top` / `bottom` / `hidden`).
    ///   - reduceMotion: the `prefers-reduced-motion` seam.
    ///   - announcer: the VoiceOver announcement seam.
    public init(
        dictation: any DictationCoordinating,
        settings: any SettingsProviding,
        reduceMotion: any ReduceMotionChecking,
        announcer: any AccessibilityAnnouncing,
    ) {
        self.dictation = dictation
        self.settings = settings
        self.reduceMotion = reduceMotion
        self.announcer = announcer
    }

    // MARK: - visibility & placement

    /// True while a dictation is in any non-idle state and placement is
    /// not `hidden` — the indicator exists only during dictation.
    public var isVisible: Bool {
        dictation.state != .idle && settings.indicatorPlacement != .hidden
    }

    /// Anchored top-center (`true`) or bottom-center (`false`) of the
    /// focused screen. Meaningless while `isVisible` is false.
    public var anchoredToTop: Bool {
        settings.indicatorPlacement == .top
    }

    /// Distance between the capsule and the screen edge — 8 pt.
    public var edgeInset: CGFloat {
        8
    }

    // MARK: - content

    /// The rendered model for the current state (`docs/ui.md` "State
    /// visuals"). `.idle` yields a placeholder hint — the indicator is
    /// invisible then, so the value is never rendered.
    public var content: IndicatorContent {
        switch dictation.state {
        // `idle` never renders (the panel is hidden); `starting` shows
        // the listening strip immediately — no hint.
        case .idle, .starting, .listening:
            .listening
        case .working:
            .working
        case let .pasted(wordCount):
            .result(
                icon: .checkmark,
                text: String(localized: "Pasted · \(wordCount) \(wordCount == 1 ? "word" : "words")"),
                style: .green
            )
        case .copied:
            .result(icon: .checkmark, text: String(localized: "Copied · press ⌘V"), style: .green)
        case .secureInput:
            .result(
                icon: .checkmark,
                text: secureInputMessage,
                style: .green
            )
        case .tooShort:
            .result(icon: .xmark, text: String(localized: "Too short"), style: .amber)
        case let .error(message):
            // Pill messages never end with a period (`docs/copy.md`).
            .result(
                icon: .xmark,
                text: message.hasSuffix(".") ? String(message.dropLast()) : message,
                style: .amber
            )
        case .noPermission:
            .noPermission
        }
    }

    /// Whether the `noPermission` "Open System Settings" button renders.
    public var showsSettingsButton: Bool {
        dictation.state == .noPermission
    }

    /// The two small round buttons (stop / cancel) appear while hovering
    /// — and only while recording, per `docs/ui.md`.
    public var showsHoverControls: Bool {
        hovered && dictation.state == .listening
    }

    /// Finalized words of the live transcript preview — solid text at
    /// the tail zone. Fed by the dictation engine's streaming path.
    public var previewCommitted: String {
        dictation.previewCommitted
    }

    /// Words still being recognized — drawn dimmer beside the
    /// committed text. Same feed as `previewCommitted`.
    public var previewInterim: String {
        dictation.previewInterim
    }

    /// Whether the live transcript replaces the tail: Style is Live
    /// words and we're listening — the zone starts empty and fills as
    /// the stream lands, never a waveform first.
    public var showsLiveWords: Bool {
        style == .liveWords && content == .listening
    }

    /// The blocked-paste result line — the sample previews the
    /// past-tense cause, production describes the live condition.
    private var secureInputMessage: String {
        #if SY_SAMPLE
            String(localized: "Secure Input blocked paste · press ⌘V")
        #else
            String(localized: "Secure input is on · press ⌘V")
        #endif
    }

    /// The last announced label — dedup so a re-render of the same
    /// result never re-announces.
    private var announcedText: String?

    /// Announces the current result/notice label to VoiceOver, once per
    /// distinct text — called from `updateContents()` after the state
    /// switch (`docs/platform/native-ui.md` "Accessibility"). Listening
    /// and working states announce nothing: the user started dictation
    /// and knows it is running.
    public func announceContentIfNeeded() {
        let text: String? = switch content {
        case let .result(_, text, _):
            text
        case .noPermission:
            String(localized: "Copied · press ⌘V. Open Settings")
        case .listening, .working:
            nil
        }
        guard text != announcedText else { return }
        announcedText = text
        if let text {
            announcer.announce(text)
        }
    }

    /// What `applyState()` keys on — re-render only when something the
    /// user can see changed; level pushes and timer ticks do not
    /// re-layout (`docs/ui-motion.md` "Performance rules").
    public struct RenderSignature: Equatable {

        let isVisible: Bool
        let content: IndicatorContent
        let width: CGFloat
        let height: CGFloat
        let targetApp: FrontmostApp?
        let anchoredToTop: Bool

    }

    /// The current render signature — compare-and-render gate.
    public var renderSignature: RenderSignature {
        RenderSignature(
            isVisible: isVisible,
            content: content,
            width: width,
            height: height,
            targetApp: dictation.targetApp,
            anchoredToTop: anchoredToTop,
        )
    }

    // MARK: - geometry

    /// Dock width — 280 for every style so the pill never resizes
    /// during a session (`docs/ui.md` widths table). Shared with the
    /// sample's launcher, which seeds from the head's x in this dock.
    public static let dockWidth: CGFloat = 280

    /// Dock width — `Self.dockWidth` for every style.
    public var width: CGFloat {
        Self.dockWidth
    }

    /// Dock height — 34 pt, except an amber notice whose rendered text
    /// needs a second line, which carries a taller band at 60 pt
    /// (`docs/ui.md`).
    public var height: CGFloat {
        if case let .result(.xmark, text, _) = content {
            return NoticeLayout.height(for: text, dockWidth: width)
        }
        return DockLayout.size.height
    }

    // MARK: - animation

    /// The one spring's response — 0.34 s (`docs/ui.md` "Animation").
    public var springDuration: Double {
        0.34
    }

    /// The one spring's bounce — 0.22.
    public var springBounce: Double {
        0.22
    }

    /// Whether geometry changes animate with the spring. Under
    /// `prefers-reduced-motion` the spring snaps and transitions
    /// crossfade instead.
    public var usesSpring: Bool {
        reduceMotion.shouldReduceMotion == false
    }

    // MARK: - recording-row data (panel passthroughs)

    /// Elapsed recording time formatted `m:ss` for the timer label.
    public var timerText: String {
        Self.format(elapsed: dictation.elapsed)
    }

    /// Smoothed waveform bar heights (0…1) straight from the
    /// coordinator's `LevelMeter`.
    /// Timestamped 10 ms levels — the panel ingests the tail it has
    /// not seen yet (`docs/ui-motion.md` "Waveform").
    public var levelSamples: [LevelSample] {
        dictation.levelSamples
    }

    /// Icon of the app that will receive the paste — pure passthrough
    /// of the `targetApp` snapshot, `nil` when the system had none.
    public var appIcon: NSImage? {
        dictation.targetApp?.icon
    }

    /// Formats a duration as `m:ss` for the timer label — truncates
    /// sub-second precision, clamps negatives to zero.
    public static func format(elapsed: Duration) -> String {
        let total = max(0, elapsed.components.seconds)
        return String(format: "%ld:%02ld", total / 60, total % 60)
    }

    // MARK: - verbs (coordinator passthroughs)

    /// Stop button — same effect as a second hotkey press.
    public func stop() {
        dictation.requestStop()
    }

    /// Cancel button — same effect as Esc.
    public func cancel() {
        dictation.requestCancel()
    }

    /// Dismiss a result/notice state — the capsule's click-to-dismiss.
    /// The coordinator ignores it outside notice states.
    public func dismiss() {
        dictation.dismiss()
    }

}
