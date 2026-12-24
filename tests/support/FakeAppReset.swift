//
//  FakeAppReset.swift
//  Test support: Recorded-call `AppResetting`: ordered step log + a scripted failure.
//

import Foundation
@testable import SuperYap

/// Recorded-call `AppResetting`: ordered step log + a scripted failure
/// so tests can assert which step the alert names (`docs/ui.md`
/// "About · Storage").
final class FakeAppReset: AppResetting, @unchecked Sendable {

    /// Every step, in order.
    private(set) var calls: [String] = []
    /// Which step throws — the test's scripted failure.
    var failureOn: String?

    /// Whether `quitter.terminate()` ran — the fake can't quit, so the
    /// test checks the call order ends before it.
    func deleteDataFolder() throws(AppDataError) {
        calls.append("deleteDataFolder")
        try fail("deleteDataFolder")
    }

    func clearDefaults() throws(AppDataError) {
        calls.append("clearDefaults")
        try fail("clearDefaults")
    }

    func resetPermissions() throws(AppDataError) {
        calls.append("resetPermissions")
        try fail("resetPermissions")
    }

    func trashApp() throws(AppDataError) {
        calls.append("trashApp")
        try fail("trashApp")
    }

    func relaunch() throws(AppDataError) {
        calls.append("relaunch")
        try fail("relaunch")
    }

    /// Throws the scripted error when this step is `failureOn`.
    private func fail(_ step: String) throws(AppDataError) {
        if failureOn == step {
            throw AppDataError.stepFailed(step)
        }
    }

}
