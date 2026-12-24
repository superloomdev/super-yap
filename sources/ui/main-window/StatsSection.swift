//
//  StatsSection.swift
//  Main window module: The shared stats block — four equal columns, one row: a `.title3`.
//

import SwiftUI

/// The shared stats block — four equal columns, one row: a `.title3`
/// monospaced number over a secondary caption (`docs/copy.md`
/// "Stats rows"). Used on Home and History.
struct StatsSection: View {

    let summary: StatsSummary
    /// Clears the counts — nil hides the button.
    var onReset: (() -> Void)?

    @State private var confirmingReset = false

    var body: some View {
        Section {
            statsRow
        } header: {
            HStack {
                Text("Stats")
                Spacer()
                if let onReset {
                    Button("Reset") { confirmingReset = true }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .disabled(isZero)
                        .pointingHand()
                        .confirmationDialog(
                            "Reset stats?",
                            isPresented: $confirmingReset
                        ) {
                            Button("Reset Stats", role: .destructive) {
                                onReset()
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Sets Today, Last 7 days and All time back to zero. History is kept.")
                        }
                }
            }
        }
    }

    /// All-zero means there is nothing to reset.
    private var isZero: Bool {
        summary.totalWords == 0
    }

    /// The three-column row — extracted so the Section body stays a
    /// single expression under SwiftFormat.
    private var statsRow: some View {
        HStack(spacing: 0) {
            cell(value: summary.todayWords, label: "Today")
            Divider()
            cell(value: summary.last7DaysWords, label: "Last 7 days")
            Divider()
            cell(value: summary.totalWords, label: "All time")
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
    }

    /// Number over caption, equal width.
    private func cell(value: Int, label: String) -> some View {
        VStack(spacing: 1) {
            Text("\(value)")
                .font(.title3)
                .fontWeight(.semibold)
                .fontDesign(.monospaced)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

}
