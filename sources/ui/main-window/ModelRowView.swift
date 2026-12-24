//
//  ModelRowView.swift
//  Main window module: One model row — `cpu` icon, name, status line, and action buttons.
//

import SwiftUI

/// One model row: tinted `cpu` icon circle, name + "size · status" line,
/// trailing action buttons, progress bar while downloading
/// (`docs/ui.md` "Models tab").
struct ModelRowView: View {

    let row: ModelsViewModel.Row
    let run: (ModelsViewModel.RowAction, ModelDescriptor) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Label {
                Text("")
            } icon: {
                Image(systemName: "cpu")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .labelStyle(.iconOnly)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.descriptor.displayName).font(.headline)
                Text(row.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if row.isBusy {
                    if let progress = row.progress {
                        ProgressView(value: progress)
                            .controlSize(.small)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            Spacer()
            trailing
        }
    }

    /// Download is the only prominent button; every other action is a
    /// small bordered button (`docs/ui.md` Models row).
    @ViewBuilder
    private func actionButton(_ action: ModelsViewModel.RowAction) -> some View {
        if action == .download {
            Button(action.title) {
                run(action, row.descriptor)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .pointingHand()
        } else {
            Button(action.title) {
                run(action, row.descriptor)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .pointingHand()
        }
    }

    /// Status + action for the row's state — installed gets the inline
    /// green badge and a "…" menu (`docs/ui.md` "Speech recognition
    /// model").
    @ViewBuilder
    private var trailing: some View {
        switch row.status {
        case .downloaded:
            VStack(alignment: .trailing, spacing: 6) {
                Label("Ready", systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.green)
                overflowMenu
            }
        case .corrupted:
            VStack(alignment: .trailing, spacing: 6) {
                Label("Needs repair", systemImage: "xmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(Color.red)
                HStack(spacing: 8) {
                    Button(ModelsViewModel.RowAction.repair.title) {
                        run(.repair, row.descriptor)
                    }
                    .primaryAction()
                    .controlSize(.small)
                    .pointingHand()
                    overflowMenu
                }
            }
        default:
            HStack(spacing: 8) {
                ForEach(row.actions, id: \.self) { action in
                    actionButton(action)
                }
            }
        }
    }

    /// The "…" overflow holding Re-download and Delete.
    private var overflowMenu: some View {
        Menu {
            Button(ModelsViewModel.RowAction.redownload.title) {
                run(.redownload, row.descriptor)
            }
            Button(ModelsViewModel.RowAction.delete.title, role: .destructive) {
                run(.delete, row.descriptor)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .imageScale(.large)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Model actions")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .pointingHand()
    }

}
