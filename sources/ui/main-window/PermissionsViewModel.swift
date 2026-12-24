//
//  PermissionsViewModel.swift
//  Main window module: All decision logic for Settings › Permissions — the two.
//

import Foundation
import Observation

/// All decision logic for Settings › Permissions — the two
/// `PermissionRow` descriptions with their fix actions
/// (`docs/permissions.md` "Failure surfaces", `docs/ui.md` "Settings
/// tab", decision 0008).
@MainActor
@Observable
public final class PermissionsViewModel {

    private let permissions: any PermissionChecking

    /// Creates the view model over the shared permission service.
    public init(permissions: any PermissionChecking) {
        self.permissions = permissions
    }

    /// The microphone row for the current status. `.denied`/`.restricted`
    /// swap the "why" line for the denial state.
    public var microphoneRow: PermissionRowModel {
        let state = PermissionRowState.state(microphone: permissions.microphone)
        return .microphone(
            permissions.microphone,
            title: "Microphone",
            why: state == .denied
                ? "Turned off in System Settings."
                : "Hears you while you dictate."
        )
    }

    /// The Accessibility row for the current status. The fix is always the
    /// System Settings deep link — the row's button leads there directly
    /// (`docs/ui.md`).
    public var accessibilityRow: PermissionRowModel {
        .accessibility(
            permissions.accessibility,
            title: "Accessibility",
            why: "Types the text at your cursor, and lets Esc cancel."
        )
    }

    /// Both rows, in section order.
    public var rows: [PermissionRowModel] {
        [microphoneRow, accessibilityRow]
    }

    /// Runs a row's fix button through the shared `resolve` path (already
    /// a no-op when granted). Returns the `Task` so tests can await it.
    @discardableResult
    public func performPrimaryAction(_ kind: PermissionKind) -> Task<Void, Never> {
        Task { [permissions] in await permissions.resolve(kind) }
    }

    /// The granted row's tiny "Open System Settings" link — always the
    /// deep link, kept reachable but visually optional (`docs/ui.md`).
    public func performSecondaryAction(_ kind: PermissionKind) {
        permissions.openSystemSettings(for: kind)
    }

}
