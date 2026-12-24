//
//  PracticeViewModel.swift
//  Main window module: Practice tab — a live mic meter and a text box.
//

import Foundation
import KeyboardShortcuts

/// The Practice tab's view model — a live mic-level meter plus the
/// text box the dictation lands in (`docs/ui.md` "Practice"). The
/// meter owns a dedicated capture instance so a real dictation never
/// fights it for the device; dictation pastes at the cursor, so with
/// this window frontmost and the editor focused the transcript lands
/// in the box by itself — no special plumbing.
@MainActor
@Observable
public final class PracticeViewModel {

    /// The row's live mic-level meter — owned here so the view is a
    /// function of the model.
    public let micMeter: PracticeMicMeter?

    /// The hotkey seam for the hint's real shortcut (`KeyCapRow` +
    /// label text).
    public let hotkey: any HotkeyMonitoring

    /// Permission seam — injected in production/sample so the meter
    /// only starts capture when the microphone grant is confirmed.
    /// `nil` in tests keeps the capture fixture behavior.
    private let permissions: (any PermissionChecking)?

    private let clock: any Clocking

    /// The editor's text — transcripts paste here via the normal
    /// ⌘V insertion path.
    public var practiceText = ""

    /// True while the "Return pressed" marker shows under the box —
    /// the view clears it after 2 s.
    public var returnPressed = false

    /// Creates the view model.
    /// - Parameters:
    ///   - capture: backs the mic-level row. Optional so tests can
    ///     construct without touching real audio hardware.
    ///   - hotkey: supplies the real shortcut for the hint.
    ///   - permissions: when injected, the meter only starts after a
    ///     confirmed microphone grant — never a surprise prompt.
    public init(
        capture: (any AudioCapturing)?,
        hotkey: any HotkeyMonitoring,
        permissions: (any PermissionChecking)? = nil,
        clock: any Clocking = SystemClock()
    ) {
        micMeter = capture.map { PracticeMicMeter(capture: $0) }
        self.hotkey = hotkey
        self.permissions = permissions
        self.clock = clock
    }

    /// Tab appears — the meter runs only while the screen is up, and
    /// only with a confirmed microphone grant (`docs/permissions.md`).
    public func onAppear() {
        if let permissions {
            permissions.recheck()
            guard permissions.microphone == .granted else { return }
        }
        micMeter?.start()
    }

    /// Tab disappears — stop the meter.
    public func onDisappear() {
        micMeter?.stop()
    }

    /// A Return arrived in the editor — the view shows the marker and
    /// posts the VoiceOver announcement.
    public func noteReturn() {
        returnPressed = true
    }

    /// Clears the marker after two seconds unless the view task is cancelled.
    func clearReturnAfterDelay() async {
        do {
            try await clock.sleep(for: .seconds(2))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }
        returnPressed = false
    }

    /// The hint's accessibility label with the real hotkey
    /// interpolated (`docs/ui.md` "Practice").
    public var hint: String {
        "Press \(hotkey.shortcutDescription), say something, press again, the text lands below."
    }

    /// The hint's keycaps for `KeyCapRow`.
    public var hotkeyCaps: [String] {
        KeyCapRow.caps(for: hotkey.currentShortcut ?? .toggleDefault)
    }

}
