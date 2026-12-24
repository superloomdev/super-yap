//
//  ShortcutMatcher.swift
//  Hotkey module: Pure match between a tapped key-down and the registered shortcut —.
//

import CoreGraphics
import KeyboardShortcuts

/// Pure match between a tapped key-down and the registered shortcut —
/// the menu-open path in `HotkeyService` (`docs/flows.md`). Compares
/// the key code and the four modifier bits; Caps Lock and Fn never
/// count.
enum ShortcutMatcher {

    /// `keyCode`/`flags` come straight from the `CGEvent`.
    static func matches(
        keyCode: Int64,
        flags: CGEventFlags,
        shortcut: KeyboardShortcuts.Shortcut
    ) -> Bool {
        guard keyCode == Int64(shortcut.carbonKeyCode) else { return false }
        let want = shortcut.modifiers
        return flags.contains(.maskCommand) == want.contains(.command)
            && flags.contains(.maskAlternate) == want.contains(.option)
            && flags.contains(.maskControl) == want.contains(.control)
            && flags.contains(.maskShift) == want.contains(.shift)
    }

}
