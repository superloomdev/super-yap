//
//  PermissionService.swift
//  Permissions module: `PermissionSystem` over the real macOS APIs — the only place.
//

@preconcurrency import ApplicationServices
import AVFoundation
import Foundation
import Observation
import os

/// `PermissionSystem` over the real macOS APIs — the only place
/// `AVCaptureDevice`, `AXIsProcessTrusted*`, and URL opening happen.
public struct SystemPermissionSystem: PermissionSystem {

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "permissions"
    )

    /// Creates the real backend.
    public init() {}

    public func microphoneAuthorizationStatus() -> MicrophonePermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            .granted
        case .notDetermined:
            .notDetermined
        case .denied:
            .denied
        case .restricted:
            .restricted
        @unknown default:
            // A future status we don't know: treat as askable so the user
            // gets a grant path instead of a dead end.
            .notDetermined
        }
    }

    public func requestMicrophoneAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    public func isProcessTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public func promptForAccessibilityTrust() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func resetPermissionRecord(for kind: PermissionKind) {
        let bundleID = Bundle.main.bundleIdentifier ?? "co.superloom.superyap"
        let service = kind == .accessibility ? "Accessibility" : "Microphone"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", service, bundleID]
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // A missing or refused `tccutil` only means no self-heal; the
            // prompt that follows still runs.
            logger.error("tccutil reset failed: \(error, privacy: .private)")
        }
    }

    /// Opens the deep link through `/usr/bin/open` rather than
    /// `NSWorkspace` — core modules may not import AppKit
    /// (`docs/architecture.md` "Module rules"), and `open` is the
    /// Foundation-only way to route a URL to System Settings. A failed
    /// launch is ignored: a dead deep link must never crash the app.
    public func open(_ url: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [url.absoluteString]
        try? process.run()
    }

}

/// `PermissionChecking` over an injected `PermissionSystem`.
///
/// `@Observable` so the Settings › Permissions rows react the moment
/// `recheck()` lands a state change. All state is main-actor per the
/// concurrency model.
@MainActor
@Observable
public final class PermissionService: PermissionChecking {

    private let logger = Logger(
        subsystem: "co.superloom.superyap", category: "permissions"
    )
    private let system: any PermissionSystem

    /// Current microphone authorization, kept live by `recheck()`.
    public private(set) var microphone: MicrophonePermission
    /// Current Accessibility state, kept live by `recheck()`.
    public private(set) var accessibility: AccessibilityPermission

    /// Times the Accessibility fix ran this session — the Settings deep
    /// link opens only from the second press on (the first is prompt-only).
    private var accessibilityPromptCount = 0

    /// Creates the service, reading both permissions eagerly so the first
    /// UI frame already shows the real state.
    /// - Parameter system: OS seam (`SystemPermissionSystem` in production,
    ///   a fake in tests).
    public init(system: any PermissionSystem = SystemPermissionSystem()) {
        self.system = system
        microphone = system.microphoneAuthorizationStatus()
        accessibility = system.isProcessTrusted() ? .trusted : .notTrusted
    }

    /// Assigns `microphone` only when the value actually moved —
    /// `@Observable` notifies on every set, so the 1 Hz poll would
    /// re-render every observer each tick (`docs/ui-motion.md`
    /// "Performance rules").
    private func setMicrophone(_ value: MicrophonePermission) {
        guard value != microphone else { return }
        microphone = value
    }

    /// `setMicrophone`, for `accessibility`.
    private func setAccessibility(_ value: AccessibilityPermission) {
        guard value != accessibility else { return }
        accessibility = value
    }

    /// `.notDetermined` gets the system prompt. `.denied` requests too:
    /// `requestAccess` returns `false` immediately but still creates the
    /// TCC entry for this binary, so the Settings deep link that follows
    /// lands on a real row (unsigned binaries otherwise hit a pane with
    /// no entry). The returned value and `microphone` always agree.
    public func requestMicrophone() async -> Bool {
        setMicrophone(system.microphoneAuthorizationStatus())
        if microphone == .notDetermined || microphone == .denied {
            _ = await system.requestMicrophoneAccess()
            setMicrophone(system.microphoneAuthorizationStatus())
        }
        return microphone == .granted
    }

    /// The one fix path every surface shares. Microphone: `.denied`
    /// resets the app's own TCC row first (a stale row from an earlier
    /// build blocks the prompt forever), then `requestMicrophone()` with
    /// the Settings deep link as fallback. Accessibility: reset the stale
    /// row, then `AXIsProcessTrustedWithOptions` — the system alert that
    /// registers this build's row. The first press is prompt-only; from
    /// the second press on (the alert may have been dismissed) the
    /// Settings deep link opens too.
    public func resolve(_ kind: PermissionKind) async {
        switch kind {
        case .microphone:
            guard microphone != .granted else { return }
            if microphone == .denied {
                system.resetPermissionRecord(for: .microphone)
            }
            if await requestMicrophone() == false {
                openSystemSettings(for: .microphone)
            }
        case .accessibility:
            guard accessibility != .trusted else { return }
            system.resetPermissionRecord(for: .accessibility)
            accessibilityPromptCount += 1
            setAccessibility(system.promptForAccessibilityTrust() ? .trusted : .notTrusted)
            if accessibility == .notTrusted, accessibilityPromptCount > 1 {
                openSystemSettings(for: .accessibility)
            }
        }
    }

    public func recheck() {
        setMicrophone(system.microphoneAuthorizationStatus())
        setAccessibility(system.isProcessTrusted() ? .trusted : .notTrusted)
    }

    /// Opens the permission's System Settings pane. Deliberately changes no
    /// state — merely opening Settings proves nothing about the toggle, and
    /// guessing here is what produced the false "quit and reopen" bug
    /// (plan 002, A2).
    public func openSystemSettings(for permission: PermissionKind) {
        guard let url = permission.systemSettingsURL else { return }
        system.open(url)
    }

}
