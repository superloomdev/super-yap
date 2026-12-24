//
//  GlassSurfaceFactory.swift
//  Glass module: Builds the AppKit band and icon surfaces for the indicator.
//

import AppKit

/// The AppKit glass entry point — the panel's band and icon tile
/// (`docs/ui.md` "Geometry & material"). Reads Reduce Transparency live.
@MainActor
public enum GlassSurfaceFactory {

    /// `NSGlassEffectView` (radius, untinted) where `GlassPolicy` resolves
    /// `.glass`; `FrostedSurface` (radius) otherwise.
    public static func makeSurface(radius: CGFloat, forceFallback: Bool) -> NSView {
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let useGlass = GlassPolicy.resolve(
            isGlassAvailable: true,
            reduceTransparency: reduceTransparency,
            forceFallback: forceFallback
        ) == .glass
        if #available(macOS 26, *), useGlass {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            glass.tintColor = nil
            if #available(macOS 27, *) {
                glass.effectIsInteractive = true
            }
            return glass
        }
        let surface = FrostedSurface()
        surface.cornerRadius = radius
        return surface
    }

}
