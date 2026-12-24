//
//  FloatingMicButton.swift
//  Indicator module: the floating mic launcher dot.
//

import AppKit
import Observation

/// The floating mic launcher (`docs/ui.md` "Floating Mic Button") —
/// the pill's band-center dot at rest, behind
/// `settings.showsFloatingMicButton` (off by default; Hidden
/// placement always wins). A 5 pt indigo core inside a faint 9 pt
/// ring sits exactly where the band's middle lands; hover grows the
/// pill's tile-sized glass circle around that same center through a
/// centered mask, with an inset hover tint and mic symbol, and a
/// click starts a dictation through the composition's `onStart` —
/// no app activation, no synthesized OS input. On a take the dot
/// becomes the pill through the unfold handoff in `PillMorph`; on
/// exit the fold hands it back.
/// The launcher panel — same "float above everything, never
/// activate" contract as `IndicatorPanel`.
final class MicPanel: NSPanel {

    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }

}

/// The hit view — a 30×34 `FirstMouseButton` that also reports
/// pointer entry/exit for the glass-mic reveal.
final class MicHoverButton: FirstMouseButton {

    /// Fires on cursor enter/exit — drives the mic reveal.
    var onHoverChange: ((Bool) -> Void)?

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

}

/// The mic circle's inset tint — the exact `BandGlyphButton` hot
/// `.circle` treatment, so the launcher's hover reads identically
/// to a band control under the pointer.
final class MicTintView: NSView {

    override var isOpaque: Bool {
        false
    }

    override func draw(_: NSRect) {
        BandGlyphButton.drawHighlight(
            in: bounds, shape: .circle, isHot: true
        )
    }

}

@MainActor
final class FloatingMicButton {

    /// The fixed hit rect — the only place a click does anything.
    private static let hitSize = NSSize(width: 30, height: 34)
    /// The resting ring's diameter — the reveal's small end and the
    /// unfold's small seed.
    static let ringSize: CGFloat = 9
    /// The resting core's diameter — `DockLayout.headCore` filled.
    static let coreSize: CGFloat = 5
    /// The ring's stroke — faint enough to read as a gap, not a halo.
    static let ringStroke: CGFloat = 0.75
    /// The hover reveal — a 26 pt glass circle + 13 pt mic glyph,
    /// matching the pill's tile size.
    static let circleSize: CGFloat = 26
    static let micSize: CGFloat = 13
    /// Edge inset mirroring `IndicatorViewModel.edgeInset`.
    static let edgeInset: CGFloat = 8
    /// The reveal's duration — one centered outward bloom.
    static let revealDuration: CFTimeInterval = 0.14

    private let dictation: any DictationCoordinating
    private let settings: any SettingsProviding
    let reduceMotion: any ReduceMotionChecking
    /// Reads the sample's fallback-material switch for the glass —
    /// always false in production.
    private let fallback: () -> Bool
    /// The start verb — the composition's direct coordinator start.
    let onStart: () -> Void

    private let panel = MicPanel(
        contentRect: NSRect(origin: .zero, size: hitSize),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    /// The resting core — 5 pt filled indigo, faded out under the
    /// growing circle.
    let coreView = NSView()
    /// The ring — one permanent outline that grows 9→26 in exact
    /// sync with the reveal mask, so rest and hover share a single
    /// geometric center instead of two crossfaded origins.
    let outline = CAShapeLayer()
    let outlineHost = NSView()
    /// The revealed circle — a fixed 30×34 view clipped by
    /// `revealMask`; the circle grows around the center, never
    /// scales.
    let hoverGroup = NSView()
    /// Clips `hoverGroup` to a centered circle, 9 pt → 26 pt.
    let revealMask = CAShapeLayer()
    var glassView = NSView()
    /// The inset hover tint — the same hot circle a band control
    /// shows under the pointer.
    let hoverTint = MicTintView()
    let micView = NSImageView()
    let micButton = MicHoverButton()

    private var observing = false
    /// The pointer's current position over the hit rect — a stale
    /// fade-out completion must not hide a re-entered reveal.
    var isHovered = false
    /// The pill owns the band center between `beginPillHandoff` and
    /// `completePillHandoff` — the dot stays hidden while it does.
    private(set) var pillHasControl = false
    /// Repositioning follows `NSScreen` parameter changes only while
    /// the launcher is on screen.
    private var screenObserver: NSObjectProtocol?

    /// Whether the launcher is armed — the persisted setting shared
    /// by the menu item, the Settings row, and the sample controls.
    /// Off by default; Hidden placement still wins.
    var isEnabled: Bool {
        settings.showsFloatingMicButton
    }

    /// The launcher's screen — read by the pill's placement while
    /// the dot is visible or mid-handoff, so a morph lands on the
    /// same display the dot sat on.
    var anchorScreen: NSScreen? {
        panel.isVisible || pillHasControl ? panel.screen : nil
    }

    /// Creates the launcher.
    /// - Parameters:
    ///   - dictation: the coordinator whose state gates visibility.
    ///   - settings: placement + the shared enable flag, read live.
    ///   - reduceMotion: gates the reveal animation.
    ///   - fallback: the sample's material switch, read live.
    ///   - onStart: runs on a mic click — the composition's take verb.
    init(
        dictation: any DictationCoordinating,
        settings: any SettingsProviding,
        reduceMotion: any ReduceMotionChecking,
        fallback: @escaping () -> Bool,
        onStart: @escaping () -> Void
    ) {
        self.dictation = dictation
        self.settings = settings
        self.reduceMotion = reduceMotion
        self.fallback = fallback
        self.onStart = onStart
        configurePanel()
        configureContents()
    }

    /// Begins observing the coordinator — the launcher is always
    /// attached; `isEnabled` decides whether the dot shows.
    func start() {
        guard observing == false else { return }
        observing = true
        observe()
        sync()
    }

    /// Stops observing and hides the launcher, releasing any stale
    /// handoff.
    func stop() {
        observing = false
        pillHasControl = false
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        panel.orderOut(nil)
    }

    /// Drops a stale handoff — the fallback-material rebuild swaps the
    /// pill, so any in-flight morph's ownership dies with it.
    func resetHandoff() {
        pillHasControl = false
        sync()
    }

    /// Rebuilds the hover circle's surface — the sample's "Fallback
    /// material" switch rebuilds the indicator's surfaces, and the
    /// launcher follows (`SampleComposition.rebuildIndicator`).
    func refreshMaterial() {
        glassView.removeFromSuperview()
        glassView = GlassSurfaceFactory.makeSurface(
            radius: Self.circleSize / 2, forceFallback: fallback()
        )
        glassView.frame = circleFrame()
        hoverGroup.addSubview(glassView, positioned: .below, relativeTo: hoverTint)
    }

    /// The pill's unfold asks for the seed: the last actually
    /// rendered mask diameter (26 while the mic circle is revealed,
    /// an intermediate value mid-reveal, 9 for the resting ring). The
    /// launcher hands the center over and leaves the screen — the
    /// pill's mask plays the continuity.
    func beginPillHandoff() -> CGFloat {
        pillHasControl = true
        let presented = (revealMask.presentation()?.path ?? revealMask.path)?
            .boundingBoxOfPath.width ?? Self.ringSize
        let diameter = min(Self.circleSize, max(Self.ringSize, presented))
        panel.orderOut(nil)
        setHovered(false, animated: false)
        return diameter
    }

    /// The pill's fold hands the center back — re-check the gates
    /// (toggle/placement/state may have moved during the take).
    func completePillHandoff() {
        pillHasControl = false
        sync()
    }

    // MARK: - visibility

    /// Re-evaluates visibility — called by observation and the
    /// sample's material pokes. The dot exists only while idle,
    /// enabled, and not hidden, and only while the pill is not
    /// holding the center.
    func sync() {
        guard observing, isEnabled, settings.indicatorPlacement != .hidden else {
            orderOut()
            return
        }
        guard dictation.state == .idle else {
            // An active take is starting — the pill's unfold orders
            // the launcher out through `beginPillHandoff`, so it
            // stays as the seed until the panel actually takes the
            // center.
            return
        }
        guard pillHasControl == false else { return }
        orderIn()
    }

    /// One observation pass: read the state and both settings,
    /// re-sync on the next turn.
    private func observe() {
        guard observing else { return }
        withObservationTracking {
            _ = dictation.state
            _ = settings.showsFloatingMicButton
            _ = settings.indicatorPlacement
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.sync()
                self?.observe()
            }
        }
    }

    /// Places the panel and orders it in with the resting dot. A
    /// re-sync while already ordered in only repositions — the
    /// reveal state survives a pure observation/UI option change.
    private func orderIn() {
        if panel.isVisible == false {
            setHovered(false, animated: false)
        }
        reposition()
        panel.orderFront(nil)
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.reposition()
                }
            }
        }
    }

    /// Hides the panel and resets the reveal to the resting dot.
    private func orderOut() {
        panel.orderOut(nil)
        setHovered(false, animated: false)
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
    }

    /// Centers the 30×34 hit rect on the band's geometric middle —
    /// `bandRect.midX` minus the point the pill centers on screen,
    /// so the resting dot sits where the unfold's seed is drawn.
    /// The edge inset matches the pill's, so the morph travels zero
    /// points.
    private func reposition() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let width = IndicatorViewModel.dockWidth
        let band = DockLayout.bandRect(
            dockWidth: width, dockHeight: DockLayout.size.height
        )
        let offset = band.midX - DockLayout.bandCenterX(dockWidth: width)
        let origin = NSPoint(
            x: visible.midX + offset - Self.hitSize.width / 2,
            y: settings.indicatorPlacement == .top
                ? visible.maxY - Self.edgeInset - Self.hitSize.height
                : visible.minY + Self.edgeInset
        )
        panel.setFrame(NSRect(origin: origin, size: Self.hitSize), display: false)
    }

    // MARK: - configuration

    private func configurePanel() {
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = false
        panel.ignoresMouseEvents = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
    }

    private func configureContents() {
        let content = NSView(frame: NSRect(origin: .zero, size: Self.hitSize))
        content.wantsLayer = true
        panel.contentView = content

        // The resting core — a 5 pt indigo fill the reveal fades out.
        let core = CALayer()
        core.frame = centered(Self.coreSize)
        core.cornerRadius = Self.coreSize / 2
        core.backgroundColor = DockLayout.headCore.cgColor
        coreView.wantsLayer = true
        coreView.layer?.addSublayer(core)

        // The hover circle — a fixed 30×34 canvas revealed by a
        // centered circle mask, so the bloom stays centered.
        hoverGroup.frame = content.bounds
        hoverGroup.wantsLayer = true
        hoverGroup.isHidden = true
        revealMask.frame = hoverGroup.bounds
        revealMask.path = circlePath(Self.ringSize)
        hoverGroup.layer?.mask = revealMask

        glassView = GlassSurfaceFactory.makeSurface(
            radius: Self.circleSize / 2, forceFallback: fallback()
        )
        glassView.frame = circleFrame()

        // The inset tint — the control-slot hot circle drawn by the
        // shared `BandGlyphButton` path, inside the 26 pt circle.
        hoverTint.frame = circleFrame()
        hoverTint.wantsLayer = true
        hoverTint.layer?.opacity = 0

        micView.wantsLayer = true
        micView.imageScaling = .scaleProportionallyUpOrDown
        micView.image = Self.micImage()
        micView.frame = NSRect(
            x: Self.hitSize.width / 2 - Self.micSize / 2,
            y: Self.hitSize.height / 2 - Self.micSize / 2,
            width: Self.micSize, height: Self.micSize
        )
        micView.layer?.opacity = 0
        // Decorative — the button carries the AX label.
        micView.setAccessibilityElement(false)

        // The ring — one outline shared by rest and hover; it lives
        // on an unmasked host so the rim never clips inside the mask.
        outlineHost.frame = content.bounds
        outlineHost.wantsLayer = true
        outline.frame = CGRect(origin: .zero, size: Self.hitSize)
        outline.path = circlePath(Self.ringSize)
        outline.fillColor = nil
        outline.lineWidth = Self.ringStroke
        outline.strokeColor = DockLayout.headCore
            .withAlphaComponent(0.43).cgColor
        outlineHost.layer?.addSublayer(outline)

        micButton.frame = content.bounds
        micButton.isBordered = false
        micButton.title = ""
        micButton.target = self
        micButton.action = #selector(micPressed)
        micButton.toolTip = String(localized: "Start dictation")
        micButton.setAccessibilityLabel(String(localized: "Start dictation"))
        micButton.onHoverChange = { [weak self] hovering in
            self?.setHovered(hovering)
        }

        content.addSubview(coreView)
        hoverGroup.addSubview(glassView)
        hoverGroup.addSubview(hoverTint)
        hoverGroup.addSubview(micView)
        content.addSubview(hoverGroup)
        content.addSubview(outlineHost)
        content.addSubview(micButton)
    }

    /// A square frame centered in the hit rect — layer space.
    func centered(_ side: CGFloat) -> CGRect {
        CGRect(
            x: Self.hitSize.width / 2 - side / 2,
            y: Self.hitSize.height / 2 - side / 2,
            width: side, height: side
        )
    }

    /// A centered circle path — the reveal mask and the ring share
    /// this one geometric origin.
    func circlePath(_ diameter: CGFloat) -> CGPath {
        CGPath(ellipseIn: centered(diameter), transform: nil)
    }

    /// The hover circle's frame — 26 pt centered on the hit rect.
    func circleFrame() -> NSRect {
        NSRect(
            x: Self.hitSize.width / 2 - Self.circleSize / 2,
            y: Self.hitSize.height / 2 - Self.circleSize / 2,
            width: Self.circleSize, height: Self.circleSize
        )
    }

    /// The white `mic.fill` symbol at the reveal's size — the palette
    /// configuration tints it, so no template/dark-mode branch is
    /// needed.
    private static func micImage() -> NSImage {
        let palette = NSImage.SymbolConfiguration(paletteColors: [.white])
        let image = NSImage(
            systemSymbolName: "mic.fill", accessibilityDescription: nil
        )?.withSymbolConfiguration(palette) ?? NSImage()
        image.size = NSSize(width: micSize, height: micSize)
        return image
    }

}
