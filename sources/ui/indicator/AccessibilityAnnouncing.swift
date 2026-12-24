//
//  AccessibilityAnnouncing.swift
//  Indicator module: The VoiceOver announcement seam — label text only, never transcript.
//

import AppKit

/// Posts a VoiceOver announcement — `docs/platform/native-ui.md`
/// "Accessibility". Callers pass the visible label text; transcript,
/// clipboard, and audio content are never announced.
public protocol AccessibilityAnnouncing: Sendable {

    /// Announces `text` to VoiceOver (high priority).
    func announce(_ text: String)

}

/// The real announcer — `announcementRequested` on `NSApp` (D12).
public struct SystemAnnouncer: AccessibilityAnnouncing {

    /// Creates the announcer.
    public init() {}

    /// Posts `.announcementRequested` at high priority — AppKit work
    /// hops onto the main actor.
    public func announce(_ text: String) {
        Task { @MainActor in
            NSAccessibility.post(
                element: NSApp as Any,
                notification: .announcementRequested,
                userInfo: [
                    .announcement: text,
                    .priority: NSAccessibilityPriorityLevel.high.rawValue
                ]
            )
        }
    }

}
