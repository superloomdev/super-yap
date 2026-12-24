//
//  ShortcutMatcherTests.swift
//  Hotkey module tests.
//

import CoreGraphics
import KeyboardShortcuts
@testable import SuperYap
import Testing

/// `ShortcutMatcher` — the pure key-down match behind the menu-open
/// shortcut path (`docs/flows.md`).
struct ShortcutMatcherTests {

    private let optionSpace = KeyboardShortcuts.Shortcut.toggleDefault

    @Test("keyCode plus the four modifier flags must all match")
    func exactMatch() {
        let key = KeyboardShortcuts.Key.space
        let flags = CGEventFlags.maskAlternate
        #expect(ShortcutMatcher.matches(
            keyCode: Int64(key.rawValue), flags: flags,
            shortcut: optionSpace
        ))
    }

    @Test("a wrong key code does not match")
    func wrongKey() {
        #expect(ShortcutMatcher.matches(
            keyCode: Int64(KeyboardShortcuts.Key.a.rawValue),
            flags: .maskAlternate, shortcut: optionSpace
        ) == false)
    }

    @Test("a missing or extra modifier does not match")
    func wrongModifiers() {
        let key = Int64(KeyboardShortcuts.Key.space.rawValue)
        #expect(ShortcutMatcher.matches(
            keyCode: key, flags: [], shortcut: optionSpace
        ) == false)
        #expect(ShortcutMatcher.matches(
            keyCode: key, flags: [.maskAlternate, .maskCommand],
            shortcut: optionSpace
        ) == false)
    }

    @Test("Caps Lock and Fn never count")
    func ignoresCapsLockAndFn() {
        let key = Int64(KeyboardShortcuts.Key.space.rawValue)
        #expect(ShortcutMatcher.matches(
            keyCode: key,
            flags: [.maskAlternate, .maskAlphaShift, .maskSecondaryFn],
            shortcut: optionSpace
        ))
    }

}
