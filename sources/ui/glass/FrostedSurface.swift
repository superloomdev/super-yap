//
//  FrostedSurface.swift
//  Glass module: The pre-macOS-26 frosted stand-in for `NSGlassEffectView`.
//

import AppKit

/// The macOS 14–25 glass stand-in: a plain `NSVisualEffectView`
/// capsule masked to the band's or tile's radius — the same quiet,
/// dark, see-through surface the inactive Liquid Glass shows, with no
/// border or highlight of its own (`docs/ui.md` "Geometry & material").
/// Also the "Fallback material" preview path on macOS 26+.
final class FrostedSurface: NSVisualEffectView {

    /// Rounded-rect radius — applied via `maskImage` so the material
    /// itself clips to the shape.
    var cornerRadius: CGFloat = 10 {
        didSet { needsLayout = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        maskImage = Self.roundedMask(size: bounds.size, radius: cornerRadius)
    }

    /// A black rounded-rect image — `maskImage` clips the material to
    /// the shape, corners fixed when the mask stretches.
    private static func roundedMask(size: NSSize, radius: CGFloat) -> NSImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(
                roundedRect: rect, xRadius: radius, yRadius: radius
            ).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(
            top: radius, left: radius, bottom: radius, right: radius
        )
        return image
    }

}
