//
//  PillMorph.swift
//  Indicator module: the launcher dot's pill unfold/fold mask morph.
//

import AppKit

/// A full-bounds companion view whose own empty space is
/// transparent to hit testing — a click that misses every real
/// subview falls through to the dock's body dismissal instead of
/// stopping on the wrapper.
final class PillContentGroup: NSView {

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }

}

/// The floating-mic morphs (plan 013): the launcher's dot
/// sits at the band's center, so a take grows the band group's clip
/// from the dot's footprint and the exit folds it back to the same
/// center — two equal halves, no lateral travel. Both directions
/// are explicit `CAShapeLayer` path animations on
/// `bandGroup.layer.mask`; the app tile lives in
/// `tileGroup` and fades on its own clock, never scaling. A
/// generation counter rejects stale completions (a mid-fold
/// re-take or a rebuild wins). Reduced motion snaps between the
/// same endpoints — no travel, no delay.
extension IndicatorPanel {

    /// The unfold/fold duration — fast enough to read as one
    /// continuous shape, not a crossfade.
    static let micMorphDuration: CFTimeInterval = 0.19

    /// The resting dot's diameter — matches `FloatingMicButton`'s
    /// resting ring; the fold's endpoint.
    static let micDotDiameter: CGFloat = 9

    /// The morph's anchor in dock coordinates — the launcher's dot
    /// centers on the band's geometric middle at exactly this point
    /// on screen, so the morph travels zero points. Top-anchored
    /// tall pills measure from the anchored edge, matching where
    /// the launcher placed itself.
    var micMorphCenter: CGPoint {
        CGPoint(
            x: band.frame.midX,
            y: viewModel.anchoredToTop
                ? dock.bounds.height - DockLayout.axisY
                : DockLayout.axisY
        )
    }

    /// One rounded-rect path shape for every morph end — the seed
    /// circle and the band capsule share the same topology, so the
    /// path animation interpolates without a mismatch.
    private func capsulePath(_ rect: CGRect) -> CGPath {
        CGPath(
            roundedRect: rect,
            cornerWidth: min(rect.width, rect.height) / 2,
            cornerHeight: min(rect.width, rect.height) / 2,
            transform: nil
        )
    }

    /// A circle of `diameter` around the band center — the morph's
    /// small end.
    func micSeedPath(_ diameter: CGFloat) -> CGPath {
        let center = micMorphCenter
        return capsulePath(CGRect(
            x: center.x - diameter / 2, y: center.y - diameter / 2,
            width: diameter, height: diameter
        ))
    }

    /// The band's capsule clip — the morph's large end; the icon
    /// tile and the 4 pt gap stay outside the mask entirely.
    func micBandPath() -> CGPath {
        capsulePath(band.frame)
    }

    /// The unfold — a seed-diameter circle at the band center opens
    /// into the band capsule. `layoutContents` already ran, so the
    /// mask reveals laid-out content; a tinted marker holds the
    /// launcher's look until the clip is wide enough to read as the
    /// pill. The window's alpha stays 1 throughout — the mask and
    /// the tile fade own the transition.
    func playMicUnfold(from diameter: CGFloat) {
        guard let bandLayer = bandGroup.layer else {
            alphaValue = 1
            return
        }
        micMorphGeneration += 1
        let generation = micMorphGeneration
        alphaValue = 1
        guard viewModel.usesSpring else {
            // Reduced motion: the launcher is already out and the
            // content is laid out — snap straight to full clip.
            bandLayer.mask = nil
            resetTile()
            return
        }
        let maskLayer = CAShapeLayer()
        maskLayer.path = micBandPath()
        bandLayer.mask = maskLayer
        activeMicMask = maskLayer
        micMarker = addMicMarkers(
            seed: diameter, appearing: false,
            duration: Self.micMorphDuration
        )
        let morph = CABasicAnimation(keyPath: "path")
        morph.fromValue = micResumePath ?? micSeedPath(diameter)
        micResumePath = nil
        morph.toValue = maskLayer.path
        morph.duration = Self.micMorphDuration
        morph.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                self?.finishMicMorph(generation: generation)
            }
        }
        maskLayer.add(morph, forKey: "micUnfold")
        CATransaction.commit()
        // The app tile fades in on its own clock — late, and never
        // scaling or moving.
        fadeTile(toVisible: true, delay: 0.05, duration: 0.115)
    }

    /// The fold — the band clip shrinks to the resting dot at the
    /// center while the marker ink fades in over the content and the
    /// tile leaves first. Returns `true` when the animation was
    /// scheduled; `false` means snap (reduced motion or a missing
    /// layer) — the caller hides and hands back immediately.
    func playMicFold() -> Bool {
        guard viewModel.usesSpring, let bandLayer = bandGroup.layer else {
            return false
        }
        micMorphGeneration += 1
        let generation = micMorphGeneration
        micFoldActive = true
        // A fold fired mid-unfold continues from wherever the clip
        // actually is — never a jump back to full.
        let fromPath = activeMicMask?.presentation()?.path ?? micBandPath()
        clearMicMarkers()
        let maskLayer = CAShapeLayer()
        maskLayer.path = micSeedPath(Self.micDotDiameter)
        bandLayer.mask = maskLayer
        activeMicMask = maskLayer
        micMarker = addMicMarkers(
            seed: Self.micDotDiameter, appearing: true,
            duration: Self.micMorphDuration
        )
        let morph = CABasicAnimation(keyPath: "path")
        morph.fromValue = fromPath
        morph.toValue = maskLayer.path
        morph.duration = Self.micMorphDuration
        morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                self?.finishMicFold(generation: generation)
            }
        }
        maskLayer.add(morph, forKey: "micFold")
        CATransaction.commit()
        // The tile leaves first — a short fade, no scale or travel.
        fadeTile(toVisible: false, delay: 0, duration: 0.09)
        return true
    }

    /// Morph cleanup shared by both directions — generation-gated so
    /// a stale completion cannot strip a newer transition's mask.
    func finishMicMorph(generation: Int) {
        guard micMorphGeneration == generation else { return }
        activeMicMask = nil
        bandGroup.layer?.mask = nil
        clearMicMarkers()
    }

    /// Fold completion — order the panel out through the normal
    /// `finishConceal` guard, then hand the center back to the dot.
    /// Called on the main actor via the CATransaction completion hop.
    func finishMicFold(generation: Int) {
        guard micFoldActive, micMorphGeneration == generation else { return }
        micFoldActive = false
        finishMicMorph(generation: generation)
        finishConceal()
        floatingMic?.completePillHandoff()
    }

    /// Cancels an in-flight fold — a re-present mid-fold keeps the
    /// clip's presentation path so the next unfold resumes from it
    /// without a snap, and the tile's model opacity is restored.
    func cancelMicFold() {
        guard micFoldActive else { return }
        micFoldActive = false
        micMorphGeneration += 1
        micResumePath = activeMicMask?.presentation()?.path
            ?? activeMicMask?.path
        activeMicMask = nil
        bandGroup.layer?.mask = nil
        clearMicMarkers()
        resetTile()
    }

    /// Drops every mic-morph remnant — teardown and rebuild path.
    /// Removes the clip, the markers, and any tile fade without
    /// checking which direction ran.
    func resetMicMorph() {
        micMorphGeneration += 1
        micFoldActive = false
        micResumePath = nil
        activeMicMask = nil
        bandGroup.layer?.mask = nil
        clearMicMarkers()
        resetTile()
    }

    /// The tile's model opacity back to 1 with no animation — used
    /// after interruption, on teardown, and for every present that
    /// does not run the mic morph.
    func resetTile() {
        guard let layer = tileGroup.layer else { return }
        layer.removeAnimation(forKey: "micTileFade")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = 1
        CATransaction.commit()
    }

    /// The app tile's independent fade — the morph masks only the
    /// band group, so the icon tile joins late on the way in and
    /// leaves early on the way out, never scaling or travelling.
    /// Model opacity lands at the target while the animation runs
    /// from the live presentation.
    private func fadeTile(
        toVisible visible: Bool, delay: CFTimeInterval, duration: CFTimeInterval
    ) {
        guard let layer = tileGroup.layer else { return }
        layer.removeAnimation(forKey: "micTileFade")
        // An in-fade always starts hidden; an out-fade starts from
        // wherever the tile actually is.
        let from: Float = visible
            ? 0
            : (layer.presentation()?.opacity ?? layer.opacity)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = visible ? 1 : 0
        CATransaction.commit()
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = visible ? 1 : 0
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(
            name: visible ? .easeOut : .easeIn
        )
        if delay > 0 {
            fade.beginTime = CACurrentMediaTime() + delay
            fade.fillMode = .backwards
        }
        layer.add(fade, forKey: "micTileFade")
    }

    /// Removes the marker layers a morph drew on the dock.
    private func clearMicMarkers() {
        for marker in micMarker {
            marker.removeFromSuperlayer()
        }
        micMarker = []
    }

    /// The launcher stand-ins drawn on the dock while a mic morph
    /// runs: the resting dot's faint ring + indigo core, or the mic
    /// glyph alone when the seed was revealed — the clip itself is
    /// already the same band surface, so no fill plate stands in for
    /// it. `appearing` picks the opacity direction: the mark blends
    /// in late on a fold (reading as the dot, not a letter) and
    /// fades out as the unfold reveals real content.
    private func addMicMarkers(
        seed: CGFloat, appearing: Bool, duration: CFTimeInterval
    ) -> [CALayer] {
        guard let dockLayer = dock.layer else { return [] }
        let center = micMorphCenter
        if seed > Self.micDotDiameter, appearing == false {
            // The revealed seed is already the same band surface
            // under the clip — only the mic glyph needs a stand-in,
            // and only for the morph's first beat.
            guard let glyph = micGlyphLayer(center: center) else { return [] }
            dockLayer.addSublayer(glyph)
            return [glyph]
        }
        // The idle dot's ink stands in at the small end — the
        // ring and core the launcher was actually showing. The
        // fold's endpoint is always the idle dot too, so this pair
        // also stands in when a fold ends a revealed-seed take.
        var markers: [CALayer] = []
        let ring = CAShapeLayer()
        ring.path = capsulePath(CGRect(
            x: center.x - Self.micDotDiameter / 2,
            y: center.y - Self.micDotDiameter / 2,
            width: Self.micDotDiameter, height: Self.micDotDiameter
        ))
        ring.fillColor = nil
        ring.lineWidth = 0.75
        ring.strokeColor = DockLayout.headCore
            .withAlphaComponent(0.43).cgColor
        markers.append(ring)
        let core = CAShapeLayer()
        core.path = capsulePath(CGRect(
            x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5
        ))
        core.fillColor = DockLayout.headCore.cgColor
        markers.append(core)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = appearing ? [0, 0, 1] : [1, 1, 0]
        fade.keyTimes = [0, 0.6, 1]
        fade.duration = duration
        for marker in markers {
            marker.opacity = appearing ? 1 : 0
            marker.add(fade, forKey: nil)
            dockLayer.addSublayer(marker)
        }
        return markers
    }

    /// A small `mic.fill` layer for the revealed seed — the same
    /// symbol the launcher draws, fading out through the handoff's
    /// first ~35 ms so it never reads as frozen artwork.
    private func micGlyphLayer(center: CGPoint) -> CALayer? {
        let palette = NSImage.SymbolConfiguration(paletteColors: [.white])
        guard let image = NSImage(
            systemSymbolName: "mic.fill", accessibilityDescription: nil
        )?.withSymbolConfiguration(palette) else { return nil }
        var proposed = CGRect.zero
        guard let cgImage = image.cgImage(
            forProposedRect: &proposed, context: nil, hints: nil
        ) else { return nil }
        let layer = CALayer()
        let side: CGFloat = 13
        layer.frame = CGRect(
            x: center.x - side / 2, y: center.y - side / 2,
            width: side, height: side
        )
        layer.contents = cgImage
        layer.contentsGravity = .resizeAspect
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 0.035
        layer.add(fade, forKey: "micSeedGlyphFade")
        layer.opacity = 0
        return layer
    }

}
