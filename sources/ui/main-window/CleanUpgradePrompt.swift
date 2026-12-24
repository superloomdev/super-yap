//
//  CleanUpgradePrompt.swift
//  Main window module: the one-time keep-or-clean upgrade decision alerts.
//

import AppKit

/// The user's answer to the upgrade prompt.
enum CleanUpgradeChoice: Equatable {

    case keep
    case clean
    case quit

}

/// The one-time upgrade decision alerts — modal NSAlerts only, no
/// filesystem or TCC calls. Callers activate the app first so the
/// dialogs come forward.
@MainActor
enum CleanUpgradePrompt {

    /// First alert — keep the existing data, clean it, or quit.
    /// Quit carries Escape; anything but the two real answers is `.quit`.
    static func choose() -> CleanUpgradeChoice {
        let alert = NSAlert()
        alert.messageText = String(localized: "Update Super Yap")
        alert.informativeText = String(localized: """
        Keep your data, or start with default settings. Clean Upgrade \
        keeps your downloaded speech model and word counts, and removes \
        recent transcripts, saved recordings, settings, and shortcuts.
        """)
        alert.addButton(withTitle: String(localized: "Keep My Data"))
        alert.addButton(withTitle: String(localized: "Clean Upgrade…"))
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.buttons[1].keyEquivalent = ""
        alert.buttons[2].keyEquivalent = "\u{1b}"
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .keep
        case .alertSecondButtonReturn: return .clean
        default: return .quit
        }
    }

    /// Destructive confirmation — Go Back is the default, so neither
    /// Return nor Escape picks Clean Upgrade.
    static func confirmClean() -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Clean Upgrade?")
        alert.informativeText = String(localized: """
        Super Yap will keep Parakeet and your word counts. It will \
        delete recent transcripts and recoverable audio, reset \
        settings and shortcuts, turn off Open at Login, and ask for \
        Microphone and Accessibility access again. This cannot be \
        undone.
        """)
        alert.addButton(withTitle: String(localized: "Go Back"))
        alert.addButton(withTitle: String(localized: "Clean Upgrade"))
        alert.buttons[1].hasDestructiveAction = true
        alert.buttons[1].keyEquivalent = ""
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// Critical alert when cleanup threw partway — some removals may
    /// already have run, so the only way out is Quit.
    static func showFailure() {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = String(localized: "Couldn't finish Clean Upgrade")
        alert.informativeText = String(localized: """
        Some cleanup steps may have run. Quit, then reopen Super Yap \
        to try again. Escape or Quit won't erase any more data.
        """)
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.runModal()
    }

    /// Blocker when another production copy is alive — cleaning while
    /// it runs would race its writes. The copy is never killed
    /// programmatically; the user quits it and reopens.
    static func showOtherCopyRunning() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Quit the other copy of Super Yap")
        alert.informativeText = String(localized: """
        Another copy is still running. Quit it from its menu bar, \
        then reopen Super Yap from Applications.
        """)
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.runModal()
    }

    /// Post-clean note — the permission resets can fail, and
    /// Accessibility can keep the old install's row, so the user may
    /// need to re-grant both services manually.
    static func showPermissionRepair() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Allow access again")
        alert.informativeText = String(localized: """
        Allow Microphone and Accessibility when Super Yap asks. \
        If Accessibility looks on but Super Yap says Not allowed, \
        remove the old Super Yap entry in System Settings. \
        Add the copy in Applications and turn access on.
        """)
        alert.addButton(withTitle: String(localized: "Continue"))
        alert.runModal()
    }

}
