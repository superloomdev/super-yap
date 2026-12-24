//
//  GlassPolicy.swift
//  Glass module: The material decision shared by AppKit and SwiftUI surfaces.
//

/// The surface a view draws — real Liquid Glass or the frosted
/// fallback (`docs/platform/native-ui.md` D11).
public enum GlassMaterial: Equatable, Sendable {

    /// `NSGlassEffectView` / `.glassEffect`.
    case glass
    /// `FrostedSurface` / `.regularMaterial`.
    case fallback

}

/// The one decision: glass only when the SDK has it, Reduce
/// Transparency is off, and the caller is not forcing the fallback
/// (the sample's material-comparison switch).
public enum GlassPolicy {

    /// Resolves the material for one surface.
    public static func resolve(
        isGlassAvailable: Bool,
        reduceTransparency: Bool,
        forceFallback: Bool
    ) -> GlassMaterial {
        isGlassAvailable && reduceTransparency == false && forceFallback == false ? .glass : .fallback
    }

}
