//
//  DictationCoordinatorRequests.swift
//  Dictation module: Routes requests into the dictation lifecycle.
//

import Foundation

/// The verbs non-hotkey UI calls — the floating mic button, the
/// indicator's stop/cancel, and system-driven stops all share the
/// hotkey's state machine (`docs/flows.md`).
public extension DictationCoordinator {

    /// Direct start — the floating mic button's click (`docs/flows.md`).
    /// Identical to a hotkey press's begin path: starts only while
    /// idle, runs the same readiness and permission preflight, and
    /// synthesizes no key events. Repeat calls while a take is
    /// starting or listening are no-ops.
    func requestStart() async {
        await begin()
    }

    /// Stop button — identical to a second hotkey press.
    func requestStop() {
        if state == .starting || state == .listening {
            playCue(.stop)
            finish(postRoll: true)
        }
    }

    /// System sleep mid-take — the same stop as auto-stop, no post-roll.
    func stopForSystemSleep() {
        if state == .starting || state == .listening {
            finish()
        }
    }

    /// Indicator cancel button — identical to Esc.
    func requestCancel() {
        if state == .starting || state == .listening {
            cancelSession()
        } else {
            dismiss()
        }
    }

    /// Dismisses a result/notice state back to idle.
    func dismiss() {
        switch state {
        case .pasted, .copied, .tooShort, .error, .noPermission, .secureInput:
            resetToIdle()
        default:
            break
        }
    }

}
