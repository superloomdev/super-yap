//
//  HeroWaveform.swift
//  Main window module: Animates the Overview waveform once per visit.
//

import AppKit
import QuartzCore
import SwiftUI

/// The Overview hero — a CALayer waveform the window server animates on
/// the compositor, gated by `isAnimating` so nothing moves while
/// Overview is not the visible, key tab. No per-frame SwiftUI state,
/// polling, timer, or display link — one keyframe animation per glyph.
@MainActor
struct HeroWaveform: NSViewRepresentable {

    let isAnimating: Bool

    func makeNSView(context _: Context) -> HeroWaveformView {
        HeroWaveformView()
    }

    func updateNSView(_ view: HeroWaveformView, context _: Context) {
        view.setAnimating(isAnimating)
    }

    static func dismantleNSView(_ view: HeroWaveformView, coordinator _: ()) {
        view.setAnimating(false)
    }

}

/// The waveform glyphs — five bars plus two dots mirroring the app
/// icon's mark, each scaled by a single one-shot keyframe animation
/// that lives on the layer (compositor-owned).
@MainActor
final class HeroWaveformView: NSView {

    private static let animationKey = "overview.wave"

    /// The icon's bars at proportional heights across the 44 pt glyph row.
    private let bars = [0.46, 0.92, 0.60, 1.00, 0.50].map { fraction in
        let bar = CALayer()
        bar.bounds.size = CGSize(width: 44 * 0.12, height: 44 * fraction)
        bar.cornerRadius = bar.bounds.width / 2
        return bar
    }

    /// The two dots beside the bars, slightly dimmed like the mark's.
    private let dots = [0.8, 0.55].map { opacity in
        let dot = CALayer()
        dot.bounds.size = CGSize(width: 44 * 0.07, height: 44 * 0.07)
        dot.cornerRadius = dot.bounds.width / 2
        dot.opacity = Float(opacity)
        return dot
    }

    /// The gate the window state feeds — animations live only while set.
    private var wantsMotion = false
    /// True after this visit's pulse starts, even after the layers settle.
    private var hasPlayed = false

    // MARK: - Init

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        for glyph in bars + dots {
            layer?.addSublayer(glyph)
        }
        updateTint()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    // MARK: - View lifecycle

    /// Centers the bars and dots on the same horizontal axis.
    override func layout() {
        super.layout()
        let glyphs = bars + dots
        let gap: CGFloat = 44 * 0.07
        let width = glyphs.reduce(gap * CGFloat(glyphs.count - 1)) {
            $0 + $1.bounds.width
        }
        var leading = bounds.midX - width / 2
        // Position the row without implicit layer animations.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for glyph in glyphs {
            glyph.position = CGPoint(
                x: leading + glyph.bounds.width / 2, y: bounds.midY
            )
            leading += glyph.bounds.width + gap
        }
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateTint()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshMotion()
    }

    /// The window-state gate — `updateNSView` re-sends it on every
    /// `isAnimating` change so hidden or inactive states stop the
    /// compositor work.
    func setAnimating(_ enabled: Bool) {
        wantsMotion = enabled
        refreshMotion()
    }

    // MARK: - Private helpers

    /// System indigo resolved under the view's own appearance — the
    /// glyph fill follows light/dark without SwiftUI involvement.
    private func updateTint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let color = NSColor.systemIndigo.cgColor
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for glyph in bars + dots {
                glyph.backgroundColor = color
            }
            CATransaction.commit()
        }
    }

    /// Plays this visit's staggered pulse once, or drops the keys the
    /// moment motion is no longer wanted or the view leaves a window.
    private func refreshMotion() {
        let glyphs = bars + dots
        guard wantsMotion, window != nil else {
            hasPlayed = false
            for glyph in glyphs {
                glyph.removeAnimation(forKey: Self.animationKey)
            }
            return
        }
        guard !hasPlayed else { return }
        hasPlayed = true
        // Add a finite animation to each glyph without changing its resting size.
        let now = CACurrentMediaTime()
        for (index, glyph) in glyphs.enumerated() {
            let isBar = index < bars.count
            let animation = CAKeyframeAnimation(
                keyPath: isBar ? "transform.scale.y" : "transform.scale"
            )
            animation.values = [1.0, isBar ? 0.48 : 0.55, 1.0]
            animation.duration = 0.74
            let ease = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.timingFunctions = [ease, ease]
            // Stagger the glyphs without extending the pulse past one second.
            animation.beginTime = glyph.convertTime(now, from: nil)
                + Double(index) * 0.042
            glyph.add(animation, forKey: Self.animationKey)
        }
    }

}
