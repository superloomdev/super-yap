//
//  OverviewView.swift
//  Main window module: Renders the Overview tab.
//

import AppKit
import SwiftUI

/// Upstream model card — the NVIDIA Parakeet TDT 0.6B v3 release the
/// speech engine runs (`docs/models.md`).
private let upstreamModelURL = URL(string: "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3")

/// The FluidInference Core ML conversion actually downloaded from
/// Hugging Face at first run (`docs/models.md`).
private let coreMLModelURL = URL(string: "https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml")

/// The Overview tab — hero (glass mark, name, version, tagline), the live
/// status line, the Privacy card, then a Show More disclosure with the
/// Speech recognition / This Mac / Storage / Limits / Credits and
/// licenses sections
/// (`docs/ui.md` "Overview tab", decision 0008). No italics anywhere —
/// secondary information is `.secondary` + `.callout` only
/// (`docs/copy.md` "Typography").
public struct OverviewView: View {

    private let viewModel: OverviewViewModel
    /// True while the Reset or Uninstall confirmation is up.
    @State private var confirmingReset = false
    @State private var confirmingUninstall = false
    @State private var showingNotices = false
    /// The Show More disclosure — collapsed on every window opening.
    @State private var isShowingMore = false
    /// Set only by the test seam — an explicitly seeded expansion
    /// survives `onAppear`, which otherwise resets to collapsed.
    private let seededExpanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Creates the tab.
    public init(viewModel: OverviewViewModel) {
        self.viewModel = viewModel
        seededExpanded = false
    }

    /// Snapshot/test seam — previews the expanded layout.
    init(viewModel: OverviewViewModel, initiallyExpanded: Bool) {
        self.viewModel = viewModel
        seededExpanded = initiallyExpanded
        _isShowingMore = State(initialValue: initiallyExpanded)
    }

    public var body: some View {
        Form {
            header
            statusSection
            privacySection
            showMoreButton
            if isShowingMore {
                speechSection
                thisMacSection
                storageSection
                limitsSection
                creditsSection
            }
        }
        .formStyle(.grouped)
        .onAppear {
            if !seededExpanded {
                isShowingMore = false
            }
            viewModel.updateObserving(expanded: isShowingMore, visible: true)
        }
        .onDisappear {
            viewModel.updateObserving(expanded: isShowingMore, visible: false)
        }
        .onChange(of: isShowingMore) { _, expanded in
            viewModel.updateObserving(expanded: expanded, visible: true)
        }
        .confirmationDialog(
            "Reset Super Yap?", isPresented: $confirmingReset
        ) {
            Button("Reset", role: .destructive) {
                viewModel.resetSuperYap()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes your settings, history, stats and the speech "
                + "recognition model, then restarts Super Yap as new. "
                + "The app stays installed.")
        }
        .confirmationDialog(
            "Uninstall Super Yap?", isPresented: $confirmingUninstall
        ) {
            Button("Uninstall", role: .destructive) {
                viewModel.uninstallSuperYap()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes all its data, moves Super Yap to the Trash and quits.")
        }
        .sheet(isPresented: $showingNotices) {
            NoticesSheet()
        }
        .alert(
            "Couldn't finish", isPresented: Binding(
                get: { viewModel.resetError != nil },
                set: { _ in viewModel.resetError = nil }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let step = viewModel.resetError {
                Text("Failed at \(step). Super Yap was left as it was.")
            }
        }
    }

    /// The header — not a Form row: the 96 pt glass mark, name,
    /// version, and tagline (`docs/ui.md` "Overview · Hero").
    private var header: some View {
        VStack(spacing: 4) {
            heroMark
            Text(viewModel.appName)
                .font(.title2).fontWeight(.semibold)
            Text(viewModel.versionText)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("Private dictation for your Mac")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    /// The animated mark — the app icon's bars + dots inside a glass
    /// squircle; static when Reduce Motion is on, decorative so hidden
    /// from VoiceOver (`docs/ui.md` "Overview · Hero").
    private var heroMark: some View {
        HeroWaveform(isAnimating: viewModel.isHeroActive && !reduceMotion)
            .frame(width: 52, height: 44)
            .frame(width: 96, height: 96)
            .modifier(HeroSquircle(reduceTransparency: reduceTransparency))
            .accessibilityHidden(true)
    }

    /// The live status line — its own section, one row combining glyph,
    /// text, and the Open Settings button (`docs/ui.md` "Overview ·
    /// Status line").
    private var statusSection: some View {
        Section {
            HStack(spacing: 8) {
                switch viewModel.status {
                case .ready:
                    Label {
                        Text("Great, everything is working.")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                case .gettingReady:
                    Label {
                        Text(viewModel.gettingReadyText)
                    } icon: {
                        Image(systemName: "arrow.down.circle")
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button("Open Settings") { viewModel.openSettings() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .pointingHand()
                case .needsAttention:
                    Label {
                        Text("Something needs your attention.")
                    } icon: {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                    }
                    Spacer(minLength: 8)
                    Button("Open Settings") { viewModel.openSettings() }
                        .primaryAction()
                        .controlSize(.small)
                        .pointingHand()
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The three privacy claims as `Label` rows (`docs/copy.md`).
    private var privacySection: some View {
        Section("Privacy") {
            Label("Runs entirely on this Mac", systemImage: "lock.shield")
            Label(
                "Audio and text aren't uploaded",
                systemImage: "wifi.slash"
            )
            Label(
                "No account and no analytics",
                systemImage: "person.crop.circle.badge.xmark"
            )
        }
    }

    /// The Show More / Show Less disclosure — centered, borderless,
    /// small (`docs/ui.md` "Overview · Show More").
    private var showMoreButton: some View {
        Button(isShowingMore ? "Show Less" : "Show More") {
            isShowingMore.toggle()
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .pointingHand()
        .frame(maxWidth: .infinity, alignment: .center)
    }

    /// Model, its privacy note, runtime, and language capsules (`docs/ui.md`).
    private var speechSection: some View {
        Section("Speech recognition") {
            modelSummaryRow
            LabeledContent("Runs on", value: "Neural Engine (Core ML)")
            LabeledContent("Languages") {
                LanguageCapsules(names: viewModel.languages)
            }
        }
    }

    @ViewBuilder private var modelSummaryRow: some View {
        if let privacyNote = viewModel.modelPrivacyNote {
            LabeledContent("Model") {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(verbatim: viewModel.modelDisplayName)
                    Text(verbatim: privacyNote)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }
        } else {
            LabeledContent("Model", value: viewModel.modelDisplayName)
        }
    }

    /// Chip / Memory / macOS / Memory used / Disk used.
    private var thisMacSection: some View {
        Section("This Mac") {
            ForEach(viewModel.thisMacRows, id: \.label) { row in
                FactRowView(row: row)
            }
        }
    }

    /// Models folder + Show in Finder + Remove All Data.
    private var storageSection: some View {
        Section("Storage") {
            LabeledContent("Models folder") {
                HStack(spacing: 8) {
                    Text(viewModel.modelsPathDisplay)
                        .font(.callout)
                        .fontDesign(.monospaced)
                        .foregroundStyle(.secondary)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .lineLimit(1)
                    Button("Show in Finder") {
                        viewModel.showInFinder()
                    }
                    .controlSize(.small)
                    .pointingHand()
                }
            }
            LabeledContent("Recordings folder") {
                HStack(spacing: 8) {
                    Text(viewModel.recordingsPathDisplay)
                        .font(.callout)
                        .fontDesign(.monospaced)
                        .foregroundStyle(.secondary)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .lineLimit(1)
                    Button("Show in Finder") {
                        viewModel.showRecordingsInFinder()
                    }
                    .controlSize(.small)
                    .pointingHand()
                }
            }
            LabeledContent("Super Yap") {
                HStack(spacing: 8) {
                    Button("Reset Super Yap…") {
                        confirmingReset = true
                    }
                    .controlSize(.small)
                    .pointingHand()
                    Button("Uninstall Super Yap…", role: .destructive) {
                        confirmingUninstall = true
                    }
                    .controlSize(.small)
                    .pointingHand()
                }
            }
        }
    }

    /// The fixed limits — Maximum dictation, Minimum dictation, Clipboard
    /// (`docs/ui.md` "Limits").
    private var limitsSection: some View {
        Section("Limits") {
            LabeledContent(
                "Maximum dictation",
                value: "60 min, then transcribes what you said"
            )
            LabeledContent(
                "Minimum dictation", value: "0.5 s"
            )
            LabeledContent(
                "Clipboard", value: viewModel.clipboardAfterText
            )
        }
    }

}

private extension OverviewView {

    /// License and source links in one place, after the operational details.
    var creditsSection: some View {
        OverviewCreditsSection(
            buildWebsiteURL: buildWebsiteURL,
            repositoryURL: viewModel.repositoryURL,
            models: [
                .init(
                    id: ModelCatalog.parakeetV3.id,
                    name: "NVIDIA Parakeet TDT 0.6B v3",
                    conversionCredit: "Conversion by FluidInference",
                    cardURL: upstreamModelURL,
                    distributionTitle: "Core ML on Hugging Face",
                    distributionURL: coreMLModelURL,
                    licenseTitle: "CC BY 4.0 license"
                )
            ],
            appLicenseTitle: viewModel.licenseText,
            showNotices: { showingNotices = true }
        )
    }

    /// The downloadable build's website from the bundled
    /// `DistributionLinks.plist` — distribution metadata only, not a
    /// copyright line.
    var buildWebsiteURL: URL? {
        guard let url = Bundle.main.url(forResource: "DistributionLinks", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let links = try? PropertyListDecoder().decode([String: String].self, from: data)
        else { return nil }
        return links["BuildWebsiteURL"].flatMap { URL(string: $0) }
    }

}

/// The hero's 96 pt squircle — Liquid Glass on macOS 26+, a material
/// squircle with a hairline separator stroke below it (`docs/ui.md`
/// "Overview · Hero").
private struct HeroSquircle: ViewModifier {

    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        let useGlass = GlassPolicy.resolve(
            isGlassAvailable: true,
            reduceTransparency: reduceTransparency, forceFallback: false
        ) == .glass
        if #available(macOS 26, *), useGlass {
            content.glassEffect(
                .regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
        } else {
            content
                .background(
                    .regularMaterial,
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(
                            Color(nsColor: .separatorColor), lineWidth: 0.5
                        )
                )
        }
    }

}

/// The language capsule tags — `.caption`, 6×3 padding, a subtle fill,
/// no stroke, wrapping (`docs/ui.md` "Overview · Speech recognition").
private struct LanguageCapsules: View {

    let names: [String]

    var body: some View {
        FlowLayout(spacing: 4) {
            ForEach(names, id: \.self) { name in
                Text(name)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        Color.primary.opacity(0.08), in: Capsule()
                    )
            }
        }
        .frame(maxWidth: 260, alignment: .trailing)
    }

}

/// A wrapping layout for the language capsules — rows flow left to
/// right, wrapping at the available width.
private struct FlowLayout: Layout {

    var spacing: CGFloat = 4

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) {
        let frames = arrange(
            proposal: ProposedViewSize(bounds.size), subviews: subviews
        ).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(
                    x: bounds.origin.x + frame.minX,
                    y: bounds.origin.y + frame.minY
                ),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// Packs the subviews into wrapped rows and reports the frames +
    /// the bounding size.
    private func arrange(
        proposal: ProposedViewSize,
        subviews: Subviews
    ) -> (frames: [CGRect], size: CGSize) {
        let maxWidth = proposal.width ?? .infinity
        var frames: [CGRect] = []
        var offsetX: CGFloat = 0
        var offsetY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var rowStart = 0
        var used: CGSize = .zero
        // Right-align the just-closed row against `maxWidth`.
        func closeRow() {
            let rowWidth = offsetX - spacing
            let shift = maxWidth - rowWidth
            for index in rowStart ..< frames.count {
                frames[index].origin.x += shift
            }
            used.width = max(used.width, rowWidth)
            offsetX = 0
            offsetY += rowHeight + spacing
            rowHeight = 0
            rowStart = frames.count
        }
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if offsetX + size.width > maxWidth, offsetX > 0 {
                closeRow()
            }
            frames.append(CGRect(origin: CGPoint(x: offsetX, y: offsetY), size: size))
            offsetX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        if frames.count > rowStart {
            closeRow()
        }
        used.height = offsetY + rowHeight
        return (frames, used)
    }

}

/// One fact row — a regular value, or a secondary `.callout` line
/// under it for the Memory-used Neural-Engine qualifier (`docs/copy.md`
/// "Typography").
private struct FactRowView: View {

    let row: OverviewViewModel.FactRow

    var body: some View {
        LabeledContent(row.label) {
            VStack(alignment: .trailing, spacing: 1) {
                Text(row.value)
                    .foregroundStyle(
                        row.isExplanation ? .secondary : .primary
                    )
                if let qualifier = row.qualifier {
                    Text(qualifier)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

}
