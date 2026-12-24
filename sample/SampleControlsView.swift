//
//  SampleControlsView.swift
//  Sample module: Presents review controls.
//

import SwiftUI

/// The "Sample controls" window — drives the seams behind the real UI
/// so every state can be reviewed in the native build (decision 0007).
struct SampleControlsView: View {

    let composition: SampleComposition
    @State private var windowState: SampleWindowState = .normal
    @State private var tailStyle: IndicatorStyle = .liveWords
    @State private var previewKeyWindow = false
    @State private var forceHover = false
    @State private var fallbackMaterial = false
    @State private var reduceMotion = false
    @State private var placement: IndicatorPlacement = .top
    @State private var feedTimer: Timer?

    var body: some View {
        ScrollView {
            Form {
                Section("Window") {
                    Picker("State", selection: $windowState) {
                        ForEach(SampleWindowState.allCases) { state in
                            Text(state.rawValue).tag(state)
                        }
                    }
                    .onChange(of: windowState) { _, state in
                        composition.applyWindowState(state)
                    }
                    Button("Show onboarding") {
                        composition.showOnboarding()
                    }
                    Button("Reopen window") {
                        composition.reopenWindow()
                    }
                }
                Section("Review features (sample only)") {
                    Picker("Placement", selection: $placement) {
                        ForEach(IndicatorPlacement.allCases, id: \.self) { value in
                            Text(value.title).tag(value)
                        }
                    }
                    .onChange(of: placement) { _, value in
                        composition.indicatorPlacement = value
                    }
                    Toggle("Reduce Motion", isOn: $reduceMotion)
                        .toggleStyle(.switch)
                        .onChange(of: reduceMotion) { _, on in
                            composition.reduceMotion.shouldReduceMotion = on
                            composition.refreshMotionSensitiveViews()
                        }
                    Toggle("Floating Mic Button", isOn: desktopMicEnabled)
                        .toggleStyle(.switch)
                    Button("Play menu-bar hover") {
                        composition.previewMenuBarHover()
                    }
                }
                Section("Recording indicator") {
                    Text("Scenarios drive the sample's own pill with made-up audio. ⌥ Space goes to the installed Super Yap, so quit it while testing here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Style", selection: $tailStyle) {
                        ForEach(IndicatorStyle.allCases, id: \.self) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .onChange(of: tailStyle) { _, style in
                        composition.tailStyle = style
                    }
                    Toggle("Hover", isOn: $forceHover)
                        .toggleStyle(.switch)
                        .onChange(of: forceHover) { _, on in
                            composition.forceHover = on
                        }
                    Toggle("Fallback material", isOn: $fallbackMaterial)
                        .toggleStyle(.switch)
                        .onChange(of: fallbackMaterial) { _, on in
                            composition.fallbackMaterial = on
                        }
                    Toggle("Key window", isOn: $previewKeyWindow)
                        .toggleStyle(.switch)
                        .onChange(of: previewKeyWindow) { _, on in
                            composition.previewKeyWindow = on
                        }
                    Text("Sample only. The pill takes keyboard focus when it appears, so the glass shows its active look. Click another window to see the inactive look.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(pillActions, id: \.self) { action in
                        Button(action.title) { run(action) }
                    }
                }
            }
            .formStyle(.grouped)
            .frame(minWidth: 260)
        }
    }

    /// The floating-mic toggle — the same observable setting the
    /// menu's badge and the Settings row write, so all three stay in
    /// step.
    private var desktopMicEnabled: Binding<Bool> {
        // The direct read keeps SwiftUI's observation registered, so a
        // menu or Settings write re-renders this row too.
        let enabled = composition.settings.showsFloatingMicButton
        return Binding(
            get: { enabled },
            set: { self.composition.settings.showsFloatingMicButton = $0 }
        )
    }

    /// The pill-state buttons.
    private enum PillAction: String, CaseIterable {

        case listening = "Listening"
        case listeningQuiet = "Listening, quiet"
        case listeningHover = "Listening + hover"
        case transcribing = "Transcribing"
        case pasted = "Pasted"
        case copied = "Copied"
        case tooShort = "Too short"
        case errorLong = "Error with long message"
        case noPermission = "No permission"
        case pasteTargetChanged = "Paste target changed"
        case fullFlow = "Play full flow"

        var title: String {
            rawValue
        }

    }

    private var pillActions: [PillAction] {
        PillAction.allCases
    }

    private func run(_ action: PillAction) {
        let comp = composition
        comp.applyWindowState(.normal)
        switch action {
        case .listening:
            startFeeding(feed: composition.feedSyntheticSpeech)
        case .listeningQuiet:
            startFeeding(feed: composition.feedSilence)
        case .listeningHover:
            startFeeding(feed: composition.feedSyntheticSpeech)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                comp.indicatorViewModel?.hovered = true
            }
        case .transcribing:
            recordThenStop(seconds: 1.5)
        case .pasted:
            comp.inserter.copiesOnly = false
            recordThenStop(seconds: 1.5)
        case .copied:
            comp.inserter.copiesOnly = true
            recordThenStop(seconds: 1.5)
        case .tooShort:
            comp.inserter.copiesOnly = false
            recordThenStop(seconds: 0.2)
        case .errorLong:
            comp.selector.engine.shouldFail = true
            recordThenStop(seconds: 1.5)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                comp.selector.engine.shouldFail = false
            }
        case .noPermission:
            comp.inserter.copiesOnly = true
            // The take must start while AX is trusted — preflight
            // blocks a begin without it. The grant is revoked mid-take
            // so the insert recheck degrades to copy-only.
            comp.permissions.accessibility = .trusted
            recordThenStop(seconds: 1.5)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.0))
                comp.permissions.accessibility = .notTrusted
            }
        case .pasteTargetChanged:
            // The scripted take's insert is refused — the real error
            // copy shows in the pill.
            comp.inserter.targetChanged = true
            recordThenStop(seconds: 1.5)
        case .fullFlow:
            comp.inserter.copiesOnly = false
            recordThenStop(seconds: 4.0)
        }
    }

    /// Hotkey press → feed `feed` chunks until stopped.
    private func startFeeding(feed: @escaping @MainActor () -> Void) {
        composition.hotkey.firePress()
        feedTimer?.invalidate()
        feedTimer = Timer.scheduledTimer(
            withTimeInterval: 0.085, repeats: true
        ) { _ in
            Task { @MainActor in
                feed()
            }
        }
    }

    /// Press, feed for `seconds`, then press again (the user stop).
    private func recordThenStop(seconds: Double) {
        composition.hotkey.firePress()
        feedTimer?.invalidate()
        feedTimer = Timer.scheduledTimer(
            withTimeInterval: 0.085, repeats: true
        ) { _ in
            Task { @MainActor in
                composition.feedSyntheticSpeech()
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            feedTimer?.invalidate()
            composition.hotkey.firePress()
        }
    }

}
