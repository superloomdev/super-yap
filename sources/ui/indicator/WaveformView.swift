//
//  WaveformView.swift
//  Indicator module: The listening canvas — tail, breathing head dot, hover edge.
//

import AppKit

/// The listening canvas — voice-history tail and the glowing head
/// dot, drawn in dock coordinates (`docs/ui-motion.md` "Tail").
///
/// Renders at display rate, not data rate: `ingest` batches land in the
/// `WaveformModel` (35 ms slots → ~1.1 s of visible history across the
/// 114 pt tail); a `CADisplayLink` accumulates `displayTime` from real
/// link dt and calls `advance` — bars scroll right → left into the app
/// icon regardless of chunk timing. The panel calls
/// `startAnimating`/`stopAnimating` on listening enter/exit and `reset`
/// when a recording begins.
@MainActor
public final class WaveformView: NSView {

    /// The tail/preview left edge while hovered — the panel feeds
    /// `DockLayout.hoverLeftEdge(controlCount:)`.
    var hoverLeftEdge = DockLayout.hoverLeftEdge(controlCount: 1)

    /// Slot state — 120 ms slots, pure, tested.
    private var model = WaveformModel(slotSeconds: 0.12)
    /// The display link; `nil` while the pill is not animating.
    private var displayLink: CADisplayLink?
    /// The previous tick's timestamp — `dt` comes from real link time
    /// so dropped frames never drift.
    private var lastTimestamp: CFTimeInterval = 0
    /// Hover progress 0…1 — eased toward `hoverTarget` in `tick` so the
    /// tail edge glides rather than pops.
    private var hoverT: CGFloat = 0
    /// Reduced-motion accumulator — draws throttle to ~4 Hz.
    private var reducedAccum: Double = 0

    /// Which hover zone the pointer is over — set by the buttons'
    /// tracking callbacks so the tint follows the real hit region.
    /// `prefers-reduced-motion` — set by the panel from the view
    /// model's injected seam (`docs/platform/native-ui.md`).
    public var reduceMotion = false

    /// The tail's drawing style — set by the panel from the view
    /// model. Live words hides the tail, so it draws like Waveform.
    public var tailStyle: IndicatorStyle = .waveform {
        didSet { needsDisplay = true }
    }

    /// Hides just the tail — the live transcript preview owns the same
    /// zone while it has text (`docs/ui.md` live preview).
    public var tailHidden = false {
        didSet { needsDisplay = true }
    }

    /// 1 while the pointer is over the dock — the tick eases `hoverT`
    /// toward it so the tail edge glides rather than pops.
    public var hoverTarget: CGFloat = 0

    /// The eased hover progress 0…1 — the preview follows it so text,
    /// tail, and tints move together.
    public var hoverProgress: CGFloat {
        hoverT
    }

    /// Runs after every display frame with the frame's presentation
    /// time (`targetTimestamp`) — the panel drives the live-words tape
    /// off it, so motion lands evenly on screen.
    public var onFrame: ((CFTimeInterval) -> Void)?

    /// The model's display clock — `nil` until the first ingest.
    public var accumulatedTime: Double? {
        model.displayTime
    }

    /// Feeds the model — call at audio-chunk rate with 10 ms samples.
    public func ingest(_ batch: [LevelSample]) {
        model.ingest(batch)
    }

    /// Runs the per-frame step. Safe to call repeatedly.
    public func startAnimating() {
        guard displayLink == nil else { return }
        lastTimestamp = 0
        reducedAccum = 0
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        // 60 fps is smooth for a ~33 pt/s scroll; ProMotion's 120 Hz
        // would double the cost for no visible gain.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    /// Parks the link — hidden states must not tick (`docs/ui-motion.md`).
    public func stopAnimating() {
        displayLink?.invalidate()
        displayLink = nil
    }

    /// Clears slots, samples, and the display clock — recording start.
    /// The head reopens at full glow (`hoverT` drops to 0 with the
    /// session).
    public func reset() {
        model.reset()
        hoverT = 0
        needsDisplay = true
    }

    /// One display frame — `dt` is the real elapsed link time (first
    /// tick: the frame interval), clamped so a hung frame cannot jump.
    /// Under `prefers-reduced-motion` nothing scrolls: the clock and the
    /// drawing advance in `DockLayout.reducedMotionStep` steps only
    /// (`docs/ui-motion.md`).
    @objc private func tick(_ link: CADisplayLink) {
        defer { onFrame?(link.targetTimestamp) }
        let elapsed = lastTimestamp == 0
            ? link.targetTimestamp - link.timestamp
            : link.timestamp - lastTimestamp
        lastTimestamp = link.timestamp
        let delta = min(max(elapsed, 0), 0.1)
        let reduced = reduceMotion
        let hoverBefore = hoverT
        hoverT += (hoverTarget - hoverT) * (reduced ? 1 : 0.18)
        if reduced {
            // Hover affordances still draw at once — the 4 Hz throttle
            // is for audio levels, not for pointer feedback.
            if hoverT != hoverBefore {
                needsDisplay = true
            }
            reducedAccum += delta
            guard reducedAccum >= DockLayout.reducedMotionStep else { return }
            model.advance(by: reducedAccum)
            reducedAccum = 0
            needsDisplay = true
            return
        }
        model.advance(by: delta)
        needsDisplay = true
    }

    override public func draw(_: NSRect) {
        drawTail()
        drawHead()
    }

    /// Slots scroll right → left at `pitch/slotSeconds` px/s, newest at
    /// `tailRight`; a slot is visible while its x stays ≥ `tailLeft`
    /// (~1.1 s of history). Reduced motion snaps x to the slot grid.
    private func drawTail() {
        guard tailHidden == false,
              let displayTime = model.displayTime else { return }
        let audioNow = displayTime - WaveformModel.latency
        let reduced = reduceMotion
        let newestIndex = model.slots.last?.index ?? 0
        let right = DockLayout.tailRight(dockWidth: bounds.width)
        for slot in model.slots {
            let slotAge = audioNow - slot.emitTime
            guard slotAge >= 0 else { continue }
            let originX: CGFloat = reduced
                ? right - CGFloat(newestIndex - slot.index) * DockLayout.tailPitch
                : right - CGFloat(slotAge) * DockLayout.tailSpeed
            let leftEdge = DockLayout.tailLeft + (hoverLeftEdge - DockLayout.tailLeft) * hoverT
            guard originX >= leftEdge else { continue }
            let age = min(
                1,
                (right - originX)
                    / (right - leftEdge)
            )
            switch tailStyle {
            case .liveWords, .waveform:
                drawEmber(slot: slot, originX: originX, age: age)
            case .particles:
                drawParticles(slot: slot, originX: originX, age: age)
            }
        }
    }

    /// One mirrored ember: a 2 pt rounded bar, height `1 + level·18`,
    /// or a 1 px axis dot when the slot is silent. Color cools and
    /// fades with `age` (0 = newest → 1 = oldest).
    private func drawEmber(slot: WaveformModel.Slot, originX: CGFloat, age: CGFloat) {
        let level = CGFloat(slot.level)
        let alpha = max(0.12, 1 - 0.88 * age)
        DockLayout.coolColor(age: age, alpha: alpha).setFill()
        if level < 0.05 {
            dot(centerX: originX, centerY: DockLayout.axisY, radius: 0.5)
            return
        }
        let height = 1 + level * 18
        NSBezierPath(
            roundedRect: NSRect(
                x: originX - 1, y: DockLayout.axisY - height / 2,
                width: 2, height: height
            ),
            xRadius: 1, yRadius: 1
        ).fill()
    }

    /// Three scattered dust dots per slot — deterministic per-slot hash
    /// so the spray is stable frame to frame.
    private func drawParticles(slot: WaveformModel.Slot, originX: CGFloat, age: CGFloat) {
        let level = CGFloat(slot.level)
        let fade = max(0.12, 1 - 0.88 * age)
        if level < 0.06 {
            DockLayout.coolColor(age: age, alpha: 0.3).setFill()
            dot(centerX: originX, centerY: DockLayout.axisY, radius: 0.7)
            return
        }
        for scatter in 0 ..< 3 {
            let offsetY = (Self.hash(slot.index, scatter) - 0.5) * 2 * level * 8
            let offsetX = (Self.hash(slot.index, scatter + 9) - 0.5) * 2.4
            let alpha = fade * (0.55 + 0.4 * Self.hash(slot.index, scatter + 4))
            DockLayout.coolColor(age: age, alpha: alpha).setFill()
            dot(
                centerX: originX + offsetX, centerY: DockLayout.axisY + offsetY,
                radius: 0.5 + level * 1.1
            )
        }
    }

    /// The glowing head dot at x 160 — the mic point the tail pours
    /// out of: `2.0 + level·3.5` plus a slow breathing swell
    /// (1.8 s cycle) so it pulses gently even at silence. Stays on
    /// hover; breathing freezes under Reduce Motion.
    private func drawHead() {
        let level = CGFloat(model.latestLevel)
        let reduced = reduceMotion
        let breath = reduced
            ? 0
            : 0.4 * (1 + sin(2 * .pi * (model.displayTime ?? 0) / 1.8))
        let radius = 2.0 + level * 3.5 + CGFloat(breath)
        guard radius > 0.05 else { return }
        NSColor(
            srgbRed: 94 / 255, green: 92 / 255, blue: 230 / 255, alpha: 0.4
        ).setFill()
        let headX = DockLayout.headX(dockWidth: bounds.width)
        dot(centerX: headX, centerY: DockLayout.axisY, radius: radius + 2)
        DockLayout.headCore.setFill()
        dot(centerX: headX, centerY: DockLayout.axisY, radius: radius)
    }

    private func dot(centerX: CGFloat, centerY: CGFloat, radius: CGFloat) {
        NSBezierPath(ovalIn: NSRect(
            x: centerX - radius, y: centerY - radius,
            width: radius * 2, height: radius * 2
        )).fill()
    }

    /// Deterministic two-input hash — particle scatter stays glued to
    /// its slot instead of shimmering every frame.
    private static func hash(_ slotIndex: Int, _ dotIndex: Int) -> Double {
        let seed = sin(Double(slotIndex) * 12.9898 + Double(dotIndex) * 78.233) * 43758.5453
        return seed - seed.rounded(.down)
    }

}
