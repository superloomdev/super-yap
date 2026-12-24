//
//  StatusBarViewModel.swift
//  Main window module: One status-bar item (`docs/ui.md` "Status bar"): `mic.fill` +.
//

import Foundation
import Observation

/// One status-bar item (`docs/ui.md` "Status bar"): `mic.fill` +
/// "Microphone", `⌥ Space` keycaps, `checkmark.circle.fill` +
/// "Parakeet v3 (downloaded)"; amber for missing (the only clickable
/// items); secondary for in-flight. Top-level because SwiftLint caps
/// nesting at one level.
public struct StatusItem: Equatable, Sendable, Identifiable {

    /// What the item reports on — also its stable identity.
    public enum Kind: String, Sendable {

        /// Microphone permission.
        case microphone
        /// The hotkey — Accessibility permission.
        case hotkey
        /// Transcription model.
        case model

    }

    /// The item's color cue.
    public enum Tint: Equatable, Sendable {

        /// Ready/granted — green.
        case green
        /// Missing — amber, and the only clickable state (`docs/ui.md`).
        case amber
        /// In-flight download — secondary.
        case secondary

    }

    /// SF Symbol name for icon items (`mic.fill` /
    /// `checkmark.circle.fill` / `xmark.circle.fill` /
    /// `arrow.down.circle`); `nil` for the keycap item.
    public let icon: String?
    /// Keycap glyphs for the hotkey item (`["⌥", "Space"]`); `nil` for
    /// icon items.
    public let keycaps: [String]?
    /// Icon/keycap color cue.
    public let tint: Tint
    /// Item text ("Microphone", "needs Accessibility", "No model", …);
    /// `nil` when the keycaps alone say it (trusted hotkey).
    public let title: String?
    /// The tab a click opens (`WindowOpening` target).
    public let tab: WindowTab
    /// Which thing the item reports on.
    public let kind: Kind

    public var id: Kind {
        kind
    }

    /// Only an item that needs attention (amber) is a button — it
    /// opens Settings where the fix lives. Ready and in-flight items
    /// are plain status text (`docs/ui.md` "Status bar").
    public var isClickable: Bool {
        tint == .amber
    }

    /// Creates an icon-based status-bar item.
    public init(icon: String, tint: Tint, title: String, tab: WindowTab, kind: Kind) {
        self.icon = icon
        keycaps = nil
        self.tint = tint
        self.title = title
        self.tab = tab
        self.kind = kind
    }

    /// Creates the keycap hotkey item.
    public init(keycaps: [String], tint: Tint, title: String?, tab: WindowTab, kind: Kind) {
        icon = nil
        self.keycaps = keycaps
        self.tint = tint
        self.title = title
        self.tab = tab
        self.kind = kind
    }

}

/// All decision logic for the window's bottom status bar — three items
/// reporting Microphone, the hotkey (Accessibility), and model readiness
/// (`docs/ui.md` "Status bar"). Only amber (missing) items click through
/// to the tab that owns the fix.
@MainActor
@Observable
public final class StatusBarViewModel {

    private let permissions: any PermissionChecking
    private let store: any ModelManaging
    private let hotkey: any HotkeyMonitoring
    private let windowOpener: any WindowOpening

    /// Creates the view model.
    public init(
        permissions: any PermissionChecking,
        store: any ModelManaging,
        hotkey: any HotkeyMonitoring,
        windowOpener: any WindowOpening
    ) {
        self.permissions = permissions
        self.store = store
        self.hotkey = hotkey
        self.windowOpener = windowOpener
    }

    /// The three items, left to right: Microphone, hotkey, model.
    public var items: [StatusItem] {
        [microphoneItem, hotkeyItem, modelItem]
    }

    /// True when every item reports ready (all green) — the input to
    /// the start-tab rule (decision 0008).
    public var isReady: Bool {
        items.allSatisfy { $0.tint == .green }
    }

    /// Routes a tap on an item that needs attention to its owning tab;
    /// ready and in-flight items ignore it.
    public func open(_ item: StatusItem) {
        guard item.isClickable else { return }
        windowOpener.open(tab: item.tab)
    }

    /// `mic.fill` + "Microphone" green, or "Microphone needed" amber —
    /// the symbol stays `mic.fill` either way (`docs/ui.md`).
    private var microphoneItem: StatusItem {
        let ok = permissions.microphone == .granted
        return StatusItem(
            icon: "mic.fill",
            tint: ok ? .green : .amber,
            title: ok ? String(localized: "Microphone") : String(localized: "Microphone off"),
            tab: .settings,
            kind: .microphone
        )
    }

    /// The real hotkey as 18 pt keycaps — green when Accessibility is
    /// trusted, amber + "needs Accessibility" when it is not
    /// (`docs/ui.md` "Status bar").
    private var hotkeyItem: StatusItem {
        let ok = permissions.accessibility == .trusted
        let caps = KeyCapRow.caps(
            for: hotkey.currentShortcut ?? .toggleDefault
        )
        return StatusItem(
            keycaps: caps,
            tint: ok ? .green : .amber,
            title: ok ? nil : String(localized: "Accessibility off"),
            tab: .settings,
            kind: .hotkey
        )
    }

    /// An in-flight or failed install wins over the ready/missing
    /// verdict (`docs/ui.md`: "Downloading Parakeet v3 · NN%"). Active
    /// phases read secondary, failures amber — only `.downloaded` is
    /// green.
    private var modelItem: StatusItem {
        let models = ModelCatalog.all
        for model in models {
            switch store.status(of: model) {
            case let .downloading(progress):
                return Self.downloadingItem(
                    title: ModelCopy.downloading(model), progress: progress
                )
            case let .updating(progress):
                return Self.downloadingItem(
                    title: ModelCopy.updating(model), progress: progress
                )
            case .preparing:
                return StatusItem(
                    icon: "arrow.down.circle",
                    tint: .secondary,
                    title: ModelCopy.preparing(model),
                    tab: .settings,
                    kind: .model
                )
            case .downloadFailed:
                return StatusItem(
                    icon: "xmark.circle.fill",
                    tint: .amber,
                    title: ModelCopy.downloadFailed(model),
                    tab: .settings,
                    kind: .model
                )
            case .preparationFailed:
                return StatusItem(
                    icon: "xmark.circle.fill",
                    tint: .amber,
                    title: ModelCopy.preparationFailed(model),
                    tab: .settings,
                    kind: .model
                )
            case .notDownloaded, .downloaded, .corrupted:
                continue
            }
        }
        if let model = models.first(where: { store.status(of: $0) == .downloaded }) {
            return StatusItem(
                icon: "checkmark.circle.fill",
                tint: .green,
                title: model.displayName,
                tab: .settings,
                kind: .model
            )
        }
        if models.contains(where: isCorrupted) {
            return StatusItem(
                icon: "xmark.circle.fill",
                tint: .amber,
                title: String(localized: "\(models.first(where: isCorrupted)?.displayName ?? "Model") needs repair"),
                tab: .settings,
                kind: .model
            )
        }
        return StatusItem(
            icon: "xmark.circle.fill",
            tint: .amber,
            title: String(localized: "No speech recognition model"),
            tab: .settings,
            kind: .model
        )
    }

    /// The busy-state item — the percent lives only here, nowhere else
    /// (`docs/ui.md`: "Downloading Parakeet v3 · NN%"). `nil` progress
    /// means the transfer can't be measured yet — no fake "0%".
    private static func downloadingItem(title: String, progress: Double?) -> StatusItem {
        StatusItem(
            icon: "arrow.down.circle",
            tint: .secondary,
            title: progress.map { "\(title) · \(ModelCopy.percent($0))" } ?? title,
            tab: .settings,
            kind: .model
        )
    }

    private func isCorrupted(_ model: ModelDescriptor) -> Bool {
        if case .corrupted = store.status(of: model) {
            return true
        }
        return false
    }

}
