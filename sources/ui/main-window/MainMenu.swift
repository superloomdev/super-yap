//
//  MainMenu.swift
//  Main window module: Builds the app's main menu — app, Edit, window, and Help items.
//

import AppKit

/// Builds the app's main menu (`docs/ui.md` "Main menu"): app, Edit,
/// Window. Without an Edit menu no key equivalent reaches the app's own
/// text fields — ⌘V is a menu-item action, not a first-responder default.
@MainActor
public enum MainMenu {

    /// Creates and installs the standard menu on `NSApp.mainMenu`.
    /// - Parameter openAbout: opens the window on the Overview tab.
    public static func install(openAbout: @escaping @MainActor () -> Void) {
        let menu = NSMenu()
        menu.addItem(appMenu(openAbout: openAbout))
        menu.addItem(editMenu())
        menu.addItem(windowMenu())
        NSApplication.shared.mainMenu = menu
    }

    /// File-local target for the About item — keeps the escaping closure
    /// out of the KVC-targeted `NSMenuItem`.
    private final class AboutTarget: NSObject {

        private let openAbout: () -> Void

        init(openAbout: @escaping () -> Void) {
            self.openAbout = openAbout
        }

        @objc func open() {
            openAbout()
        }

    }

    /// Retained by the menu for the app's lifetime.
    private static var aboutTarget: AnyObject?

    /// "Super Yap" app menu: About, separator, Hide/Hide Others/Show
    /// All, separator, Quit ⌘Q.
    private static func appMenu(openAbout: @escaping @MainActor () -> Void) -> NSMenuItem {
        let target = AboutTarget(openAbout: openAbout)
        aboutTarget = target
        let menu = NSMenu(title: "App")
        menu.addItem(
            withTitle: "About Super Yap",
            action: #selector(AboutTarget.open),
            keyEquivalent: ""
        ).target = target
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hide Super Yap", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = menu.addItem(
            withTitle: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: "Show All",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Super Yap", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return NSMenuItem(submenu: menu)
    }

    /// Standard Edit menu — nil-targeted items, so the first responder's
    /// `paste:`/`copy:`/… selectors receive the key equivalents.
    private static func editMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Edit")
        menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return NSMenuItem(submenu: menu)
    }

    /// Standard Window menu — Minimize ⌘M, Close ⌘W.
    private static func windowMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Window")
        menu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        return NSMenuItem(submenu: menu)
    }

}

private extension NSMenuItem {

    /// Creates a top-level menu item that presents `submenu`.
    convenience init(submenu: NSMenu) {
        self.init(title: submenu.title, action: nil, keyEquivalent: "")
        self.submenu = submenu
    }

}
