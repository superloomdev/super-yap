//
//  OverviewCreditsSection.swift
//  Main window module: Compact build credits and model attribution.
//

import SwiftUI

/// Build credit and model references at the end of Overview's expanded view.
struct OverviewCreditsSection: View {

    struct ModelCredit: Identifiable {

        let id: String
        let name: String
        let conversionCredit: LocalizedStringKey?
        let cardURL: URL?
        let distributionTitle: LocalizedStringKey
        let distributionURL: URL?
        let licenseTitle: LocalizedStringKey

    }

    let buildWebsiteURL: URL?
    let repositoryURL: URL?
    let models: [ModelCredit]
    let appLicenseTitle: String
    let showNotices: () -> Void

    var body: some View {
        Section("Credits and licenses") {
            HStack(alignment: .top, spacing: 12) {
                HStack(spacing: 4) {
                    Text("Built by")
                        .fontWeight(.semibold)
                    if let buildWebsiteURL {
                        externalLink("Superloom", to: buildWebsiteURL)
                    } else {
                        Text("Superloom")
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(verbatim: appLicenseTitle)
                        .foregroundStyle(.secondary)
                    if let repositoryURL {
                        externalLink("GitHub", to: repositoryURL)
                    }
                }
            }
            ForEach(models) { model in
                modelCreditRow(model)
            }
            Text("Downloading the model requires a one-time internet connection.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Open-source notices", action: showNotices)
                .pointingHand()
        }
    }

    private func modelCreditRow(_ model: ModelCredit) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: model.name)
                    .fontWeight(.semibold)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                licenseLabel(model)
            }
            if let conversionCredit = model.conversionCredit {
                Text(conversionCredit)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    modelLinks(model)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 5) {
                    modelLinks(model)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func licenseLabel(_ model: ModelCredit) -> some View {
        Text(model.licenseTitle)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.trailing)
    }

    @ViewBuilder private func modelLinks(_ model: ModelCredit) -> some View {
        if let url = model.cardURL {
            externalLink("Model card", to: url)
        }
        if let url = model.distributionURL {
            externalLink(model.distributionTitle, to: url)
        }
    }

    private func externalLink(_ title: LocalizedStringKey, to url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 4) {
                Text(title)
                Image(systemName: "arrow.up.right")
                    .font(.caption2)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityHint("Opens in your browser")
        .pointingHand()
    }

}
