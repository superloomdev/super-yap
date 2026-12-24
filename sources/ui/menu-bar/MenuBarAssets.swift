//
//  MenuBarAssets.swift
//  Menu bar module: Asset-catalog names for the menu-bar glyph.
//

import Foundation

/// Asset-catalog names for the menu-bar glyph (`docs/ui.md` "Menu bar
/// item"). The listening glyph is `StatusMark`'s drawn frames instead
/// of a catalog imageset. Kept free of AppKit so it stays
/// unit-testable.
public enum MenuBarAssets {

    /// The imageset name for a state. `.recording` has no live catalog
    /// user — `StatusMark` draws the listening frames — so the name is
    /// a dormant fallback only.
    public static func imageName(for state: MenuIconState) -> String {
        switch state {
        case .idle: "menubar-idle"
        case .transcribing: "menubar-transcribing"
        case .attention: "menubar-attention"
        case .recording: "menubar-recording-0"
        }
    }

    /// Whether the glyph renders as a template image — every state is
    /// template so the menu bar supplies its own tint (`docs/ui.md`).
    public static func isTemplate(for _: MenuIconState) -> Bool {
        true
    }

}
