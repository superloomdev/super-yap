//
//  HistoryView.swift
//  Main window module: The History tab — every stored utterance (the store keeps 10), newest.
//

import SwiftUI

/// The History tab — every stored utterance (the store keeps 10), newest
/// first, each row copyable (`docs/ui.md` "History"). A thin shell over
/// `HistoryViewModel`.
public struct HistoryView: View {

    private let viewModel: HistoryViewModel
    @State private var confirmingClear = false

    /// Creates the tab.
    public init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            StatsSection(
                summary: viewModel.statsSummary,
                onReset: { viewModel.resetStats() }
            )
            Section {
                if viewModel.isEmpty {
                    Text("Nothing dictated yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.utterances, id: \.id) { utterance in
                        if utterance.audio != nil {
                            AudioEntryRow(
                                utterance: utterance,
                                transcribing: viewModel.transcribingID == utterance.id,
                                transcribed: viewModel.transcribedID == utterance.id,
                                failed: viewModel.failedIDs.contains(utterance.id),
                                onTranscribe: { viewModel.transcribe(id: utterance.id) },
                                onReveal: { viewModel.showInFinder(id: utterance.id) },
                                onDelete: { viewModel.delete(id: utterance.id) }
                            )
                        } else {
                            UtteranceRow(
                                utterance: utterance,
                                copied: viewModel.copiedID == utterance.id
                            ) {
                                viewModel.copy(id: utterance.id)
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Recent")
                    Spacer()
                    Button("Clear History") { confirmingClear = true }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .disabled(viewModel.isEmpty)
                        .pointingHand()
                        .confirmationDialog(
                            "Clear history?",
                            isPresented: $confirmingClear
                        ) {
                            Button("Clear History", role: .destructive) {
                                viewModel.clearHistory()
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Removes your recent dictations. Stats are kept.")
                        }
                }
            } footer: {
                Text("We only keep the last 10 dictations.")
            }
        }
        .formStyle(.grouped)
    }

}

/// One utterance row — up to 3 lines of text, `relative · N words`
/// meta, always-visible Copy icon button.
struct UtteranceRow: View {

    let utterance: Utterance
    /// True while the 1.2 s "Copied" flash shows (`docs/ui.md`
    /// "History").
    let copied: Bool
    let copy: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(utterance.text)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .font(.callout)
                if copied {
                    Text("Copied")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    (Text(utterance.date, format: .relative(presentation: .named))
                        + Text(" · ")
                        + Text("^[\(utterance.wordCount) word](inflect: true)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: copy)
            .pointingHand()
            Spacer(minLength: 8)
            Button(action: copy) {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .pointingHand()
            .accessibilityLabel("Copy utterance")
            .help("Copy")
            .pointingHand()
        }
    }

}

/// One kept-take row — "Not transcribed"/"Recovered" + actions
/// (`docs/ui.md` "History").
struct AudioEntryRow: View {

    let utterance: Utterance
    let transcribing: Bool
    let transcribed: Bool
    let failed: Bool
    let onTranscribe: () -> Void
    let onReveal: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "waveform")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(utterance.audio == .recovered ? "Recovered" : "Not transcribed")
                    .font(.callout)
                if transcribed {
                    Label("Transcribed", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                } else if failed {
                    Text("Transcribe failed")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if transcribing {
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.small)
                        Text("Transcribing…").font(.caption)
                    }
                    .foregroundStyle(.secondary)
                } else {
                    (Text("\(durationText) · ")
                        + Text(utterance.date, format: .relative(presentation: .named)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Button("Transcribe", action: onTranscribe)
                .controlSize(.small)
                .disabled(transcribing)
                .pointingHand()
            Button(action: onReveal) {
                Image(systemName: "folder")
            }
            .buttonStyle(.borderless)
            .help("Show in Finder")
            .pointingHand()
            .accessibilityLabel("Show in Finder")
            Button(action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete recording")
            .pointingHand()
            .accessibilityLabel("Delete recording")
        }
    }

    /// `m:ss` take length.
    private var durationText: String {
        let seconds = Int(utterance.duration?.components.seconds ?? 0)
        return "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }

}
