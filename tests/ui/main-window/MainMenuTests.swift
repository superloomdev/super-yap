//
//  MainMenuTests.swift
//  Main window module tests.
//

import AppKit
@testable import SuperYap
import Testing

/// The main menu contract — a standard Edit menu is the only way ⌘V
/// (typed or synthetic) reaches the app's own text fields
/// (`docs/research.md`).
@Suite("MainMenu")
@MainActor
struct MainMenuTests {

    @Test("the Edit menu carries a real Paste ⌘V item")
    func pasteItem() {
        MainMenu.install(openAbout: {})
        let edit = NSApplication.shared.mainMenu?.items
            .first { $0.title == "Edit" }?.submenu
        let paste = edit?.items.first { $0.keyEquivalent == "v" }
        #expect(paste?.keyEquivalentModifierMask == .command)
        #expect(paste?.action == #selector(NSText.paste(_:)))
    }

}
