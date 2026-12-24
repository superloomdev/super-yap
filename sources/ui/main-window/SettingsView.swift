//
//  SettingsView.swift
//  Main window module: The Settings tab — model, permissions, dictation, indicator, general, reset.
//

import KeyboardShortcuts
import SwiftUI

/// The Settings tab — one `Form`: Speech recognition model, Permissions,
/// Dictation, Recording indicator, General, and Reset to Default Settings (`docs/ui.md`
/// "Settings tab", decision 0008). A thin shell over
/// `SettingsViewModel` + `ModelsViewModel` + `PermissionsViewModel`.
public struct SettingsView: View {

    @Bindable private var viewModel: SettingsViewModel
    private let models: ModelsViewModel
    private let permissions: PermissionsViewModel
    /// Drives the recorder's capture while the Shortcut row edits.
    @FocusState private var shortcutFocused: Bool
    /// True while the reset confirmation is up.
    @State private var confirmingReset = false

    /// Creates the tab.
    public init(
        viewModel: SettingsViewModel,
        models: ModelsViewModel,
        permissions: PermissionsViewModel
    ) {
        self.viewModel = viewModel
        self.models = models
        self.permissions = permissions
    }

    public var body: some View {
        Form {
            modelSection
            PermissionsSection(viewModel: permissions)
            dictationSection
            indicatorSection
            generalSection
            resetSection
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .alert(
            "Reset settings to defaults?", isPresented: $confirmingReset
        ) {
            Button("Reset", role: .destructive) {
                viewModel.resetToDefaults()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Shortcut, recording indicator, style, sound, "
                + "clipboard, floating mic button, and open at login "
                + "go back to their defaults. Your model, permissions, "
                + "and history stay.")
        }
    }

    /// The model row — green "Ready" when ready (`docs/ui.md`
    /// "Settings · Speech recognition model").
    private var modelSection: some View {
        Section {
            ForEach(models.rows) { row in
                ModelRowView(row: row) { action, model in
                    runModel(action, model)
                }
            }
        } header: {
            Text("Speech recognition model")
        } footer: {
            Text(models.footer)
        }
    }

    /// Pure dispatch from a row action to the matching store verb.
    private func runModel(_ action: ModelsViewModel.RowAction, _ model: ModelDescriptor) {
        switch action {
        case .download:
            models.download(model)
        case .cancel:
            models.cancelDownload(model)
        case .setActive:
            models.setActive(model)
        case .delete:
            models.delete(model)
        case .redownload:
            models.redownload(model)
        case .repair:
            models.repair(model)
        case .retryDownload:
            models.retryDownload(model)
        case .retryPreparation:
            models.retryPreparation(model)
        }
    }

    /// Dictation settings — the native `KeyboardShortcuts.Recorder`
    /// field and the sound switch.
    private var dictationSection: some View {
        Section("Dictation") {
            LabeledContent("Shortcut") {
                if viewModel.isEditingShortcut {
                    HStack(spacing: 8) {
                        KeyboardShortcuts.Recorder(
                            for: HotkeyService.toggleName,
                            onChange: { shortcut in
                                viewModel.shortcutRecorded(shortcut)
                            }
                        )
                        .focused($shortcutFocused)
                        .onExitCommand { viewModel.endShortcutEdit() }
                        Button("Cancel") { viewModel.endShortcutEdit() }
                            .pointingHand()
                    }
                    .onAppear { shortcutFocused = true }
                    .onChange(of: shortcutFocused) { _, focused in
                        if focused == false {
                            viewModel.endShortcutEdit()
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        KeyCapRow(caps: viewModel.shortcutCaps, tint: .green)
                        Button("Change") { viewModel.beginShortcutEdit() }
                            .pointingHand()
                    }
                }
            }
            captionToggle(
                "Sound on start and stop",
                caption: "A soft sound when the mic starts hearing you and when you stop.",
                isOn: $viewModel.playsSounds
            )
        }
    }

    /// Recording indicator — Placement and Style cards as two
    /// sections (`docs/ui.md` "Settings · Recording indicator").
    @ViewBuilder private var indicatorSection: some View {
        Section("Recording indicator position") {
            IndicatorPlacementPicker(
                placement: $viewModel.indicatorPlacement
            )
            captionToggle(
                "Floating Mic Button",
                caption: "Show a small button at the recording indicator's position. "
                    + "Click it to dictate.",
                isOn: $viewModel.showsFloatingMicButton
            )
        }
        Section("Recording indicator style") {
            IndicatorStylePicker(
                placement: $viewModel.indicatorPlacement,
                style: $viewModel.indicatorStyle
            )
        }
    }

    private var generalSection: some View {
        Section("General") {
            VStack(alignment: .leading, spacing: 2) {
                Picker("Language", selection: Binding(
                    get: { viewModel.selectedLanguageCode },
                    set: { viewModel.selectLanguage($0) }
                )) {
                    ForEach(viewModel.languageOptions, id: \.code) { option in
                        Text(option.name).tag(option.code)
                    }
                }
                Text(viewModel.languageCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .alert(
                "Relaunch to use the new language?",
                isPresented: Binding(
                    get: { viewModel.askingRelaunch },
                    set: { _ in viewModel.askingRelaunch = false }
                )
            ) {
                Button("Relaunch") { viewModel.confirmRelaunch() }
                    .pointingHand()
                Button("Later", role: .cancel) {}
            }
            captionToggle(
                "Open at login",
                caption: "Super Yap starts in the menu bar whenever you log in to your Mac.",
                isOn: $viewModel.launchAtLoginIsOn
            )
            captionToggle(
                "Esc cancels dictation",
                caption: "Press Esc to stop without pasting. The text stays in History.",
                isOn: $viewModel.escapeCancels
            )
            captionToggle(
                "Press Return after pasting",
                caption: "Sends Return right after the text lands, handy in chat apps.",
                isOn: $viewModel.pressReturnAfterPaste
            )
            captionToggle(
                "Keep recordings until transcribed",
                caption: "Keeps the audio until it is transcribed, then deletes it. "
                    + "If the app quits or transcription fails, retry it from History.",
                isOn: $viewModel.keepsRecordingsUntilTranscribed
            )
            captionToggle(
                "Keep text on clipboard after pasting",
                caption: "Off: your previous clipboard comes back after the paste. "
                    + "On: the dictated text stays on the clipboard.",
                isOn: $viewModel.leaveTranscriptOnClipboard
            )
        }
    }

    /// A switch with a gray one-line caption under its title.
    private func captionToggle(
        _ title: String, caption: String, isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .pointingHand()
    }

    /// One right-aligned button — confirmation before anything resets
    /// (`docs/ui.md` "Settings · Reset").
    private var resetSection: some View {
        Section {
            HStack {
                Spacer()
                Button("Reset to Default Settings…") {
                    confirmingReset = true
                }
                .controlSize(.small)
                .pointingHand()
            }
        }
    }

}
