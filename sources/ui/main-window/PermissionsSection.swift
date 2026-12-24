//
//  PermissionsSection.swift
//  Main window module: Settings › Permissions — the two `PermissionRow`s in one grouped.
//

import SwiftUI

/// Settings › Permissions — the two `PermissionRow`s in one grouped
/// section; a missing permission tints its row amber (`docs/ui.md`
/// "Settings tab", decision 0008). A thin shell over
/// `PermissionsViewModel`.
public struct PermissionsSection: View {

    @Bindable private var viewModel: PermissionsViewModel

    /// Creates the section.
    public init(viewModel: PermissionsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Section {
            ForEach(viewModel.rows, id: \.kind) { row in
                PermissionRow(
                    model: row,
                    action: { viewModel.performPrimaryAction(row.kind) },
                    openSettings: { viewModel.performSecondaryAction(row.kind) }
                )
                .listRowBackground(
                    row.state == .granted ? nil : Color.orange.opacity(0.10)
                )
            }
        } header: {
            Text("Permissions")
        } footer: {
            Text("Super Yap needs these to hear you and to type for you. It checks again when you come back to this window.")
        }
    }

}
