//
//  StatusMark.swift
//  Menu bar module: the five-bars-two-dots status mark and its hover bounce.
//

import AppKit

/// The status-bar mark (plan 013, `docs/ui.md` "Menu bar item"):
/// Super Yap's own five bars and two trailing dots, drawn as a
/// template mask so the system supplies the menu tint. On pointer
/// entry the bars run one short vertical bounce; under Reduce
/// Motion, on exit, on menu open, and in every non-idle state the
/// mark sits still on its resting frame. No timers run while idle.
@MainActor
final class StatusMark: NSObject {

    /// 18×16 pt for every frame — a fixed bounds so the status
    /// item's width never jumps while the bounce runs.
    private static let markSize = NSSize(width: 18, height: 16)
    /// Bar left edges and resting heights; each bar centers on y = 8.
    private static let barX: [CGFloat] = [2, 4.6, 7.2, 9.8, 12.4]
    private static let barRest: [CGFloat] = [3, 7, 12, 8, 4]
    /// Bar width — also the round cap's diameter.
    private static let barWidth: CGFloat = 1.5
    /// Trailing dots' centers — 1.5 pt wide each, so both stay inside
    /// the 18 pt canvas with a half-point to spare on the right.
    private static let dotX: [CGFloat] = [15, 17]
    /// The bounce's shared envelope — spring up, settle, undershoot
    /// twice, rest — applied to every bar at once (a vertical bounce,
    /// not a left-to-right scan).
    private static let bounceEnvelope: [CGFloat] = [0.35, 0.78, 1, 0.42, -0.23, -0.45, -0.18, 0]
    /// Per-bar bounce depth — the tall middle bars travel furthest.
    private static let bounceGain: [CGFloat] = [1.7, 2.8, 3.8, 2.9, 1.7]
    /// The tallest a bar may grow — the 16 pt canvas keeps margins.
    private static let barHeightMax: CGFloat = 15.5
    /// Eight frames shown for ~35 ms each — one 0.28 s bounce.
    private static let frameStep: Duration = .milliseconds(35)
    /// The listening dance: 18 frames at ~24 fps — one 0.75 s cycle
    /// of the bars waving in place (never a ring, never a wipe).
    private static let recordingFrameCount = 18

    private let reduceMotion: any ReduceMotionChecking
    private let clock: any Clocking

    private weak var button: NSStatusBarButton?
    private var trackingArea: NSTrackingArea?
    private var rippleTask: Task<Void, Never>?

    /// Pointer enter/exit on the status item — the controller hooks
    /// this to play or cancel the ripple.
    var onHoverChange: (@MainActor (Bool) -> Void)?

    /// Creates the mark.
    /// - Parameters:
    ///   - reduceMotion: gates the ripple to a static frame.
    ///   - clock: the frame step's suspension source.
    init(
        reduceMotion: any ReduceMotionChecking = ReduceMotion(),
        clock: any Clocking = SystemClock()
    ) {
        self.reduceMotion = reduceMotion
        self.clock = clock
    }

    /// Attaches pointer tracking to the status item's button (weak) —
    /// a `.zero` rect + `.inVisibleRect` tracks the button's live
    /// bounds without a fixed frame.
    func attach(to button: NSStatusBarButton?) {
        detach()
        self.button = button
        guard let button else { return }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        button.addTrackingArea(area)
        trackingArea = area
    }

    /// Removes tracking and cancels any in-flight ripple.
    func detach() {
        rippleTask?.cancel()
        rippleTask = nil
        if let button, let trackingArea {
            button.removeTrackingArea(trackingArea)
        }
        trackingArea = nil
        button = nil
    }

    /// The resting five-bars-two-dots glyph — frame 0 of the cache.
    func showIdle() {
        button?.image = frames[0]
    }

    /// Cancels an in-flight ripple without touching the current
    /// image — non-idle callers use this so a live glyph is never
    /// overwritten by a stale frame write.
    func cancelRipple() {
        rippleTask?.cancel()
        rippleTask = nil
    }

    /// Cancels an in-flight ripple and restores the resting frame —
    /// idle callers only (exit while idle, detach, preview reset).
    func resetAnimation() {
        cancelRipple()
        showIdle()
    }

    /// Pointer entered — one ripple, skipped under Reduce Motion.
    func playRipple() {
        startRipple()
    }

    /// The controls window's deliberate preview — the same gates and
    /// frames as a real pointer entry.
    func previewHover() {
        startRipple()
    }

    /// NSTrackingArea owner callbacks — declared `@objc` so AppKit
    /// can message this plain-`NSObject` owner.
    @objc nonisolated func mouseEntered(with _: NSEvent) {
        runMenuCallback {
            onHoverChange?(true)
        }
    }

    /// Pointer left the status item.
    @objc nonisolated func mouseExited(with _: NSEvent) {
        runMenuCallback {
            onHoverChange?(false)
        }
    }

    /// Runs the bounce frames once, then settles on the resting
    /// frame. A re-entry while one runs restarts it; exit/menu/non-idle
    /// cancel through `resetAnimation()`.
    private func startRipple() {
        guard button != nil, reduceMotion.shouldReduceMotion == false else { return }
        rippleTask?.cancel()
        rippleTask = Task { [weak self, clock] in
            for frame in 1 ... Self.bounceEnvelope.count {
                try? await clock.sleep(for: Self.frameStep)
                guard Task.isCancelled == false else { return }
                self?.button?.image = self?.frames[frame]
            }
            self?.showIdle()
        }
    }

    /// Cached frames: index 0 is the resting mark, the rest the
    /// bounce steps — all template images of identical 18×16 size.
    private lazy var frames: [NSImage] = {
        var images = [Self.markImage(barHeights: Self.barRest)]
        for frame in 0 ..< Self.bounceEnvelope.count {
            images.append(Self.markImage(barHeights: Self.bouncedHeights(frame: frame)))
        }
        return images
    }()

    /// A bar's height at bounce `frame`: every bar follows the shared
    /// envelope scaled by its own gain — tall bars travel furthest —
    /// clamped inside the canvas.
    private static func bouncedHeights(frame: Int) -> [CGFloat] {
        barRest.enumerated().map { index, rest in
            min(
                barHeightMax,
                max(0.5, rest + bounceEnvelope[frame] * bounceGain[index])
            )
        }
    }

    /// Cached listening frames — the same mark with the bars dancing
    /// in place, one cycle per `recordingFrameCount` frames. Internal
    /// so tests can count the cache.
    let recordingFrames: [NSImage] = (0 ..< StatusMark.recordingFrameCount).map {
        StatusMark.markImage(barHeights: StatusMark.listeningHeights(frame: $0))
    }

    /// The listening glyph's `frame` image — the five bars waving on
    /// their own phases while the dots hold still. Reduce Motion pins
    /// the resting mark (`frames[0]`); template so the controller can
    /// tint it.
    func recordingImage(frame: Int) -> NSImage {
        reduceMotion.shouldReduceMotion
            ? frames[0]
            : recordingFrames[abs(frame) % Self.recordingFrameCount]
    }

    /// A bar's height at dance `frame`: each bar follows the shared
    /// sine on its own phase and amplitude — the mark waves in place
    /// instead of running a wipe or pulsing a ring.
    private static func listeningHeights(frame: Int) -> [CGFloat] {
        let cycle = 2 * CGFloat.pi * CGFloat(frame) / CGFloat(recordingFrameCount)
        return barRest.enumerated().map { index, rest in
            let phase: CGFloat = [0.7, 2.1, 0, 1.3, 2.8][index]
            let amplitude: CGFloat = [0.85, 1.4, 2.0, 1.5, 0.9][index]
            return min(
                barHeightMax,
                max(1.5, rest + amplitude * (0.75 * sin(cycle + phase) + 0.25 * sin(2 * cycle + phase)))
            )
        }
    }

    /// Draws one template frame — black round-cap bars + the two
    /// trailing dots; `isTemplate` lets the menu bar tint it.
    private static func markImage(barHeights: [CGFloat]) -> NSImage {
        let image = NSImage(size: markSize, flipped: false) { _ in
            NSColor.black.setFill()
            for (index, barLeft) in barX.enumerated() {
                let height = barHeights[index]
                let rect = NSRect(
                    x: barLeft, y: 8 - height / 2, width: barWidth, height: height
                )
                NSBezierPath(
                    roundedRect: rect, xRadius: barWidth / 2, yRadius: barWidth / 2
                ).fill()
            }
            for dotLeft in dotX {
                NSBezierPath(
                    ovalIn: NSRect(
                        x: dotLeft - barWidth / 2, y: 8 - barWidth / 2,
                        width: barWidth, height: barWidth
                    )
                ).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

}
