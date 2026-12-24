//
//  MenuBarController.swift
//  Menu bar module: renders the native status item and its menu.
//

@preconcurrency import AppKit
import Observation

/// `ApplicationQuitting` over the real `NSApplication.terminate`.
@MainActor
public final class SystemApplicationQuitter: ApplicationQuitting {

    /// Creates the production quitter.
    public init() {}

    public func terminate() {
        NSApplication.shared.terminate(nil)
    }

}

/// The AppKit shell for the menu bar item — a thin renderer over
/// `MenuBarViewModel` (`docs/ui.md` "Menu bar item").
///
/// Two update paths:
/// - `withObservationTracking` (re-registered after every change) pushes
///   the icon + status-line text live while a dictation is observed —
///   `DictationCoordinator` is `@Observable`, so `state`/`elapsed` reads
///   inside the VM's computed properties are tracked.
/// - `menuNeedsUpdate` rebuilds the whole menu each time it opens, which
///   refreshes the non-observable reads (`stats.recent`,
///   `launchAtLogin.isEnabled`) plus every verb's enabled state.
///
/// While recording, a 24 fps main-run-loop `Timer` steps `StatusMark`'s
/// listening dance; the timer stops on any other state and
/// `prefers-reduced-motion` pins the resting frame (`docs/ui.md`).
@MainActor
public final class MenuBarController: NSObject, MenuBarControlling {

    private let viewModel: MenuBarViewModel
    private let reduceMotion: any ReduceMotionChecking
    private let hotkey: any HotkeyMonitoring
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var statusLineView: StatusLineView?
    private var installed = false
    /// The 24 fps recording animation driver — `nil` unless recording.
    private var recordingTimer: Timer?
    /// Monotonically increasing frame counter; wrapped mod 18.
    private var recordingTick = 0
    /// The bars-and-dots status mark — draws the idle glyph, owns the
    /// pointer-entry bounce, and supplies the listening frames.
    private var statusMark: StatusMark?
    /// The listening-dance timer is already running — elapsed-time
    /// status ticks must not restart it at frame 0.
    private var recordingInstalled = false
    /// Posts when the system Reduce Motion option flips — re-read while
    /// the item is installed so a live take pins or resumes its dance.
    private var reduceMotionObserver: NSObjectProtocol?

    /// Creates the controller.
    /// - Parameters:
    ///   - viewModel: the decision layer this renders.
    ///   - reduceMotion: gates the recording animation to a static frame.
    ///   - hotkey: told when a menu opens so its tap watches the chord
    ///     (`docs/flows.md`).
    public init(
        viewModel: MenuBarViewModel,
        reduceMotion: any ReduceMotionChecking,
        hotkey: any HotkeyMonitoring
    ) {
        self.viewModel = viewModel
        self.reduceMotion = reduceMotion
        self.hotkey = hotkey
    }

    /// Installs the status item + menu and starts observing the view model.
    public func install() {
        guard installed == false else { return }
        installed = true
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.setAccessibilityLabel(String(localized: "Super Yap"))
        statusItem = item
        let mark = StatusMark(reduceMotion: reduceMotion)
        mark.attach(to: item.button)
        mark.onHoverChange = { [weak self] hovering in
            self?.statusMarkHover(hovering)
        }
        statusMark = mark
        menu.delegate = self
        item.menu = menu
        applyState()
        startObserving()
        reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshMotion()
            }
        }
    }

    /// Removes the status item and stops observing.
    public func remove() {
        installed = false
        stopRecordingTimer()
        statusMark?.detach()
        statusMark = nil
        recordingInstalled = false
        if let reduceMotionObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(reduceMotionObserver)
        }
        reduceMotionObserver = nil
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }

    // MARK: - Observation

    /// Re-arms itself after each change so observation keeps firing for
    /// the status item's lifetime (the documented "re-invocation" pattern;
    /// `installed` gates re-registration so `remove` unwinds the chain).
    private func startObserving() {
        guard installed else { return }
        withObservationTracking {
            _ = viewModel.statusText
            _ = viewModel.iconState
            _ = viewModel.showsStatusLine
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.applyState()
                self?.startObserving()
            }
        }
    }

    /// Pushes the current icon + status text into AppKit and drives the
    /// recording animation. A dictation starting or ending while the
    /// menu is open adds/removes the status line — rebuild then, unless
    /// the user is hovering a row.
    private func applyState() {
        updateIcon(for: viewModel.iconState)
        statusLineView?.text = viewModel.statusText
        if menu.highlightedItem == nil {
            rebuildMenu()
        }
    }

    /// Switches the status item to the state's glyph; recording either
    /// starts the 24 fps dance or pins the resting frame under reduced
    /// motion, and every other state stops the timer.
    private func updateIcon(for state: MenuIconState) {
        switch state {
        case .idle:
            // The mark owns the idle glyph: one static frame, no tint,
            // and the bounce only on entry.
            stopRecordingTimer()
            recordingInstalled = false
            statusItem?.button?.contentTintColor = nil
            statusMark?.showIdle()
        case .recording:
            // A live state keeps its own glyph — just stop a bounce
            // that could write an idle frame over it.
            statusMark?.cancelRipple()
            // Elapsed-time ticks re-run `applyState` every second; the
            // dance keeps its cadence instead of restarting at frame 0.
            guard recordingInstalled == false else { return }
            recordingInstalled = true
            recordingTick = 0
            // Template image + no explicit tint — AppKit picks the
            // native foreground for the current menu bar appearance.
            statusItem?.button?.contentTintColor = nil
            statusItem?.button?.image = statusMark?.recordingImage(frame: 0)
            guard reduceMotion.shouldReduceMotion == false else { return }
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 24.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.advanceRecordingFrame()
                }
            }
        case .transcribing, .attention:
            stopRecordingTimer()
            recordingInstalled = false
            statusMark?.cancelRipple()
            setIcon(state: state)
            statusItem?.button?.contentTintColor = state == .attention ? .systemRed : nil
        }
    }

    /// One timer tick → next listening-dance frame. A queued last tick
    /// must not overwrite the post-take icon or pin a frame after
    /// motion was switched off.
    private func advanceRecordingFrame() {
        guard recordingInstalled,
              viewModel.iconState == .recording,
              reduceMotion.shouldReduceMotion == false
        else { return }
        recordingTick += 1
        statusItem?.button?.image = statusMark?.recordingImage(frame: recordingTick)
    }

    /// Invalidates the animation driver when the state leaves recording.
    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
    }

    /// Resolves the catalog imageset for a non-recording state —
    /// the listening glyph is `StatusMark`'s drawn frames instead.
    /// The brand glyph is never an SF Symbol.
    private func setIcon(state: MenuIconState) {
        let image = NSImage(named: MenuBarAssets.imageName(for: state))
        image?.isTemplate = MenuBarAssets.isTemplate(for: state)
        statusItem?.button?.image = image
    }

    // MARK: - Menu construction

    /// Rebuilds the whole menu from the view model — called by
    /// `menuNeedsUpdate` each time the menu opens, so live-but-unobserved
    /// values (recent items, the launch-at-login check) are always fresh.
    private func rebuildMenu() {
        menu.removeAllItems()
        // Keep the status line first so readiness errors stay discoverable.
        if viewModel.showsStatusLine {
            let line = StatusLineView(text: viewModel.statusText)
            statusLineView = line
            menu.addItem(disabled(line))
            menu.addItem(.separator())
        } else {
            statusLineView = nil
        }
        menu.addItem(item(
            String(localized: "Copy Last Transcript"),
            action: #selector(copyLast),
            isEnabled: viewModel.hasRecentTranscript
        ))
        menu.addItem(recentItem())
        menu.addItem(.separator())
        // Plain "Settings" — no ellipsis, icon, or key equivalent
        // (`docs/ui.md` "Menu").
        menu.addItem(item(String(localized: "Settings"), action: #selector(openSettings)))
        // "Floating Mic Button": trailing On/Off badge like
        // Launch at Login — no left checkmark.
        let mic = item(
            String(localized: "Floating Mic Button"),
            action: #selector(toggleFloatingMicButton)
        )
        mic.badge = NSMenuItemBadge(
            string: viewModel.showsFloatingMicButton
                ? String(localized: "On")
                : String(localized: "Off")
        )
        menu.addItem(mic)
        // "Launch at Login": no colon, no checkmark — the state is a
        // trailing On/Off badge like a key equivalent (docs/ui.md).
        let launchItem = item(String(localized: "Launch at Login"), action: #selector(toggleLaunchAtLogin))
        launchItem.badge = NSMenuItemBadge(string: viewModel.launchAtLoginBadge)
        menu.addItem(launchItem)
        menu.addItem(.separator())
        menu.addItem(item("Quit Super Yap", action: #selector(quit), keyEquivalent: "q"))
    }

    /// The Recent ▸ submenu — last 10 utterances, click copies. Disabled
    /// when empty; the submenu is the whole history UI (`docs/ui.md`).
    private func recentItem() -> NSMenuItem {
        let recent = NSMenuItem(title: "Recent", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for item in viewModel.recentItems {
            submenu.addItem(self.item(
                item.title,
                action: #selector(copyRecent(_:)),
                representedObject: item.id
            ))
        }
        submenu.addItem(.separator())
        submenu.addItem(item(
            String(localized: "Show All…"),
            action: #selector(showAllRecent(_:))
        ))
        recent.submenu = submenu
        recent.isEnabled = viewModel.recentItems.isEmpty == false
        return recent
    }

    /// Plain enabled menu item bound to `self` via `#selector`.
    private func item(
        _ title: String,
        action: Selector,
        keyEquivalent: String = "",
        state: NSControl.StateValue = .off,
        representedObject: Any? = nil,
        isEnabled: Bool = true
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        item.state = state
        item.representedObject = representedObject
        item.isEnabled = isEnabled
        return item
    }

    /// Wraps a custom view in a disabled item (the status line).
    private func disabled(_ view: NSView) -> NSMenuItem {
        let item = NSMenuItem()
        item.view = view
        item.isEnabled = false
        return item
    }

    // MARK: - Actions (forwarded to the view model)

    @objc private nonisolated func copyLast() {
        runMenuCallback { viewModel.copyLastTranscript() }
    }

    /// "Show All…" → the History tab.
    @objc private nonisolated func showAllRecent(_: NSMenuItem) {
        runMenuCallback { viewModel.showAllRecent() }
    }

    @objc private nonisolated func copyRecent(_ sender: NSMenuItem) {
        runMenuCallback {
            guard let id = sender.representedObject as? UUID else { return }
            viewModel.copyRecent(id: id)
        }
    }

    @objc private nonisolated func openSettings() {
        runMenuCallback { viewModel.openSettings() }
    }

    @objc private nonisolated func toggleLaunchAtLogin() {
        runMenuCallback { viewModel.toggleLaunchAtLogin() }
    }

    @objc private nonisolated func quit() {
        runMenuCallback { viewModel.quit() }
    }

    @objc private nonisolated func toggleFloatingMicButton() {
        runMenuCallback { viewModel.toggleFloatingMicButton() }
    }

    /// Pointer entered/exited the status item — plays or cancels the
    /// one-shot bounce while the mark owns the glyph (idle, menu
    /// closed); a live state or an open menu keeps its image.
    private func statusMarkHover(_ hovering: Bool) {
        guard viewModel.iconState == .idle, hotkey.menuOpen == false else { return }
        if hovering {
            statusMark?.playRipple()
        } else {
            statusMark?.resetAnimation()
        }
    }

    /// The controls window's "Play menu-bar hover" — the same gates
    /// and frames as a real pointer entry (sample only).
    func previewMenuBarHover() {
        guard viewModel.iconState == .idle, hotkey.menuOpen == false else { return }
        statusMark?.previewHover()
    }

    /// A Reduce Motion change reconciles the status mark — while idle
    /// it cancels a preview bounce; mid-recording the icon update runs
    /// again so the dance timer stops on the pinned resting frame or
    /// resumes while still recording.
    func refreshMotion() {
        guard viewModel.iconState == .idle else {
            recordingInstalled = false
            updateIcon(for: viewModel.iconState)
            return
        }
        statusMark?.resetAnimation()
    }

}

extension MenuBarController: NSMenuDelegate {

    /// Rebuilds the menu just before it is shown.
    public nonisolated func menuNeedsUpdate(_: NSMenu) {
        runMenuCallback { rebuildMenu() }
    }

    /// macOS holds the Carbon hotkey during tracking — tell the service
    /// to watch its tap instead (`docs/flows.md`).
    public nonisolated func menuWillOpen(_ menu: NSMenu) {
        runMenuCallback {
            // Stop a bounce before AppKit enters tracking.
            statusMark?.cancelRipple()
            if viewModel.iconState == .idle {
                statusMark?.showIdle()
            }
            hotkey.menuOpen = true
            hotkey.menuTrackingCancel = { [weak menu] in
                menu?.cancelTracking()
            }
        }
    }

    /// Menu closed — normal Carbon hotkey handling resumes.
    public nonisolated func menuDidClose(_: NSMenu) {
        runMenuCallback {
            hotkey.menuOpen = false
            hotkey.menuTrackingCancel = nil
        }
    }

}

/// The non-interactive status row: a 10 px grey dot plus
/// secondary/disabled text (`docs/ui.md`: "10 px grey dot, never red",
/// tertiary color).
final class StatusLineView: NSView {

    private let label = NSTextField(labelWithString: "")

    /// The status text (`Idle` / `Recording · 0:07` / `Transcribing…`).
    var text: String {
        get { label.stringValue }
        set { label.stringValue = newValue }
    }

    /// Creates the row.
    init(text: String) {
        // NSMenuItem sizes a .view item from the view's frame, not its
        // fittingSize — a .zero frame renders zero-height. Height fits
        // the menu font including descenders ("Recording").
        let font = NSFont.menuFont(ofSize: 0)
        let textHeight = ceil(font.ascender - font.descender + font.leading)
        super.init(frame: NSRect(
            x: 0, y: 0, width: 220,
            height: textHeight + 10
        ))
        autoresizingMask = [.width]
        let dot = NSView()
        dot.wantsLayer = true
        // Concentric recording dot — lighter ring + solid center.
        dot.layer?.backgroundColor = NSColor.systemGray.withAlphaComponent(0.35).cgColor
        dot.layer?.cornerRadius = 5
        let core = NSView()
        core.wantsLayer = true
        core.layer?.backgroundColor = NSColor.systemGray.cgColor
        core.layer?.cornerRadius = 3
        dot.addSubview(core)
        core.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            core.widthAnchor.constraint(equalToConstant: 6),
            core.heightAnchor.constraint(equalToConstant: 6),
            core.centerXAnchor.constraint(equalTo: dot.centerXAnchor),
            core.centerYAnchor.constraint(equalTo: dot.centerYAnchor)
        ])

        label.stringValue = text
        label.textColor = .tertiaryLabelColor
        label.font = font

        dot.translatesAutoresizingMaskIntoConstraints = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dot)
        addSubview(label)
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
            // Dot centred on the text's visual middle, not the frame's.
            dot.centerYAnchor.constraint(
                equalTo: label.firstBaselineAnchor,
                constant: -font.xHeight / 2
            ),
            label.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        ])
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil // unreachable — NSCoding is never used
    }

}
