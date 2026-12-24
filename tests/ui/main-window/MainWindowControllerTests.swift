//
//  MainWindowControllerTests.swift
//  Main window module tests.
//

import AppKit
@testable import SuperYap
import Testing

/// The window's size contract: `NSHostingController` assignment resizes the
/// window to the view's fitting size, so the controller must re-assert the
/// designed size afterwards — this test locks that ordering in.
@Suite("MainWindowController")
@MainActor
struct MainWindowControllerTests {

    private let activationPolicy = FakeActivationPolicy()
    private let quitter = FakeQuitter()

    /// One feed over fresh fakes for each VM.
    private func makeFeed() -> StatsFeed {
        StatsFeed(
            stats: FakeStats(),
            clipboard: FakePasteboard(),
            dictation: FakeDictation()
        )
    }

    /// Builds the controller with the real `MainWindowView` over fakes.
    private func makeController(
        windowViewModel override: MainWindowViewModel? = nil
    ) -> MainWindowController {
        let settings = FakeSettings()
        let permissions = FakePermissions()
        let store = FakeModelStore()
        let hotkey = FakeHotkey()
        let opener = FakeWindowOpener()
        let windowViewModel = override ?? MainWindowViewModel(
            permissions: permissions
        )
        let statusBar = StatusBarViewModel(
            permissions: permissions,
            store: store,
            hotkey: hotkey,
            windowOpener: opener
        )
        let content = MainWindowContent(
            settings: SettingsViewModel(
                settings: settings,
                hotkey: hotkey,
                launchAtLogin: FakeLaunchAtLogin(),
                language: FakeAppLanguage()
            ),
            models: ModelsViewModel(store: store),
            history: HistoryViewModel(
                feed: makeFeed(), clock: TestClock(),
                stats: FakeStats(), recordings: FakeRecordingStore(),
                dictation: FakeDictation(), revealer: FakeFileRevealer()
            ),
            permissions: PermissionsViewModel(permissions: permissions),
            overview: OverviewViewModel(
                marketingVersion: "1.0.0",
                buildNumber: "1",
                systemInfo: FakeSystemInfo(),
                finder: FakeFinderRevealing(),
                settings: settings,
                store: store,
                appData: FakeAppData(),
                appReset: FakeAppReset(),
                quitter: FakeQuitter(),
                statusBar: statusBar,
                windowOpener: opener,
                modelsDirectory: "/tmp/models"
            ),
            practice: PracticeViewModel(capture: nil, hotkey: hotkey),
            onboarding: OnboardingViewModel(
                permissions: permissions,
                store: store,
                settings: settings,
                hotkey: hotkey,
                language: FakeAppLanguage()
            ),
            statusBar: statusBar
        )
        return MainWindowController(
            viewModel: windowViewModel,
            content: content,
            activationPolicy: activationPolicy,
            quitter: quitter
        )
    }

    @Test("the designed size is 640×520")
    func designedSize() {
        #expect(MainWindowController.contentSize == NSSize(width: 640, height: 520))
    }

    @Test("the tab controller carries one item per tab with label + symbol")
    func toolbarItems() {
        let controller = makeController()
        for (index, tab) in WindowTab.allCases.enumerated() {
            let item = controller.tabController.tabViewItems[index]
            #expect(item.label == tab.title)
            #expect(item.image != nil)
        }
    }

    @Test("selecting a tab in the view model selects the tab item")
    func viewModelDrivesToolbar() async {
        let permissions = FakePermissions()
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        let viewModel = MainWindowViewModel(permissions: permissions)
        let controller = makeController(windowViewModel: viewModel)
        viewModel.selectedTab = .history
        await Task.yield()
        #expect(controller.tabController.selectedTabViewItemIndex == 2)
    }

    @Test("the toolbar carries one selectable item per tab")
    func fourTabItems() {
        let permissions = FakePermissions()
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        let controller = makeController(
            windowViewModel: MainWindowViewModel(permissions: permissions)
        )
        #expect(
            controller.tabController.tabViewItems.count
                == WindowTab.allCases.count
        )
        #expect(
            controller.tabController.tabViewItems.allSatisfy {
                $0.image != nil && $0.label.isEmpty == false
            }
        )
    }

    @Test("selecting a tab item drives the view model")
    func toolbarDrivesViewModel() {
        let permissions = FakePermissions()
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        let viewModel = MainWindowViewModel(permissions: permissions)
        let controller = makeController(windowViewModel: viewModel)
        controller.tabController.tabView(
            controller.tabController.tabView,
            didSelect: controller.tabController.tabViewItems[1]
        )
        #expect(viewModel.selectedTab == .settings)
    }

    @Test("onboarding swaps the content view controller")
    func onboardingSwapsRoot() async {
        let viewModel = MainWindowViewModel(permissions: FakePermissions())
        let controller = makeController(windowViewModel: viewModel)
        #expect(
            controller.window.contentViewController
                !== controller.tabController
        )
        viewModel.onboardingDidFinish()
        await Task.yield()
        #expect(
            controller.window.contentViewController
                === controller.tabController
        )
    }

    @Test("closing during onboarding quits the app; afterwards it hides")
    func closeDuringOnboarding() {
        let viewModel = MainWindowViewModel(permissions: FakePermissions())
        let controller = makeController(windowViewModel: viewModel)
        #expect(viewModel.showsOnboarding)
        #expect(controller.windowShouldClose(controller.window) == false)
        #expect(quitter.terminateCalls == 1)
        viewModel.onboardingDidFinish()
        #expect(controller.windowShouldClose(controller.window) == false)
        #expect(quitter.terminateCalls == 1)
    }

    @Test("closing detaches the content so nothing animates unseen; opening restores it")
    func closeDetachesContent() {
        let viewModel = MainWindowViewModel(permissions: FakePermissions(), isReady: { true })
        viewModel.onboardingDidFinish()
        let controller = makeController(windowViewModel: viewModel)
        controller.close()
        #expect(controller.window.contentViewController == nil)
        controller.open()
        #expect(controller.window.contentViewController === controller.tabController)
    }

    @Test("the window keeps the designed content size after hosting the view")
    func designedSizeSurvivesHostingAssignment() {
        let controller = makeController()
        let contentRect = controller.window.contentRect(
            forFrameRect: controller.window.frame
        )
        #expect(contentRect.size == MainWindowController.contentSize)
    }

    @Test("the window is resizable with the designed size as its floor")
    func resizableWithMinimum() {
        let controller = makeController()
        #expect(controller.window.styleMask.contains(.resizable))
        #expect(controller.window.contentMinSize == MainWindowController.contentSize)
    }

    // MARK: - Dock icon policy

    @Test("opening the window shows the Dock icon")
    func openShowsDock() {
        makeController().open(tab: .settings)
        #expect(activationPolicy.calls == [true])
    }

    @Test("closing the window hides the Dock icon")
    func closeHidesDock() {
        let controller = makeController()
        controller.open(tab: .settings)
        controller.close()
        #expect(activationPolicy.calls == [true, false])
    }

    @Test("the close button hides the Dock icon")
    func windowShouldCloseHidesDock() {
        let permissions = FakePermissions()
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        let controller = makeController(
            windowViewModel: MainWindowViewModel(permissions: permissions)
        )
        controller.open(tab: .settings)
        let shouldClose = controller.windowShouldClose(controller.window)
        #expect(shouldClose == false)
        #expect(activationPolicy.calls == [true, false])
    }

    @Test("the first open applies the tab selection to the toolbar")
    func selectionOnFirstShow() async {
        let controller = makeController()
        controller.open(tab: .overview)
        await Task.yield()
        #expect(controller.tabController.selectedTabViewItemIndex == 0)
        #expect(controller.tabController.tabViewItems[0].label == "Overview")
    }

    // MARK: - Start tab ownership

    @Test("the non-explicit open leaves the start-tab rule in charge")
    func plainOpenKeepsAutoPick() {
        let viewModel = MainWindowViewModel(permissions: FakePermissions())
        let controller = makeController(windowViewModel: viewModel)
        controller.open()
        #expect(viewModel.autoPickedTab)
        #expect(activationPolicy.calls == [true])
    }

    @Test("an explicit tab open counts as the user's pick")
    func tabOpenMarksManual() {
        let viewModel = MainWindowViewModel(permissions: FakePermissions())
        let controller = makeController(windowViewModel: viewModel)
        controller.open(tab: .settings)
        #expect(viewModel.autoPickedTab == false)
    }

}
