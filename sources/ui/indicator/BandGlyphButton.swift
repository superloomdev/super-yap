//
//  BandGlyphButton.swift
//  Indicator module: The bare glyph hit buttons on the pill — × in the icon tile, ■ and future controls in the band.
//

import AppKit

/// A white glyph on a quiet tint. While the pill is hovered every
/// control shows a resting tint in the shape of its slot
/// (`Highlight`) so it reads as clickable; the one under the pointer
/// brightens. Both tints sit `DockLayout.controlInset` inside the slot
/// (`docs/ui.md` hover controls).
final class BandGlyphButton: NSButton {

    /// The shape of the hover tint — the slot the button sits in.
    enum Highlight {

        /// A circle inset in the slot — the toolbar-button hover of
        /// macOS 26, for every band slot.
        case circle
        /// A rounded square inset in the icon tile.
        case tile

    }

    /// Which glyph the button draws.
    enum Glyph {

        /// ■ stop square at the zone's center.
        case stop
        /// ✕ mark at the zone's center.
        case cancel

    }

    /// The slot shape the hover tint fills.
    let highlight: Highlight

    /// The glyph drawn now.
    var glyph: Glyph {
        didSet { needsDisplay = true }
    }

    /// The resting tint while the pill is hovered, and the brighter
    /// tint under the pointer.
    private static let restingAlpha: CGFloat = 0.10
    private static let hotAlpha: CGFloat = 0.22

    /// Whether the pointer is over the button — picks the tint.
    private var isHot = false {
        didSet { needsDisplay = true }
    }

    /// Creates a transparent button for `glyph` in a `highlight`-shaped
    /// slot — the caller wires `target`/`action`. `description` is the
    /// accessibility label and the native tooltip.
    init(highlight: Highlight, glyph: Glyph, description: String) {
        self.highlight = highlight
        self.glyph = glyph
        super.init(frame: .zero)
        isBordered = false
        title = ""
        toolTip = description
        setAccessibilityLabel(description)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func draw(_: NSRect) {
        if isEnabled {
            drawHighlight()
        }
        DockLayout.accent.set()
        // All glyphs draw in the same 8×8 box — siblings.
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        switch glyph {
        case .stop:
            NSBezierPath(
                roundedRect: NSRect(
                    x: center.x - 4, y: center.y - 4,
                    width: 8, height: 8
                ),
                xRadius: 1.8, yRadius: 1.8
            ).fill()
        case .cancel:
            // 7 pt diagonal — optically matches the 8 pt square; a
            // corner-to-corner stroke at the same box size reads larger
            // (SF Symbols pairs xmark smaller than fill shapes).
            let path = NSBezierPath()
            path.move(to: NSPoint(x: center.x - 3.5, y: center.y - 3.5))
            path.line(to: NSPoint(x: center.x + 3.5, y: center.y + 3.5))
            path.move(to: NSPoint(x: center.x + 3.5, y: center.y - 3.5))
            path.line(to: NSPoint(x: center.x - 3.5, y: center.y + 3.5))
            path.lineWidth = 1.7
            path.lineCapStyle = .round
            path.stroke()
        }
    }

    /// The slot tint — same inset, same alphas for every control so ×
    /// and ■ read and answer hover identically.
    private func drawHighlight() {
        Self.drawHighlight(in: bounds, shape: highlight, isHot: isHot)
    }

    /// The tint geometry shared with the sample's mic launcher —
    /// a `Highlight`-shaped fill inset by `DockLayout.controlInset`
    /// at the resting or hot alpha.
    static func drawHighlight(in bounds: NSRect, shape: Highlight, isHot: Bool) {
        NSColor.white
            .withAlphaComponent(isHot ? hotAlpha : restingAlpha)
            .setFill()
        let inset = DockLayout.controlInset
        let side = min(bounds.width, bounds.height) - inset * 2
        let square = NSRect(
            x: bounds.midX - side / 2, y: bounds.midY - side / 2,
            width: side, height: side
        )
        switch shape {
        case .circle:
            NSBezierPath(ovalIn: square).fill()
        case .tile:
            let radius = DockLayout.iconTileRadius - inset
            NSBezierPath(roundedRect: square, xRadius: radius, yRadius: radius).fill()
        }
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
        isHot = true
    }

    override func mouseExited(with _: NSEvent) {
        isHot = false
    }

    /// The panel never activates — answer the first click.
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        discardCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

}
