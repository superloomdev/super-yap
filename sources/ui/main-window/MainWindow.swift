//
//  MainWindow.swift
//  Main window module: The window's four tabs, in order (`docs/ui.md` "The window").
//

import Foundation

/// The window's four tabs, in order (`docs/ui.md` "The window",
/// decision 0008 as amended).
public enum WindowTab: String, Sendable, CaseIterable, Identifiable {

    /// Landing page — identity, live status, Show More details.
    case overview
    /// Model, permissions, dictation, recording indicator, general, reset.
    case settings
    /// Utterance history + stats.
    case history
    /// In-app dictation practice — mic meter + dictate-into box.
    case practice

    public var id: String {
        rawValue
    }

    /// Tab-bar label.
    public var title: String {
        switch self {
        case .overview: "Overview"
        case .settings: "Settings"
        case .history: "History"
        case .practice: "Practice"
        }
    }

    /// SF Symbol for the tab-bar item.
    public var systemImage: String {
        switch self {
        case .overview: "waveform.circle"
        case .settings: "gearshape"
        case .history: "clock.arrow.circlepath"
        case .practice: "mic"
        }
    }

}

/// Opens the single window on a given tab — the seam view models use to
/// navigate (e.g. the "Download…" banner → the Models tab). The window
/// controller implements it; tests fake it.
@MainActor
public protocol WindowOpening: AnyObject {

    /// Brings the window forward with `tab` selected.
    func open(tab: WindowTab)

}

/// Owns the one and only window (`docs/ui.md`: exactly one window; ⌘W
/// hides it, the app lives on in the menu bar).
@MainActor
public protocol MainWindowControlling: AnyObject, WindowOpening {

    /// Brings the window forward on the view model's current tab —
    /// the non-explicit open that leaves the start-tab rule in charge.
    func open()

    /// Hides the window without terminating.
    func close()

}

/// Shows/hides the Dock icon by flipping the app's activation policy —
/// `.regular` while the window is open, `.accessory` once it closes
/// (`docs/ui.md` "The window"). The window controller drives it; tests
/// fake it.
@MainActor
public protocol ActivationPolicyControlling: AnyObject {

    /// `true` → `.regular` (Dock icon), `false` → `.accessory` (none).
    func setDockVisible(_ visible: Bool)

}
