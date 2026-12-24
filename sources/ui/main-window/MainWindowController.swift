//
//  MainWindowController.swift
//  Main window module: Hosts the main window and its tabs.
//

import AppKit
import SwiftUI

/// The AppKit shell for the single window — owns an `NSWindow` whose
/// `contentViewController` is a settings-style `NSTabViewController`
/// (`tabStyle = .toolbar`) while tabs show, or an onboarding hosting
/// controller during first run (`docs/ui.md` "The window": opens at
/// 640×520, resizable with that as the minimum, ⌘W hides it and the
/// app lives on in the menu bar).
///
/// Recheck-on-return: the `NSApplication.didBecomeActiveNotification`
/// subscription lives here (AppKit layer, never the view model) and
/// calls `MainWindowViewModel.onWindowActivated()`.
@MainActor
public final class MainWindowController: NSObject, MainWindowControlling {

    /// The window's fixed content size (`docs/ui.md`: opens at 640×520,
    /// resizable with that as the minimum).
    public static let contentSize = NSSize(width: 640, height: 520)

    private let viewModel: MainWindowViewModel
    private let activationPolicy: any ActivationPolicyControlling
    private let quitter: any ApplicationQuitting
    /// The real window — internal so tests can assert the size
    /// contract survives controller assignment (`docs/ui.md`).
    let window: NSWindow
    /// The settings-style tab controller — the window's
    /// `contentViewController` whenever tabs show.
    let tabController: MainTabsController
    /// Onboarding's hosting controller — swaps in as the
    /// `contentViewController` while `showsOnboarding` is set.
    private let onboardingHosting: NSHostingController<OnboardingView>
    /// Every tab's view model — the minimize path suspends/resumes the
    /// surfaces that would otherwise keep running unseen.
    private let content: MainWindowContent
    /// Retained observer token. Never removed: the block captures
    /// `weak self`, so after the controller dies the notification
    /// harmlessly no-ops — and the controller lives for the app's
    /// lifetime anyway. (`deinit` cannot touch it — a @MainActor
    /// deinit is nonisolated and `NSObjectProtocol` is not
    /// `Sendable`.)
    private var activationObserver: NSObjectProtocol?

    /// Creates the controller hosting the four tabs + onboarding.
    /// - Parameters:
    ///   - viewModel: shared tab/onboarding state — `open(tab:)` writes
    ///     `selectedTab`, activation calls `onWindowActivated()`.
    ///   - content: every tab's view model + the shared status bar.
    ///   - activationPolicy: drives the Dock icon — `.regular` while
    ///     the window shows, `.accessory` once it hides.
    ///   - quitter: closing the window *during onboarding* terminates
    ///     the app — there is no menu bar to live in yet.
    public init(
        viewModel: MainWindowViewModel,
        content: MainWindowContent,
        activationPolicy: any ActivationPolicyControlling,
        quitter: any ApplicationQuitting
    ) {
        self.viewModel = viewModel
        self.content = content
        self.activationPolicy = activationPolicy
        self.quitter = quitter
        tabController = MainTabsController(
            content: content, viewModel: viewModel
        )
        onboardingHosting = NSHostingController(
            rootView: OnboardingView(viewModel: content.onboarding)
        )
        window = NSWindow(
            contentRect: NSRect(
                origin: .zero, size: Self.contentSize
            ),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        tabController.onSelect = { [weak self] tab in
            guard viewModel.selectedTab != tab else { return }
            viewModel.selectedTab = tab
            viewModel.noteManualSelection()
            self?.updateHeroMotion()
        }
        window.title = viewModel.windowTitle
        // System Settings uses the darker grouped content surface,
        // not the default window white.
        window.backgroundColor = .controlBackgroundColor
        window.contentViewController = viewModel.showsOnboarding
            ? onboardingHosting
            : tabController
        // The hosting/tab controller resizes the window to the view's
        // fitting size — restore the designed size and pin it as the
        // floor. Every tab scrolls, so larger text scales up instead
        // of clipping.
        window.setContentSize(Self.contentSize)
        window.contentMinSize = Self.contentSize
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        observeViewModel()
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.viewModel.onWindowActivated()
            }
        }
    }

    /// Selects `tab`, orders the window front, and activates the app —
    /// every explicit "open the window" destination (menu Settings,
    /// banner actions). The pick counts as the user's: it owns the tab
    /// from here on (`docs/ui.md` "Start tab").
    public func open(tab: WindowTab) {
        viewModel.selectedTab = tab
        viewModel.noteManualSelection()
        open()
    }

    /// Orders the window front on the view model's current tab and
    /// activates the app — the non-explicit open: launch's onboarding
    /// show and Finder/Dock reopen. The start-tab rule stays in charge;
    /// no selection is written and nothing counts as a user pick, so an
    /// auto-picked tab still lifts when readiness flips.
    public func open() {
        if window.contentViewController == nil {
            // Reattach what `close()` detached, keeping the user's frame.
            let frame = window.frame
            applyViewModelToChrome()
            window.setFrame(frame, display: false)
        }
        window.title = viewModel.windowTitle
        window.makeKeyAndOrderFront(nil)
        activationPolicy.setDockVisible(true)
        NSApplication.shared.activate()
        // Visible now — arm the readiness observation and the scoped
        // permission poll (`MainWindowViewModel.setWindowVisible`).
        viewModel.setWindowVisible(true)
        updateHeroMotion()
    }

    /// View model → tab controller + title + which root is installed.
    /// Re-installed after every change so observation keeps tracking
    /// (`docs/architecture.md` — the same pattern
    /// `IndicatorController` uses).
    private func observeViewModel() {
        withObservationTracking {
            _ = viewModel.selectedTab
            _ = viewModel.showsOnboarding
            _ = viewModel.windowTitle
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.applyViewModelToChrome()
                self?.observeViewModel()
            }
        }
    }

    /// Mirrors the view model onto window chrome: the selected tab,
    /// the onboarding/tabs swap, the title.
    private func applyViewModelToChrome() {
        let index = WindowTab.allCases.firstIndex(of: viewModel.selectedTab) ?? 0
        if tabController.selectedTabViewItemIndex != index {
            tabController.selectedTabViewItemIndex = index
        }
        window.contentViewController = viewModel.showsOnboarding
            ? onboardingHosting
            : tabController
        window.title = viewModel.windowTitle
        updateHeroMotion()
    }

    /// Recomputes whether the Overview hero may animate — true only
    /// while Overview is the selected tab of the on-screen, key
    /// window, so the compositor never burns cycles on a hidden hero.
    private func updateHeroMotion() {
        let isActive = window.isVisible && !window.isMiniaturized && window.isKeyWindow
            && window.occlusionState.contains(.visible)
            && window.contentViewController === tabController
            && viewModel.selectedTab == .overview
        if content.overview.isHeroActive != isActive {
            content.overview.isHeroActive = isActive
        }
    }

    /// Hides the window; the app keeps living in the menu bar and the
    /// Dock icon disappears. The content detaches too: a closed window
    /// keeps its views, so SwiftUI never sends `onDisappear` and loops,
    /// symbol effects, and the Practice mic meter would run unseen.
    /// `open()` reattaches it.
    public func close() {
        content.overview.isHeroActive = false
        viewModel.setWindowVisible(false)
        window.close()
        window.contentViewController = nil
        activationPolicy.setDockVisible(false)
    }

    /// Minimized windows run no observation or polls — deminiaturize
    /// re-arms them (`docs/ai/`-style "idle means quiet"). Minimizing
    /// sends no `onDisappear`, so the live surfaces are suspended
    /// through the same lifecycle their views use.
    public func windowDidMiniaturize(_: Notification) {
        content.overview.isHeroActive = false
        viewModel.setWindowVisible(false)
        content.practice.onDisappear()
        content.overview.stopObserving()
    }

    /// Back on screen — re-arm observation and the scoped poll, and
    /// resume only the surface that is actually showing (the tab
    /// never left, so no `onAppear` fires by itself). Onboarding and
    /// tab selection are untouched.
    public func windowDidDeminiaturize(_: Notification) {
        updateHeroMotion()
        viewModel.setWindowVisible(true)
        guard viewModel.showsOnboarding == false else { return }
        switch viewModel.selectedTab {
        case .overview:
            // Only a refresh the view last asked for comes back —
            // a collapsed Overview stays quiet.
            content.overview.resumeWindowObservation()
        case .practice:
            content.practice.onAppear()
        default:
            break
        }
    }

}

/// The settings-style tab controller — `tabStyle = .toolbar` puts the
/// four tabs in the window's title bar exactly the way System
/// Settings does it, with AppKit drawing the selected tile (no
/// hand-built `NSToolbarItem`s — `docs/ui.md` "The window").
@MainActor
public final class MainTabsController: NSTabViewController {

    /// Which window tab a selection maps to — the controller calls it
    /// back on `tabView(_:didSelect:)`.
    var onSelect: ((WindowTab) -> Void)?

    /// Creates the four `NSTabViewItem`s — one per `WindowTab`, each
    /// hosting the tab's SwiftUI view inside `MainTabRoot`.
    public init(
        content: MainWindowContent,
        viewModel: MainWindowViewModel
    ) {
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        // The toolbar is the only navigation — the window title comes
        // from the view model, not the selected tab.
        canPropagateSelectedChildViewControllerTitle = false
        // The window's fixed size never follows a tab's fitting size.
        preferredContentSize = MainWindowController.contentSize
        for tab in WindowTab.allCases {
            let item = NSTabViewItem(
                viewController: NSHostingController(
                    rootView: content.view(for: tab)
                )
            )
            item.label = tab.title
            item.image = NSImage(
                systemSymbolName: tab.systemImage,
                accessibilityDescription: tab.title
            )
            addTabViewItem(item)
        }
        selectedTabViewItemIndex = WindowTab.allCases.firstIndex(
            of: viewModel.selectedTab
        ) ?? 0
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    /// Tab click → the view model's `selectedTab`.
    override public func tabView(
        _: NSTabView, didSelect tabViewItem: NSTabViewItem?
    ) {
        guard let item = tabViewItem,
              let index = tabViewItems.firstIndex(where: { $0 === item })
        else { return }
        onSelect?(WindowTab.allCases[index])
    }

}

extension MainWindowController: NSWindowDelegate {

    /// ⌘W / the close button hides the window — during onboarding
    /// (before the menu bar exists) it terminates the app instead
    /// (`docs/ui.md` "The window").
    public func windowShouldClose(_: NSWindow) -> Bool {
        if viewModel.showsOnboarding {
            quitter.terminate()
            return false
        }
        close()
        return false
    }

    /// The window becoming key is one of the events that can make the
    /// hero eligible to animate — re-evaluate the gate.
    public func windowDidBecomeKey(_: Notification) {
        updateHeroMotion()
    }

    /// Losing key status suspends the hero outright — a window that is
    /// not key animates nothing.
    public func windowDidResignKey(_: Notification) {
        content.overview.isHeroActive = false
    }

    /// Occlusion (fully covered window, other-space fullscreen) changes
    /// `occlusionState` without visibility or key notifications — it is
    /// part of the same hero gate.
    public func windowDidChangeOcclusionState(_: Notification) {
        updateHeroMotion()
    }

}

public final class SystemActivationPolicy: ActivationPolicyControlling {

    /// Creates the production policy.
    public init() {}

    public func setDockVisible(_ visible: Bool) {
        NSApplication.shared.setActivationPolicy(visible ? .regular : .accessory)
    }

}
