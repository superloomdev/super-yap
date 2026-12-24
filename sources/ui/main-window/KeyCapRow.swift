//
//  KeyCapRow.swift
//  Main window module: A run of keycaps joined by a small secondary `+` — the shared look.
//

import KeyboardShortcuts
import SwiftUI

/// A run of keycaps joined by a small secondary `+` — the shared look
/// for the hotkey recorder, the status bar, and the Practice hint
/// (`docs/ui.md` "Shared components").
struct KeyCapRow: View {

    /// Splits a shortcut into keycap glyphs: one cap per modifier glyph
    /// from `modifiers.description`, then the key — rendered "Space"
    /// when it is the space bar (`docs/ui.md`). Shared by the status
    /// strip and the Practice hint.
    nonisolated static func caps(for shortcut: KeyboardShortcuts.Shortcut) -> [String] {
        let modifiers = shortcut.modifiers.description
        var caps = modifiers.map(String.init)
        let key = String(shortcut.description.dropFirst(modifiers.count))
        // The package renders the space bar as the open-box glyph "⎵"
        // (or a literal space); the cap shows the word (`docs/ui.md`).
        caps.append(key == " " || key == "⎵" ? "Space" : key)
        return caps
    }

    /// Glyph labels, one per cap.
    let caps: [String]
    /// Cap height in points — 18 everywhere (the status strip's size).
    var size: CGFloat = 18
    /// Optional tint overriding border + glyph color (state cues).
    var tint: Color?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(caps.enumerated()), id: \.offset) { index, cap in
                if index > 0 {
                    Text("+")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                KeyCap(glyph: cap, size: size, tint: tint)
            }
        }
    }

}

/// One keycap — a `size` pt glyph box, Liquid Glass on macOS 26+,
/// a subtle filled stroke below it (`docs/ui.md`). `tint` recolors
/// border + text — the status strip's green/amber state cue.
struct KeyCap: View {

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let glyph: String
    var size: CGFloat = 18
    var tint: Color?

    var body: some View {
        Text(glyph)
            .font(size <= 18 ? .caption : .callout)
            .foregroundStyle(tint ?? Color(nsColor: .labelColor))
            .padding(.horizontal, 6)
            .frame(height: size)
            .modifier(CapSurface(tint: tint, reduceTransparency: reduceTransparency))
    }

}

/// The cap's background: `.glassEffect` where the system draws it,
/// primary-6% fill + 0.5 pt separator stroke below macOS 26.
private struct CapSurface: ViewModifier {

    let tint: Color?
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        let useGlass = GlassPolicy.resolve(
            isGlassAvailable: true,
            reduceTransparency: reduceTransparency, forceFallback: false
        ) == .glass
        if #available(macOS 26, *), useGlass {
            content.glassEffect(
                .regular,
                in: RoundedRectangle(cornerRadius: 5)
            )
        } else {
            content
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(
                            tint ?? Color(nsColor: .separatorColor),
                            lineWidth: 0.5
                        )
                )
        }
    }

}
