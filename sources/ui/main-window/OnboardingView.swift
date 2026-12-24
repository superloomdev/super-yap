//
//  OnboardingView.swift
//  Main window module: The first-run "Set up Super Yap" screen — header, one grouped.
//

import AppKit
import SwiftUI

/// The first-run "Set up Super Yap" screen — header, one grouped
/// section with the three numbered step rows (Microphone,
/// Accessibility, model), and the footer (`docs/ui.md` "Onboarding").
/// A thin shell over `OnboardingViewModel`.
public struct OnboardingView: View {

    @Bindable private var viewModel: OnboardingViewModel
    @State private var showingSkipInfo = false

    /// Creates the screen.
    public init(viewModel: OnboardingViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 14) {
            header
                .overlay(alignment: .topTrailing) {
                    Menu {
                        ForEach(viewModel.languageOptions, id: \.code) { option in
                            Button(option.name) {
                                viewModel.selectLanguage(option.code)
                            }
                        }
                    } label: {
                        Image(systemName: "globe")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .pointingHand()
                    .accessibilityLabel("Language")
                }
            Form {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        StepNumber(number: 1)
                        PermissionRow(
                            model: viewModel.microphoneRow,
                            action: { viewModel.permissionAction(.microphone) },
                            isOnboarding: true,
                            openSettings: { viewModel.openSettings(for: .microphone) }
                        )
                    }
                    HStack(alignment: .top, spacing: 10) {
                        StepNumber(number: 2)
                        PermissionRow(
                            model: viewModel.accessibilityRow,
                            action: { viewModel.permissionAction(.accessibility) },
                            isOnboarding: true,
                            openSettings: { viewModel.openSettings(for: .accessibility) }
                        )
                    }
                    modelRow
                }
            }
            .formStyle(.grouped)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { viewModel.onAppear() }
    }

    /// App icon + "Set up Super Yap" + the privacy subtitle
    /// (`docs/ui.md` "Onboarding").
    private var header: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text("Set up Super Yap")
                .font(.headline)
            Text("Two permissions and one speech recognition model, then you're dictating."
                + " Everything runs on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    /// Step 3 — the model row: Download → progress → Ready
    /// (`docs/ui.md`).
    private var modelRow: some View {
        HStack(alignment: .top, spacing: 10) {
            StepNumber(number: 3)
            HStack(alignment: .top, spacing: 10) {
                OnboardingStepIcon(systemName: "cpu")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speech recognition model").font(.headline)
                    Text(viewModel.modelDetail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if viewModel.modelBusy {
                        if let progress = viewModel.modelProgress {
                            ProgressView(value: progress)
                                .controlSize(.small)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
                Spacer()
                modelTrailing
            }
        }
    }

    @ViewBuilder
    private var modelTrailing: some View {
        if viewModel.modelInstalled {
            Label("Ready", systemImage: "checkmark.circle.fill")
                .labelStyle(.titleAndIcon)
                .font(.callout)
                .fontWeight(.medium)
                .foregroundStyle(.green)
        } else if let title = viewModel.modelActionTitle {
            Button(title) {
                viewModel.modelAction()
            }
            .primaryAction()
            .pointingHand()
        }
    }

    /// Footer: bordered "Skip for now" + ⓘ popover on the left, prominent
    /// "Continue" on the right (`docs/ui.md` "Onboarding").
    private var footer: some View {
        HStack(spacing: 4) {
            Button("Skip for now") {
                viewModel.skip()
            }
            .buttonStyle(.bordered)
            .pointingHand()
            Button {
                showingSkipInfo.toggle()
            } label: {
                Image(systemName: "info.circle")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel(String(localized: "About skipping"))
            .help(String(localized: "What happens when you skip setup"))
            .popover(isPresented: $showingSkipInfo) {
                Text("You can grant these later. The window will remind you"
                    + " and link to the right System Settings pane."
                    + " Settings › Permissions also lists them.")
                    .font(.callout)
                    .padding(12)
                    .frame(width: 240)
            }
            Spacer()
            Button("Continue") {
                viewModel.finish()
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.canContinue == false)
            .pointingHand()
        }
    }

}

/// The 22 pt circled step number — neutral bordered secondary text.
/// State colour lives on the row's own badge, so every slot keeps the
/// same tint and the same fixed 22×22 top-aligned frame.
struct StepNumber: View {

    let number: Int

    var body: some View {
        Text(number, format: .number)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .overlay(
                Circle()
                    .stroke(Color.secondary.opacity(0.4))
            )
    }

}

/// The step's neutral SF Symbol — same fixed 22×22 slot as
/// `StepNumber`, so a wrapped subtitle never knocks number and icon
/// off their shared midline (onboarding only; Settings keeps its
/// 20 pt icon).
struct OnboardingStepIcon: View {

    /// The SF Symbol drawn at 14 pt secondary.
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .regular))
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }

}
