//
//  FloatingMicReveal.swift
//  Indicator module: the launcher's hover reveal and mic click.
//

import AppKit

/// The reveal/reset half of `FloatingMicButton` — mask, ring, ink,
/// and core animations plus the click verb — kept out of the main
/// file so both stay under the line caps.
extension FloatingMicButton {

    // MARK: - hover + click

    /// Grows or shrinks the centered circle — mask path and ring
    /// path animate from wherever their presentations actually are,
    /// so a rapid out-and-back-in reverses mid-flight with no jump;
    /// Reduce Motion snaps between the same two endpoints.
    func setHovered(_ hovering: Bool, animated: Bool = true) {
        isHovered = hovering
        let target = circlePath(hovering ? Self.circleSize : Self.ringSize)
        let show: Float = hovering ? 1 : 0
        guard animated, reduceMotion.shouldReduceMotion == false else {
            snapHover(hovering: hovering, target: target, show: show)
            return
        }
        if hovering {
            hoverGroup.isHidden = false
        }
        // From-values must be read before the model writes — the
        // presentation follows the model the moment it changes.
        let outlineOpacityFrom = outline.presentation()?.opacity ?? outline.opacity
        let micFrom = micView.layer?.presentation()?.opacity
            ?? micView.layer?.opacity ?? 0
        let tintFrom = hoverTint.layer?.presentation()?.opacity
            ?? hoverTint.layer?.opacity ?? 0
        animateHoverShape(hovering: hovering, target: target, show: show)
        animateHoverInk(
            hovering: hovering, outlineFrom: outlineOpacityFrom,
            micFrom: micFrom, tintFrom: tintFrom
        )
    }

    /// The animated path's from-value — the rendered path if one is
    /// mid-flight, else the model's.
    private func presentedPath(_ layer: CAShapeLayer, fallback: CGPath) -> CGPath {
        (layer.presentation()?.path ?? layer.path) ?? fallback
    }

    /// The unanimated endpoint swap — Reduce Motion and resets take
    /// this branch: outstanding animation keys drop, model values
    /// land at the target, and the group hides at the small end.
    private func snapHover(hovering: Bool, target: CGPath, show: Float) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        revealMask.removeAnimation(forKey: "micRevealPath")
        outline.removeAnimation(forKey: "micOutlinePath")
        outline.removeAnimation(forKey: "micOutlineFade")
        micView.layer?.removeAnimation(forKey: "micContentFade")
        hoverTint.layer?.removeAnimation(forKey: "micContentFade")
        revealMask.path = target
        outline.path = target
        outline.opacity = hovering ? 0 : 1
        micView.layer?.opacity = show
        hoverTint.layer?.opacity = show
        hoverGroup.isHidden = hovering == false
        coreView.alphaValue = hovering ? 0 : 1
        CATransaction.commit()
    }

    /// The shape half of the reveal — mask and outline paths animate
    /// to `target` from wherever their presentations actually are,
    /// after model values are pinned at the target.
    private func animateHoverShape(hovering: Bool, target: CGPath, show: Float) {
        let maskFrom = presentedPath(revealMask, fallback: target)
        let outlineFrom = presentedPath(outline, fallback: target)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        revealMask.path = target
        outline.path = target
        outline.opacity = hovering ? 0 : 1
        micView.layer?.opacity = show
        hoverTint.layer?.opacity = show
        CATransaction.commit()

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                self?.finishHover(hovering: hovering)
            }
        }
        let morph = CABasicAnimation(keyPath: "path")
        morph.fromValue = maskFrom
        morph.toValue = target
        morph.duration = Self.revealDuration
        morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        revealMask.add(morph, forKey: "micRevealPath")
        CATransaction.commit()

        let rim = CABasicAnimation(keyPath: "path")
        rim.fromValue = outlineFrom
        rim.toValue = target
        rim.duration = Self.revealDuration
        rim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        outline.add(rim, forKey: "micOutlinePath")
    }

    /// The ink half of the reveal — ring stroke, mic glyph, hot tint,
    /// and the resting core fade on the same clock as the shape.
    private func animateHoverInk(
        hovering: Bool, outlineFrom: Float, micFrom: Float, tintFrom: Float
    ) {
        // The ring belongs to the idle dot — its stroke fades away
        // as the real surface takes over, and returns on exit.
        let rimFade = CABasicAnimation(keyPath: "opacity")
        rimFade.fromValue = outlineFrom
        rimFade.toValue = hovering ? 0 : 1
        rimFade.duration = Self.revealDuration
        rimFade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        outline.add(rimFade, forKey: "micOutlineFade")

        // The mic ink lands late so it never peeks out of the
        // smallest circle; on exit it leaves in the first beat.
        let micFade = CAKeyframeAnimation(keyPath: "opacity")
        micFade.values = hovering ? [micFrom, micFrom, 1] : [micFrom, 0, 0]
        micFade.keyTimes = hovering ? [0, 0.35, 1] : [0, 0.4, 1]
        micFade.duration = Self.revealDuration
        micView.layer?.add(micFade, forKey: "micContentFade")

        let tintFade = CAKeyframeAnimation(keyPath: "opacity")
        tintFade.values = hovering ? [tintFrom, tintFrom, 1] : [tintFrom, 0, 0]
        tintFade.keyTimes = micFade.keyTimes
        tintFade.duration = Self.revealDuration
        hoverTint.layer?.add(tintFade, forKey: "micContentFade")

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.revealDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            coreView.animator().alphaValue = hovering ? 0 : 1
        }
    }

    /// Ends the reveal/reset animation — the group only hides once
    /// the shrink finished, and only if the pointer did not re-enter
    /// (`isHovered`, not this call's stale argument, decides).
    private func finishHover(hovering: Bool) {
        guard hovering == false, isHovered == false else { return }
        hoverGroup.isHidden = true
    }

    /// Mic click — the composition's start verb (the coordinator's
    /// direct `requestStart`); preflight failures land on the normal
    /// notice states.
    @objc func micPressed() {
        onStart()
    }

}
