//
//  MainWindowView.swift
//  Main window module: Every tab's view model plus the shared status bar — the controller.
//

import AppKit
import SwiftUI

/// Every tab's view model plus the shared status bar — the controller
/// turns each into an `NSHostingController` under the
/// `NSTabViewController` (`docs/ui.md` "The window").
public struct MainWindowContent {

    public let settings: SettingsViewModel
    public let models: ModelsViewModel
    public let history: HistoryViewModel
    public let permissions: PermissionsViewModel
    public let overview: OverviewViewModel
    /// Practice tab — mic meter + dictate-into box.
    public let practice: PracticeViewModel
    public let onboarding: OnboardingViewModel
    public let statusBar: StatusBarViewModel

    /// Creates the content bundle with every collaborator injected.
    public init(
        settings: SettingsViewModel,
        models: ModelsViewModel,
        history: HistoryViewModel,
        permissions: PermissionsViewModel,
        overview: OverviewViewModel,
        practice: PracticeViewModel,
        onboarding: OnboardingViewModel,
        statusBar: StatusBarViewModel
    ) {
        self.settings = settings
        self.models = models
        self.history = history
        self.permissions = permissions
        self.overview = overview
        self.practice = practice
        self.onboarding = onboarding
        self.statusBar = statusBar
    }

    /// The SwiftUI root for `tab` — its view inside the shared
    /// `MainTabRoot` so the floating status bar sits under every tab.
    @MainActor func view(for tab: WindowTab) -> some View {
        MainTabRoot(statusBar: statusBar) {
            switch tab {
            case .overview: AnyView(overviewTab)
            case .settings: AnyView(
                    SettingsView(
                        viewModel: settings,
                        models: models,
                        permissions: permissions
                    )
                )
            case .history: AnyView(HistoryView(viewModel: history))
            case .practice: AnyView(PracticeView(viewModel: practice))
            }
        }
    }

    /// The Overview tab — the sample expands it on request for the
    /// release window captures (`-overview-expanded`).
    @MainActor private var overviewTab: OverviewView {
        #if SY_SAMPLE
            OverviewView(viewModel: overview, initiallyExpanded: CommandLine.arguments.contains("-overview-expanded"))
        #else
            OverviewView(viewModel: overview)
        #endif
    }

}

/// The shared tab root — the tab content plus the floating status bar
/// as a `.safeAreaInset`, so rows scroll beneath it and the last row
/// stays reachable (`docs/ui.md` "Status bar").
struct MainTabRoot<Content: View>: View {

    /// The status bar's view model — shared across all four tabs.
    let statusBar: StatusBarViewModel
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom) {
                StatusBarView(viewModel: statusBar)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
            }
    }

}
