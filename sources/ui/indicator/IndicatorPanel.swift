//
//  IndicatorPanel.swift
//  Indicator module: The dock `NSPanel` that renders `IndicatorViewModel`.
//

import AppKit

/// The dock `NSPanel` that renders `IndicatorViewModel`
/// (`docs/ui.md` "The indicator").
///
/// Design notes:
/// - **Hit region**: the panel is sized exactly to the dock, so the
///   whole panel is the hit region — `ignoresMouseEvents` stays `false`
///   and nothing outside the dock can swallow clicks.
/// - **Subclass vs controller**: an `NSPanel` subclass, not a
///   window-controller wrapper — the panel *is* the object AppKit
///   delivers events to; a second owner would only forward.
/// - **Screen**: `NSScreen.main` (fallback: first screen) is used as the
///   "focused screen" — a v1 approximation; logged in
///   `__dev__/notes/questions.md`.
/// - **Spring**: `docs/ui.md`'s `.spring(duration: 0.34, bounce: 0.22)`
///   is approximated by an `NSAnimationContext` ease-out of
///   `viewModel.springDuration` — AppKit has no per-transaction spring;
///   under reduce-motion geometry snaps and only alpha crossfades.
@MainActor
public final class IndicatorPanel: NSPanel {

    /// How far the dock travels when springing in/out of the edge.
    private static let travelDistance: CGFloat = 12

    let viewModel: IndicatorViewModel
    private let onOpenSettings: @MainActor () -> Void

    /// Whether the panel is currently ordered in — guards the
    /// present/conceal animation paths against re-entrant applies.
    var onScreen = false

    /// Sample-only preview switch — the panel takes key status so
    /// Liquid Glass renders its active look. Production never sets it.
    let previewAsKeyWindow: Bool

    /// The floating-mic launcher whose dot seeds the entrance mask
    /// and receives the exit fold. Weak — the composition owns the
    /// launcher; `nil` or disabled means the normal orb path.
    weak var floatingMic: FloatingMicButton?
    /// The in-flight mic morph's mask — `layoutContents` must not
    /// clear it mid-animation.
    var activeMicMask: CAShapeLayer?
    /// The theme-ink marker layers drawn on the dock while a mic
    /// morph runs — removed with the mask they ride.
    var micMarker: [CALayer] = []
    /// Invalidates stale morph completions — a new take mid-fold
    /// or a rebuild wins over an old animation's cleanup.
    var micMorphGeneration = 0
    /// `true` while the fold runs — `applyState` cancels a stale
    /// fold without touching an in-flight unfold.
    var micFoldActive = false
    /// The unfold's pending seed diameter (9 ring or 26 hover
    /// circle); `nil` once consumed or on the normal orb path.
    var micSeedDiameter: CGFloat?
    /// The clip a cancelled fold was showing — the next unfold
    /// resumes from it instead of snapping back to the seed.
    var micResumePath: CGPath?
    /// The morph's split content: everything inside the band clip
    /// lives in the band group; the icon tile + × live in the
    /// tile group so they fade independently. `PillContentGroup`
    /// passes empty-space clicks through to the dock.
    let bandGroup = PillContentGroup()
    let tileGroup = PillContentGroup()

    /// Only the sample's key-window preview may take key status; the
    /// real pill never steals focus from the app being dictated into.
    override public var canBecomeKey: Bool {
        previewAsKeyWindow
    }

    /// The root view everything hangs off — tracking + dismiss clicks.
    let dock = DockView()
    /// The glass band (x 30…216) — `NSGlassEffectView` on macOS 26+,
    /// `FrostedSurface` below it or under "Fallback material".
    let band: NSView
    /// The 26×26 glass squircle at x 0…26, outside the band — same
    /// glass/frosted pair as `band`; × takes it on hover.
    let iconTile: NSView
    let iconView = NSImageView()
    let waveformView = WaveformView()

    let timerLabel = NSTextField(labelWithString: "")
    /// Clips the live-words tape to the tail zone — the tape inside is
    /// right-pinned, so older words slide off the left under
    /// `previewFade` (`docs/ui.md` live preview).
    let previewClip = NSView()
    /// The live-words tape — two-tone text plus the dull quiet line.
    let previewTape = PreviewTapeView()
    /// The left-edge fade on `previewClip` — resized in `layoutContents()`.
    let previewFade = CAGradientLayer()
    /// The same left-edge fade on the waveform tail — bars and
    /// particles slide off the left under a gradient too.
    let tailFade = CAGradientLayer()
    let transcribingDots = TranscribingDotsView()
    let glyphView = NSImageView()
    let messageLabel = NSTextField(wrappingLabelWithString: "")
    /// `internal` so the hover test can assert `isHidden`/`isEnabled`.
    var stopButton: BandGlyphButton
    var cancelButton: BandGlyphButton
    /// The band's hover controls in slot order — index 0 is the left
    /// cap. Adding a control: create a `BandGlyphButton`, append it
    /// here, wire `target`/`action`; layout, hover, enable and alpha
    /// follow from the array (`docs/ui.md` "Adding a hover control").
    let bandControls: [BandGlyphButton]
    var settingsButton = FirstMouseButton()

    /// Creates the panel around `viewModel`.
    /// - Parameters:
    ///   - viewModel: the decision layer the panel renders.
    ///   - onOpenSettings: runs when the `noPermission` state's
    ///     "Open Settings" button — or a click anywhere on the dock —
    ///     is pressed; the composition root opens the window on
    ///     Settings › Permissions.
    ///   - forceFallbackMaterial: draw the `NSVisualEffectView` frost
    ///     even where `NSGlassEffectView` exists — the sample's
    ///     material-comparison switch.
    public init(
        viewModel: IndicatorViewModel,
        onOpenSettings: @escaping @MainActor () -> Void,
        forceFallbackMaterial: Bool = false,
        previewAsKeyWindow: Bool = false
    ) {
        self.viewModel = viewModel
        self.onOpenSettings = onOpenSettings
        self.previewAsKeyWindow = previewAsKeyWindow
        band = GlassSurfaceFactory.makeSurface(
            radius: DockLayout.bandRadius, forceFallback: forceFallbackMaterial
        )
        iconTile = GlassSurfaceFactory.makeSurface(
            radius: DockLayout.iconTileRadius, forceFallback: forceFallbackMaterial
        )
        stopButton = BandGlyphButton(highlight: .circle, glyph: .stop, description: String(localized: "Stop"))
        cancelButton = BandGlyphButton(highlight: .tile, glyph: .cancel, description: String(localized: "Cancel"))
        bandControls = [stopButton]
        super.init(
            contentRect: NSRect(origin: .zero, size: DockLayout.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        stopButton.target = self
        stopButton.action = #selector(stopPressed)
        cancelButton.target = self
        cancelButton.action = #selector(cancelPressed)
        configurePanel()
        configureContents()
        applyState(); applyLevels()
    }

    /// Re-renders visibility, contents, and layout — but only when the
    /// view model's render signature changed (`docs/ui-motion.md`
    /// "Performance rules"). Level pushes and timer ticks that change
    /// nothing structural are ignored, so button frames never churn
    /// under a click mid-track.
    public func applyState() {
        let signature = viewModel.renderSignature
        guard signature != lastSignature else { return }
        let wasVisible = lastSignature?.isVisible == true
        lastSignature = signature
        if viewModel.isVisible == false {
            // Exit animations keep the last content frozen — the `.idle`
            // hint must not flash while the pill springs out.
            conceal()
            waveformView.stopAnimating()
            transcribingDots.stop()
            return
        }
        let previousCase = lastRenderedContent?.case
        if let previousCase, previousCase != viewModel.content.case {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.12
            dock.layer?.add(transition, forKey: "content")
        }
        let enteringListening = previousCase != .listening || !wasVisible
        if viewModel.content.case == .listening, enteringListening {
            waveformView.reset()
            lastIngestedTime = nil
            previewTape.reset(now: CACurrentMediaTime(), fill: previewZoneWidth)
            lastPreviewCommitted = ""
            lastPreviewInterim = ""
        }
        lastRenderedContent = viewModel.content
        // A new take mid-fold wins — drop the stale exit clip so
        // the re-rendered content shows unmasked, without touching
        // an in-flight unfold's mask.
        cancelMicFold()
        present()
        updateContents()
        layoutContents()
        if let seed = micSeedDiameter {
            micSeedDiameter = nil
            playMicUnfold(from: seed)
        } else if activeMicMask == nil {
            // A normal present leaves the tile's model opacity
            // armed — a fold may have left it at 0.
            resetTile()
        }
        if frame != lastFrame {
            lastFrame = frame
            invalidateShadow()
        }
        if viewModel.content == .listening {
            waveformView.startAnimating()
        } else {
            waveformView.stopAnimating()
            waveformView.hoverTarget = 0
        }
    }

    /// Hover path — × fades in over the app icon and the band controls
    /// over their band slots while the timer and head stay; the tail and
    /// preview ease clear of them on the waveform's tick. All inside
    /// the fixed frame (`docs/ui-motion.md`: hover never
    /// resizes the pill). Runs only when `showsHoverControls` actually
    /// changed, and only while listening — other states keep the
    /// buttons hidden.
    public func applyHover() {
        let hover = viewModel.showsHoverControls
        guard hover != lastHover else { return }
        lastHover = hover
        guard viewModel.content == .listening else { return }
        let controls = [cancelButton] + bandControls
        for button in controls {
            button.isEnabled = hover
        }
        waveformView.hoverTarget = hover ? 1 : 0
        // The app icon steps out while × sits in its tile.
        let iconAlpha: CGFloat = hover ? 0 : 1
        if viewModel.usesSpring {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                for button in controls {
                    button.animator().alphaValue = hover ? 1 : 0
                }
                iconView.animator().alphaValue = iconAlpha
            }
        } else {
            for button in controls {
                button.alphaValue = hover ? 1 : 0
            }
            iconView.alphaValue = iconAlpha
        }
    }

    /// The newest sample timestamp the waveform has ingested — the
    /// coordinator's ring is consumed incrementally, by time so the
    /// 200-sample cap never stalls the feed.
    var lastIngestedTime: Double?

    /// The preview components `updatePreview` last staged — identical
    /// publications skip re-staging, so level pushes stay free.
    var lastPreviewCommitted = ""
    var lastPreviewInterim = ""

    /// Last signature `applyState()` rendered; `nil` forces a first pass.
    private var lastSignature: IndicatorViewModel.RenderSignature?
    /// The frame the shadow was invalidated for — skip re-invalidating
    /// per render (`docs/ui-motion.md`).
    private var lastFrame: NSRect?
    /// The content case rendered last — content swaps crossfade.
    private var lastRenderedContent: IndicatorContent?
    /// The hover state rendered last — `applyHover` is a no-op repeat.
    private var lastHover: Bool?

    /// Hides the panel with no animation — teardown path.
    public func hideImmediately() {
        resetMicMorph()
        micSeedDiameter = nil
        dock.layer?.mask = nil
        floatingMic?.completePillHandoff()
        orderOut(nil)
        alphaValue = 0
        onScreen = false
    }

    // MARK: - configuration

    private func configurePanel() {
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = false
        ignoresMouseEvents = false
        isOpaque = false
        backgroundColor = .clear
        // No window shadow — on a transparent borderless panel it
        // traces the whole dock's silhouette, reading as a stray
        // outline around icon + pill (founder review).
        hasShadow = false
    }

    private func configureContents() {
        dock.wantsLayer = true
        contentView = dock

        dock.onHoverChange = { [viewModel] in
            viewModel.hovered = $0
        }
        dock.onClick = { [weak self] in
            guard let self else { return }
            // In the permission-error state the whole dock is the
            // button — a click opens Settings, not a dismiss.
            if viewModel.content == .noPermission {
                onOpenSettings()
            } else {
                viewModel.dismiss()
            }
        }
        iconView.imageScaling = .scaleProportionallyUpOrDown
        waveformView.hoverLeftEdge = DockLayout.hoverLeftEdge(
            controlCount: bandControls.count
        )
        // Each display frame moves the tape's quiet line and eases the
        // preview's hover edge in step with the tail and control tints.
        waveformView.onFrame = { [weak self] now in
            self?.previewFrame(now: now)
        }

        timerLabel.font = .systemFont(ofSize: 12.5, weight: .regular)
        timerLabel.textColor = DockLayout.accent
        timerLabel.alignment = .center

        configurePreviewClip()

        messageLabel.font = .systemFont(ofSize: 11.5)
        messageLabel.textColor = .white
        messageLabel.lineBreakMode = .byWordWrapping
        messageLabel.maximumNumberOfLines = 0

        glyphView.imageScaling = .scaleProportionallyUpOrDown

        settingsButton.title = String(localized: "Open Settings")
        settingsButton.bezelStyle = .rounded
        settingsButton.controlSize = .small
        settingsButton.font = .systemFont(ofSize: 11)
        settingsButton.target = self
        settingsButton.action = #selector(openAccessibilitySettings)

        // The dock splits into two fades: the band group carries
        // everything the clip reveals; the tile group carries the
        // icon + × so they fade on their own clock. Frames stay in
        // dock coordinates — both groups are sized to `dock.bounds`
        // in `layoutContents`.
        bandGroup.wantsLayer = true
        tileGroup.wantsLayer = true
        for subview in [
            band, waveformView, previewClip,
            timerLabel, transcribingDots, glyphView, messageLabel,
            settingsButton
        ] + bandControls {
            bandGroup.addSubview(subview)
        }
        for subview in [iconTile, iconView, cancelButton] {
            tileGroup.addSubview(subview)
        }
        dock.addSubview(bandGroup)
        dock.addSubview(tileGroup)
    }

    /// The two-tone preview string — committed words solid white,
    /// in-flight words dimmer and slightly slanted (`docs/ui.md` live
    /// preview).
    static func previewText(
        committed: String, interim: String
    ) -> NSAttributedString {
        let committedColor = NSColor.white.withAlphaComponent(0.95)
        let interimColor = NSColor.white.withAlphaComponent(0.55)
        let text = NSMutableAttributedString(
            string: committed,
            attributes: [
                .font: previewFont,
                .foregroundColor: committedColor
            ]
        )
        text.append(NSAttributedString(
            string: (needsGap(committed, interim) ? " " : "") + interim,
            attributes: [
                .font: previewFont,
                .foregroundColor: interimColor,
                .obliqueness: 0.15
            ]
        ))
        return text
    }

    /// The preview's type — 11.5 pt system.
    private static let previewFont = NSFont.systemFont(ofSize: 11.5)

    /// One plain space between the two tones — unless either side
    /// already carries the whitespace or is empty.
    private static func needsGap(_ committed: String, _ interim: String) -> Bool {
        guard let last = committed.last, let first = interim.first else { return false }
        return last.isWhitespace == false && first.isWhitespace == false
    }

    /// SF Symbol lookup with an explicit empty fallback — a missing
    /// symbol degrades to an invisible glyph, never a crash.
    static func symbolImage(_ name: String, description: String, color: NSColor) -> NSImage {
        let palette = NSImage.SymbolConfiguration(paletteColors: [color])
        let image = NSImage(
            systemSymbolName: name, accessibilityDescription: description
        )?.withSymbolConfiguration(palette) ?? NSImage()
        image.size = NSSize(width: 11, height: 11)
        return image
    }

    // MARK: - visibility animation

    private func conceal() {
        guard onScreen else {
            alphaValue = 0
            orderOut(nil)
            return
        }
        // The mic owns the head — the pill folds back into the dot
        // instead of travelling off the edge. `false` means snap
        // (reduced motion): hide now, hand back immediately.
        if floatingMic?.pillHasControl == true {
            if playMicFold() == false {
                finishConceal()
                floatingMic?.completePillHandoff()
            }
            return
        }
        var exit = frame
        exit.origin.y += viewModel.anchoredToTop ? Self.travelDistance : -Self.travelDistance
        if viewModel.usesSpring {
            animateFrame(to: exit, alpha: 0) { [weak self] in
                self?.finishConcealOnMainActor()
            }
        } else {
            // Reduced motion: no travel, a short alpha crossfade only.
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                animator().alphaValue = 0
            } completionHandler: { [weak self] in
                self?.finishConcealOnMainActor()
            }
        }
    }

    /// Animation completion entry point — `NSAnimationContext`
    /// completion handlers run on the main thread but are statically
    /// nonisolated, so the hop is made explicit.
    private nonisolated func finishConcealOnMainActor() {
        MainActor.assumeIsolated {
            finishConceal()
        }
    }

    /// Orders the panel out once a hide animation settles — but only if
    /// the model still wants it hidden (a re-present mid-animation wins).
    /// `internal` so the mic-fold completion can reuse it.
    func finishConceal() {
        guard viewModel.isVisible == false else { return }
        orderOut(nil)
        onScreen = false
    }

    /// The frame a `present`/`conceal` is animating toward — repeat
    /// requests for the same target are ignored so an in-flight spring
    /// is never restarted by an unrelated update.
    var pendingTarget: NSRect?

    /// Animates frame + alpha with the spring approximated as ease-out,
    /// or snaps geometry and crossfades alpha under reduced motion.
    /// `completion` is `@Sendable` because `NSAnimationContext` requires
    /// it — call sites capture `self` weakly and hop via
    /// `finishConcealOnMainActor`.
    func animateFrame(to rect: NSRect, alpha: CGFloat, completion: (@Sendable () -> Void)? = nil) {
        guard pendingTarget != rect || alpha == 0 else { return }
        pendingTarget = rect
        if viewModel.usesSpring {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = viewModel.springDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().setFrame(rect, display: true)
                animator().alphaValue = alpha
            }, completionHandler: completion)
        } else {
            setFrame(rect, display: true)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                animator().alphaValue = alpha
            }
            completion?()
        }
    }

    func targetFrame() -> NSRect? {
        // A visible launcher (or one mid-handoff) anchors the morph to
        // its own display; otherwise the main screen wins as before.
        guard let screen = floatingMic?.anchorScreen ?? NSScreen.main ?? NSScreen.screens.first
        else { return nil }
        let visible = screen.visibleFrame
        let size = NSSize(width: viewModel.width, height: viewModel.height)
        // The band centers on the screen, not the whole dock — the
        // icon tile floats off-center to the left (founder review).
        // The band centers on the screen at whatever width it
        // currently is — the icon tile stays outside the centering
        // (`docs/ui.md` live preview).
        let originX = visible.midX - DockLayout.bandCenterX(dockWidth: viewModel.width)
        let originY = viewModel.anchoredToTop
            ? visible.maxY - viewModel.edgeInset - size.height
            : visible.minY + viewModel.edgeInset
        return NSRect(origin: NSPoint(x: originX, y: originY), size: size)
    }

    // MARK: - button actions

    @objc private func stopPressed() {
        viewModel.stop()
    }

    @objc private func cancelPressed() {
        // On an amber notice the tile × dismisses — it is not the
        // listening cancel.
        if case .result(.xmark, _, _) = viewModel.content {
            viewModel.dismiss()
            return
        }
        viewModel.cancel()
    }

    @objc private func openAccessibilitySettings() {
        onOpenSettings()
    }

}

/// Content + frame layout, kept out of the type body for readability —
/// every function re-reads `viewModel` and is driven by `apply()`.
extension IndicatorPanel {

    func updateContents() {
        iconView.image = viewModel.appIcon
        timerLabel.stringValue = viewModel.timerText

        for view in [
            iconTile, iconView, waveformView, previewClip, timerLabel,
            transcribingDots, glyphView, messageLabel, cancelButton,
            settingsButton
        ] + bandControls {
            view.isHidden = true
        }
        transcribingDots.stop()

        switch viewModel.content {
        case .listening:
            showListening()
        case .working:
            showMessage(String(localized: "Transcribing"), style: .normal, singleLine: true)
            messageLabel.alignment = .center
            transcribingDots.isHidden = false
            transcribingDots.start(reduceMotion: viewModel.shouldReduceMotion)
        case let .result(.xmark, text, style):
            showNotice(text, style: style)
        case let .result(icon, text, style):
            showMessage(text, style: style, singleLine: true)
            messageLabel.alignment = .center
            // Only the green check draws in-band — the amber mark moved
            // into the notice's dismiss tile (`docs/ui.md`).
            glyphView.isHidden = icon != .checkmark
            glyphView.image = icon == .checkmark
                ? Self.symbolImage(
                    "checkmark", description: String(localized: "Done"), color: .systemGreen
                )
                : nil
        case .noPermission:
            showMessage(
                String(localized: "Copied · press ⌘V"),
                style: .amber, singleLine: true
            )
            messageLabel.alignment = .left
            messageLabel.font = .systemFont(ofSize: 11.5)
            settingsButton.isHidden = false
        }
        viewModel.announceContentIfNeeded()
    }

}
