//
//  Indicator.swift
//  Indicator module: Indicator contracts, `DockLayout` geometry, and `ResultGlyph`/`ResultStyle`.
//

import AppKit

/// Seam over `NSWorkspace.accessibilityDisplayShouldReduceMotion` so the
/// view model's animation decisions are testable without touching the OS
/// (same pattern as `HotkeyBackend` / `LaunchAtLoginBackend`).
public protocol ReduceMotionChecking: Sendable {

    /// Whether the user asked macOS to minimize animation.
    var shouldReduceMotion: Bool { get }

}

/// The real `ReduceMotionChecking`, reading `NSWorkspace` live so a change
/// in System Settings applies to the next animation.
public struct ReduceMotion: ReduceMotionChecking {

    /// Creates the system-backed checker.
    public init() {}

    public var shouldReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

}

/// Leading glyph of a `.result` content row (`docs/ui.md` state visuals).
public enum ResultGlyph: Equatable, Sendable {

    /// No leading glyph — text carries the whole message.
    case none
    /// Green check for a successful paste or copy.
    case checkmark
    /// Amber mark for errors and notices (`tooShort`, `error`) —
    /// matches the amber message text.
    case xmark

}

/// Text color treatment of a `.result` content row (`docs/ui.md`).
public enum ResultStyle: Equatable, Sendable {

    /// Default white-on-glass text (e.g. `copied`).
    case normal
    /// Amber — errors, `tooShort`, `noPermission`.
    case amber
    /// Green — the `pasted` success state.
    case green

}

/// The dock's fixed geometry in a 216×34 logical space, AppKit y-up
/// coordinates.
/// Shared by the panel (layout) and `WaveformView` (drawing) so the
/// canvas coordinates and the hit regions can never drift apart.
enum DockLayout {

    /// Dock size — the panel's fixed footprint.
    static let size = NSSize(width: 216, height: 34)

    /// The shared vertical axis every element centers on.
    static let axisY: CGFloat = 17

    /// The 26×26 glass squircle holding the frontmost app icon,
    /// floating off the band's left edge — same span as the band so
    /// the two read as one row.
    static let iconTileRect = NSRect(x: 0, y: 4, width: 26, height: 26)
    static let iconTileRadius: CGFloat = 9
    static let iconRect = NSRect(x: 5, y: 9, width: 16, height: 16)

    /// Band: x 30…216, y 4…30 (or the dock height minus 8 when tall).
    /// The band — not the whole dock — is what centers on the screen;
    /// the icon tile floats off its left edge.
    static let bandX: CGFloat = 30
    static let bandMinY: CGFloat = 4
    static let bandHeight: CGFloat = 26
    static let bandRadius: CGFloat = 13
    /// Horizontal center of the band — result labels center here, and
    /// the panel centers this point on the screen. Computed per dock
    /// width (the live preview widens the dock).
    static func bandCenterX(dockWidth: CGFloat) -> CGFloat {
        (bandX + dockWidth) / 2
    }

    /// The voice-history tail (or live preview text): starts at x 36
    /// and ends just before the head dot, newest emerging from the
    /// head — scrolling right → left one 4 pt pitch per 120 ms slot
    /// (~33 pt/s → ~3.6 s of visible history; slow enough to follow
    /// the wave, bars read as separate marks not one line).
    static let tailLeft: CGFloat = 36
    static func tailRight(dockWidth: CGFloat) -> CGFloat {
        headX(dockWidth: dockWidth) - 4
    }

    static let tailPitch: CGFloat = 4.0
    static let tailSpeed: CGFloat = 33.3
    /// Under `prefers-reduced-motion` the tail and the live-words tape
    /// advance in steps of this many seconds instead of scrolling.
    static let reducedMotionStep: Double = 0.25

    /// The glowing head dot — anchored to the right cap so it lands at
    /// x 160 in the 216 pt dock.
    static func headX(dockWidth: CGFloat) -> CGFloat {
        dockWidth - 52
    }

    /// The timer hugs the band's right cap.
    static func timerRect(dockWidth: CGFloat) -> NSRect {
        NSRect(x: dockWidth - 46, y: 7, width: 40, height: 20)
    }

    /// A hover-control slot in the band — index 0 fills the left cap,
    /// further slots tile right at a 24 pt pitch so adding a control
    /// is `bandControls.append(...)` and nothing else.
    static func controlZone(index: Int) -> NSRect {
        index == 0
            ? NSRect(x: 30, y: 4, width: 26, height: 26)
            : NSRect(x: 56 + 24 * CGFloat(index - 1), y: 4, width: 24, height: 26)
    }

    /// The tail/preview left edge on hover — clears the last slot.
    static func hoverLeftEdge(controlCount: Int) -> CGFloat {
        controlZone(index: controlCount - 1).maxX + 4
    }

    /// The band's rect for a dock of `dockWidth`/`dockHeight` — always
    /// 4 pt of breathing room top and bottom, 2 pt inside the right
    /// edge so the glass rim never clips.
    static func bandRect(dockWidth: CGFloat, dockHeight: CGFloat) -> NSRect {
        NSRect(
            x: bandX, y: bandMinY,
            width: dockWidth - bandX - 2, height: dockHeight - bandMinY * 2
        )
    }

    /// Head core and the text/glyph tint: the indigo head dot, then
    /// near-white content — timer, hover glyphs — so chrome on the
    /// glass stays monochrome like Apple's own overlays.
    static let headCore = NSColor(
        srgbRed: 199 / 255, green: 200 / 255, blue: 1, alpha: 1
    )
    static let accent = NSColor.white.withAlphaComponent(0.95)

    /// The tail's cooling ramp — rgba(199−57·age, 200−60·age,
    /// 255−15·age) where `age` is 0 (newest) → 1 (oldest).
    static func coolColor(age: CGFloat, alpha: CGFloat) -> NSColor {
        NSColor(
            srgbRed: (199 - 57 * age) / 255,
            green: (200 - 60 * age) / 255,
            blue: (255 - 15 * age) / 255,
            alpha: alpha
        )
    }

    /// A control's tint sits this far inside its slot — like a toolbar
    /// button's highlight, never touching the band or tile edge.
    static let controlInset: CGFloat = 2

}

/// What the capsule renders for the current coordinator state.
///
/// Produced by `IndicatorViewModel.content` so `IndicatorPanel` renders
/// without branching on `DictationState` itself. Recording-row data that
/// changes every frame (waveform levels, timer text, app icon) is *not*
/// carried here — the panel reads those from the view model alongside.
public enum IndicatorContent: Equatable {

    /// The no-Accessibility notice — centered two-line layout at 216×60:
    /// "Copied · press ⌘V to paste" over the "Allow auto-paste…" button
    /// (`docs/ui.md` "State visuals").
    case noPermission
    /// The recording row: app icon + waveform + timer (panel reads
    /// `levels`, `appIcon`, `timerText` from the view model).
    case listening
    /// "Transcribing" with the three animated ellipsis dots.
    case working
    /// A result/notice row: leading glyph + text + color style. The
    /// `noPermission` variant additionally shows the Settings button —
    /// flagged via `IndicatorViewModel.showsSettingsButton`.
    case result(icon: ResultGlyph, text: String, style: ResultStyle)

}

public extension IndicatorContent {

    /// Case-only discriminator — `IndicatorPanel` crossfades when the
    /// content's *case* changes, ignoring associated values like the
    /// pasted word count (`docs/ui-motion.md`: freeze content, crossfade
    /// swaps).
    enum Case: Equatable {

        case listening, working, result, noPermission

    }

    /// The case of this content, ignoring associated values.
    var `case`: Case {
        switch self {
        case .listening: .listening
        case .working: .working
        case .result: .result
        case .noPermission: .noPermission
        }
    }

}

/// The recording indicator as seen by the composition root.
///
/// `start()` begins observing the dictation coordinator; `stop()` hides
/// the panel and tears the observation down.
@MainActor
public protocol IndicatorPresenting: AnyObject {

    /// Begin observing the coordinator and rendering the panel.
    func start()
    /// Hide the panel immediately and stop observing.
    func stop()

}
