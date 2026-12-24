//
//  PracticeView.swift
//  Main window module: Practice tab — mic meter + dictate-into box.
//

import SwiftUI

/// The Practice tab — a live mic-level meter and a real multi-line
/// editor to dictate into (`docs/ui.md` "Practice"). The transcript
/// arrives through the normal paste path, so it lands wherever the
/// cursor is — no dedicated transcription field needed.
struct PracticeView: View {

    @Bindable var viewModel: PracticeViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Dictate right here and the text lands wherever your cursor is.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                LabeledContent("Microphone level") {
                    DotMeter(level: viewModel.micMeter?.level ?? 0)
                }
                HStack(spacing: 4) {
                    Text("Press")
                    KeyCapRow(caps: viewModel.hotkeyCaps, size: 18)
                    Text(", say something, press again.")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(viewModel.hint)
                TextEditor(text: $viewModel.practiceText)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 120)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.quaternary.opacity(0.5))
                    )
                    .accessibilityLabel("Practice text")
                    .onKeyPress(.return, phases: .down) { _ in
                        viewModel.noteReturn()
                        AccessibilityNotification.Announcement(
                            "Return pressed"
                        ).post()
                        return .ignored
                    }
                if viewModel.returnPressed {
                    Label("Return", systemImage: "return")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityElement(children: .combine)
                        .task(id: viewModel.returnPressed) {
                            await viewModel.clearReturnAfterDelay()
                        }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { viewModel.onAppear() }
        .onDisappear { viewModel.onDisappear() }
    }

}

/// The row's live mic-level dot meter — a short row of dots whose
/// lit count tracks the smoothed capture level.
struct DotMeter: View {

    /// Smoothed level 0…1 from `PracticeMicMeter`.
    let level: Float

    /// Number of dots in the row.
    private let dotCount = 10

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0 ..< dotCount, id: \.self) { index in
                Circle()
                    .fill(index < litCount ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 4, height: 4)
            }
        }
        .accessibilityLabel("Microphone level")
    }

    private var litCount: Int {
        Int((level * Float(dotCount)).rounded())
    }

}
