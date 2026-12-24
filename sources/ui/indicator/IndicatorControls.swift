//
//  IndicatorControls.swift
//  Indicator module: The dock's root view — the panel is sized to it, so one tracking.
//

import AppKit

/// The dock's root view — the panel is sized to it, so one tracking
/// area covers the whole hit region including the hover zones.
/// Plain cursor: only the stop/cancel buttons show the pointing hand.
final class DockView: NSView {

    /// Fires on cursor enter/exit — feeds `IndicatorViewModel.hovered`.
    var onHoverChange: ((Bool) -> Void)?
    /// Fires on a click inside the dock (button clicks are consumed
    /// by the buttons themselves and never reach this).
    var onClick: (() -> Void)?

    override var isOpaque: Bool {
        false
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with _: NSEvent) {
        onHoverChange?(true)
    }

    override func mouseExited(with _: NSEvent) {
        onHoverChange?(false)
    }

    override func mouseUp(with _: NSEvent) {
        onClick?()
    }

    /// The panel never activates — buttons (and this dismiss click) must
    /// answer the first click, not swallow it for activation.
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }

}

/// The "Transcribing" ellipsis — three dots pulsing in sequence, the
/// animation is the ellipsis itself (`docs/ui.md` state visuals).
/// Static dots at 0.8 under `prefers-reduced-motion`.
final class TranscribingDotsView: NSView {

    private var dots: [CAShapeLayer] = []
    private var animating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        for _ in 0 ..< 3 {
            let dot = CAShapeLayer()
            dot.fillColor = DockLayout.headCore.cgColor
            dot.opacity = 0.25
            dots.append(dot)
            layer?.addSublayer(dot)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        let pitch: CGFloat = 5.1
        let midY = bounds.height / 2
        let startX = (bounds.width - pitch * 2) / 2
        for (index, dot) in dots.enumerated() {
            dot.path = CGPath(
                ellipseIn: NSRect(x: -1.3, y: -1.3, width: 2.6, height: 2.6),
                transform: nil
            )
            dot.position = NSPoint(x: startX + pitch * CGFloat(index), y: midY)
        }
    }

    /// Starts the sequential pulse — each dot is 0.18 s behind the one
    /// before it (1.05 s cycle).
    /// `reduceMotion` comes from the view model's injected seam.
    func start(reduceMotion: Bool) {
        guard animating == false else { return }
        animating = true
        if reduceMotion {
            for dot in dots {
                dot.opacity = 0.8
            }
            return
        }
        for (index, dot) in dots.enumerated() {
            let pulse = CAKeyframeAnimation(keyPath: "opacity")
            pulse.values = [0.25, 1, 0.25, 0.25]
            pulse.keyTimes = [0, 0.3, 0.6, 1]
            let lift = CAKeyframeAnimation(keyPath: "transform.translation.y")
            lift.values = [0, 1.6, 0, 0]
            lift.keyTimes = [0, 0.3, 0.6, 1]
            for animation in [pulse, lift] {
                animation.duration = 1.05
                animation.repeatCount = .infinity
                animation.beginTime = CACurrentMediaTime() + 0.18 * Double(index)
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                dot.add(animation, forKey: nil)
            }
        }
    }

    /// Stops the pulse and returns dots to the dim baseline.
    func stop() {
        animating = false
        for dot in dots {
            dot.removeAllAnimations()
            dot.opacity = 0.25
        }
    }

}

/// An `NSButton` that answers clicks in a non-activating panel and shows
/// the pointing hand (`docs/ui-motion.md` "every clickable"). Subclassed
/// by the floating mic's hover button.
class FirstMouseButton: NSButton {

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        discardCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

}

/// Per-frame state feeding — kept out of `IndicatorPanel`'s
/// layout body so the file stays under the line cap.
extension IndicatorPanel {

    func applyLevels() {
        let all = viewModel.levelSamples
        // A new session rewinds time — re-ingest from the start.
        if let last = lastIngestedTime, let newest = all.last, newest.time < last {
            lastIngestedTime = nil
        }
        let fresh = Self.freshSamples(all, after: lastIngestedTime)
        waveformView.ingest(fresh)
        lastIngestedTime = all.last?.time ?? lastIngestedTime
        timerLabel.stringValue = viewModel.timerText
        waveformView.tailStyle = viewModel.style
        waveformView.reduceMotion = viewModel.shouldReduceMotion
    }

}

/// Layout bodies — kept out of `IndicatorPanel`'s file to
/// stay under the line cap.
extension IndicatorPanel {

    func layoutContents() {
        // The morph groups ride the dock's bounds — subview
        // frames below stay in dock coordinates.
        bandGroup.frame = dock.bounds
        tileGroup.frame = dock.bounds
        band.frame = DockLayout.bandRect(
            dockWidth: viewModel.width, dockHeight: viewModel.height
        )
        waveformView.frame = dock.bounds
        iconTile.frame = DockLayout.iconTileRect
        iconView.frame = DockLayout.iconRect
        // Center the timer on the band axis by its real height — a
        // fixed rect leaves the digits sitting low (founder review).
        let timerZone = DockLayout.timerRect(dockWidth: viewModel.width)
        timerLabel.sizeToFit()
        let axisY = DockLayout.axisY
        timerLabel.frame = NSRect(
            x: timerZone.minX,
            y: axisY - timerLabel.frame.height / 2,
            width: timerZone.width,
            height: timerLabel.frame.height
        )
        // The preview owns the tail zone — icon-tile edge to just
        // left of the head dot — newest words pinned right.
        tailFade.frame = waveformView.bounds
        // A mic morph owns the dock mask mid-flight — the next
        // signature-gated render must not clip the animation.
        if activeMicMask == nil {
            dock.layer?.mask = nil
        }
        layoutPreview()
        for (index, button) in bandControls.enumerated() {
            button.frame = DockLayout.controlZone(index: index)
        }
        cancelButton.frame = DockLayout.iconTileRect
        switch viewModel.content {
        case .listening:
            break
        case .working:
            layoutWorking()
        case .result(.xmark, _, _):
            layoutNotice()
        case .result:
            layoutResult()
        case .noPermission:
            layoutNoPermission()
        }
    }

    /// The listening row: tile, icon, tail/words, timer and the hover
    /// buttons.
    func showListening() {
        iconTile.isHidden = false
        iconView.isHidden = false
        waveformView.isHidden = false
        previewClip.isHidden = viewModel.showsLiveWords == false
        timerLabel.isHidden = false
        showListeningControls()
        timerLabel.alphaValue = 1
        waveformView.tailHidden = viewModel.showsLiveWords
    }

    /// Listening: the hover buttons stay in the hierarchy — alpha +
    /// isEnabled drive visibility so tracking never re-adds them
    /// mid-click. The app icon hides while × sits in its tile.
    func showListeningControls() {
        let hover = viewModel.showsHoverControls
        for button in [cancelButton] + bandControls {
            button.isHidden = false
            button.isEnabled = hover
            button.alphaValue = hover ? 1 : 0
        }
        // A notice may have renamed the tile button — restore the
        // listening Cancel label so the next take reads correctly.
        cancelButton.toolTip = String(localized: "Cancel")
        cancelButton.setAccessibilityLabel(String(localized: "Cancel"))
        iconView.alphaValue = hover ? 0 : 1
    }

    /// "Transcribing" + the three animated dots, centered as one group
    /// on the band's axis (x 123).
    func layoutWorking() {
        messageLabel.sizeToFit()
        let fit = messageLabel.fittingSize
        let dotsW: CGFloat = 14
        let groupWidth = fit.width + 4 + dotsW
        let band = DockLayout.bandRect(dockWidth: viewModel.width, dockHeight: viewModel.height)
        let startX = band.midX - groupWidth / 2
        messageLabel.frame = NSRect(
            x: startX, y: band.midY - fit.height / 2,
            width: fit.width, height: fit.height
        )
        transcribingDots.frame = NSRect(
            x: startX + fit.width + 4, y: band.midY - 3,
            width: dotsW, height: 6
        )
    }

    /// Glyph (11 pt) + label centered as one group inside the band —
    /// x 123 for the 34 pt states; the 60 pt band wraps the message.
    func layoutResult() {
        let band = DockLayout.bandRect(dockWidth: viewModel.width, dockHeight: viewModel.height)
        let glyphW: CGFloat = glyphView.isHidden ? 0 : 11
        let gap: CGFloat = glyphView.isHidden ? 0 : 6
        messageLabel.preferredMaxLayoutWidth = band.width - 20
        let fit = messageLabel.fittingSize
        let labelW = min(fit.width, band.width - 20)
        let startX = band.midX - (glyphW + gap + labelW) / 2
        if glyphView.isHidden == false {
            glyphView.frame = NSRect(
                x: startX, y: band.midY - 5.5, width: 11, height: 11
            )
        }
        messageLabel.frame = NSRect(
            x: startX + glyphW + gap, y: band.midY - fit.height / 2,
            width: labelW, height: fit.height
        )
    }

    /// One amber line on the left and the "Open Settings" button on the
    /// right — the whole dock is clickable in this state (founder
    /// review), so the row stays a single 34 pt line.
    func layoutNoPermission() {
        let band = DockLayout.bandRect(dockWidth: viewModel.width, dockHeight: viewModel.height)
        let buttonSize = settingsButton.fittingSize
        messageLabel.sizeToFit()
        let fit = messageLabel.fittingSize
        messageLabel.frame = NSRect(
            x: band.minX + 10, y: band.midY - fit.height / 2,
            width: band.width - buttonSize.width - 26, height: fit.height
        )
        settingsButton.frame = NSRect(
            x: band.maxX - 8 - buttonSize.width,
            y: band.midY - buttonSize.height / 2,
            width: buttonSize.width, height: buttonSize.height
        )
    }

    /// The notice's content: the amber message centered in the band
    /// (one or two measured lines), the × living in the icon tile as a
    /// labeled Dismiss button, and no in-band status glyph.
    func showNotice(_ text: String, style: ResultStyle) {
        let tall = viewModel.height == NoticeLayout.tallHeight
        showMessage(text, style: style, singleLine: tall == false)
        messageLabel.font = NoticeLayout.font
        messageLabel.alignment = .center
        // The label is passive — body clicks reach the dock's
        // dismiss handler instead of stopping on the text.
        messageLabel.isEnabled = false
        messageLabel.maximumNumberOfLines = tall ? 2 : 1
        glyphView.isHidden = true
        iconTile.isHidden = false
        iconView.isHidden = true
        cancelButton.isHidden = false
        cancelButton.isEnabled = true
        cancelButton.alphaValue = 1
        cancelButton.toolTip = String(localized: "Dismiss notice")
        cancelButton.setAccessibilityLabel(String(localized: "Dismiss notice"))
    }

    /// Band-centered wrapped text plus the tile × — the tile rides the
    /// band's midline so a tall notice keeps it optically centered.
    func layoutNotice() {
        let bandFrame = DockLayout.bandRect(
            dockWidth: viewModel.width, dockHeight: viewModel.height
        )
        var tile = DockLayout.iconTileRect
        tile.origin.y = bandFrame.midY - tile.height / 2
        iconTile.frame = tile
        cancelButton.frame = tile
        let availableWidth = NoticeLayout.textWidth(dockWidth: viewModel.width)
        messageLabel.preferredMaxLayoutWidth = availableWidth
        // The cell's own wrapped size — a boundingRect can land a
        // point under what AppKit needs and clip the second line.
        let labelHeight = min(
            messageLabel.fittingSize.height,
            bandFrame.height - 4
        )
        messageLabel.frame = NSRect(
            x: bandFrame.minX + NoticeLayout.horizontalInset,
            y: bandFrame.midY - labelHeight / 2,
            width: availableWidth,
            height: labelHeight
        )
    }

    func showMessage(_ text: String, style: ResultStyle, singleLine: Bool) {
        messageLabel.isHidden = false
        // A notice made the label passive — re-arm hit testing for the
        // next message so the dock's own click handling stays exact.
        messageLabel.isEnabled = true
        messageLabel.stringValue = text
        messageLabel.textColor = style == .amber
            ? .systemOrange
            : NSColor.white.withAlphaComponent(0.92)
        messageLabel.font = .systemFont(ofSize: singleLine ? 11.5 : 11)
        messageLabel.maximumNumberOfLines = singleLine ? 1 : 0
        messageLabel.preferredMaxLayoutWidth = singleLine
            ? 0
            : DockLayout.bandRect(dockWidth: viewModel.width, dockHeight: viewModel.height).width - 20
    }

    /// Samples not yet consumed — by timestamp, so the coordinator's
    /// 200-sample ring cap never stalls the feed. `last == nil` means a
    /// fresh session (or a backward jump already detected).
    nonisolated static func freshSamples(
        _ all: [LevelSample], after last: Double?
    ) -> [LevelSample] {
        all.filter { $0.time > (last ?? -.infinity) }
    }

}

/// Live preview + orb-entrance bodies — kept out of
/// `IndicatorPanel` to stay under the line cap.
extension IndicatorPanel {

    /// The orb entrance's duration — fast enough that it reads as a
    /// blink, not a delay (`docs/ui-motion.md`).
    static let entranceDuration: CFTimeInterval = 0.18

    func present() {
        guard let target = targetFrame() else { return }
        if onScreen == false {
            // The pill lands at its target frame immediately; the orb
            // morph animates the *shape* on top, not the frame.
            setFrame(target, display: false)
            alphaValue = 0
            // The launcher hands the head over in the same
            // runloop turn — the dot leaves as the unfold grows
            // from it.
            if floatingMic?.isEnabled == true {
                micSeedDiameter = floatingMic?.beginPillHandoff()
            }
            orderFront(nil)
            if previewAsKeyWindow {
                makeKey()
            }
            onScreen = true
            if viewModel.usesSpring {
                pendingTarget = target
                if micSeedDiameter == nil {
                    playEntranceMorph()
                }
                return
            }
            // Reduced motion: the frame snaps, the dock only
            // crossfades in. `animateFrame` would skip this when a
            // previous pass left `pendingTarget` at the same rect.
            // A mic handoff snaps instantly instead — the dot and
            // the mask seed must not crossfade apart.
            pendingTarget = target
            if micSeedDiameter != nil {
                alphaValue = 1
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.15
                    animator().alphaValue = 1
                }
            }
            return
        }
        animateFrame(to: target, alpha: 1)
    }

    /// The orb entrance — a circle at the band's center expands on
    /// both sides into the pill (founder review). The morph only
    /// animates the dock layer's mask; recording-side ingest runs
    /// regardless, so nothing spoken during it is lost.
    func playEntranceMorph() {
        guard let dockLayer = dock.layer else {
            alphaValue = 1
            return
        }
        let band = DockLayout.bandRect(
            dockWidth: viewModel.width, dockHeight: viewModel.height
        )
        let orb = NSRect(
            x: band.midX - band.height / 2, y: band.minY,
            width: band.height, height: band.height
        )
        let orbPath = CGPath(
            roundedRect: orb, cornerWidth: orb.height / 2,
            cornerHeight: orb.height / 2, transform: nil
        )
        let fullPath = CGPath(
            roundedRect: dockLayer.bounds, cornerWidth: band.height / 2,
            cornerHeight: band.height / 2, transform: nil
        )
        let maskLayer = CAShapeLayer()
        maskLayer.path = fullPath
        dockLayer.mask = maskLayer
        let morph = CABasicAnimation(keyPath: "path")
        morph.fromValue = orbPath
        morph.toValue = fullPath
        morph.duration = Self.entranceDuration
        morph.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { dockLayer.mask = nil }
        maskLayer.add(morph, forKey: "entrance")
        CATransaction.commit()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 1
        }
    }

    /// The shared left-edge fade gradient — things slide off the left
    /// under it instead of ending on a hard cut.
    func configureFade(_ fade: CAGradientLayer) {
        fade.colors = [
            NSColor.clear.cgColor,
            NSColor.black.withAlphaComponent(0.15).cgColor,
            NSColor.black.cgColor,
            NSColor.black.cgColor
        ]
        fade.locations = [0, 0.02, 0.05, 1]
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
    }

    /// The clip owns the marquee: `masksToBounds` + the left-edge fade
    /// from the original app's mask — old text slides off the left and
    /// fades instead of ending on a hard cut.
    func configurePreviewClip() {
        previewClip.wantsLayer = true
        previewClip.layer?.masksToBounds = true
        configureFade(previewFade)
        previewClip.layer?.mask = previewFade
        previewClip.addSubview(previewTape)
        waveformView.wantsLayer = true
        configureFade(tailFade)
        waveformView.layer?.mask = tailFade
    }

    /// The tail zone's width for the live-words tape — icon-tile edge
    /// to just left of the head dot.
    var previewZoneWidth: CGFloat {
        DockLayout.tailRight(dockWidth: viewModel.width) - 6
            - DockLayout.tailLeft
    }

    /// Frames the clip to the tail zone and the tape to the clip. The
    /// left edge follows the waveform's eased hover progress, so the
    /// words clear the controls in step with the tail and control tints.
    func layoutPreview() {
        let contentLeft = DockLayout.tailLeft
        let hoverLeft = DockLayout.hoverLeftEdge(controlCount: bandControls.count)
        let previewLeft = contentLeft
            + (hoverLeft - contentLeft) * waveformView.hoverProgress
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewClip.frame = NSRect(
            x: previewLeft, y: 0,
            width: DockLayout.tailRight(dockWidth: viewModel.width)
                - 6 - previewLeft,
            height: viewModel.height
        )
        previewFade.frame = previewClip.bounds
        previewTape.frame = previewClip.bounds
        CATransaction.commit()
    }

    /// Stages the two-tone transcript when a component changes. The
    /// display clock places it with its gap on the next frame.
    func updatePreview() {
        guard viewModel.showsLiveWords else { return }
        let committed = viewModel.previewCommitted
        let interim = viewModel.previewInterim
        guard committed != lastPreviewCommitted || interim != lastPreviewInterim
        else { return }
        lastPreviewCommitted = committed
        lastPreviewInterim = interim
        previewTape.setText(Self.previewText(
            committed: committed, interim: interim
        ))
    }

    /// One display frame while listening with Live words. Under
    /// `prefers-reduced-motion` the tape's clock advances in 0.25 s
    /// steps, so the quiet line steps instead of scrolling
    /// (`docs/ui-motion.md`).
    func previewFrame(now: CFTimeInterval) {
        guard viewModel.showsLiveWords else { return }
        let step = DockLayout.reducedMotionStep
        previewTape.advance(now: viewModel.shouldReduceMotion ? (now / step).rounded(.down) * step : now)
        layoutPreview()
    }

}
