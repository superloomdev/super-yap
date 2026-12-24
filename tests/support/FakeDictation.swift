//
//  FakeDictation.swift
//  Test support: Scriptable `DictationCoordinating` for UI-module tests.
//

import Foundation
@testable import SuperYap

/// Scriptable `DictationCoordinating` for UI-module tests (indicator and
/// menu view models) — canned state plus recorded verb calls.
@MainActor @Observable
final class FakeDictation: DictationCoordinating {

    /// Every call, in order.
    enum Call: Equatable {

        case start
        case requestStop
        case requestCancel
        case dismiss

    }

    private(set) var calls: [Call] = []

    /// State reported to observers — set directly to script transitions.
    var state: DictationState = .idle
    var previewCommitted = ""
    var previewInterim = ""
    /// Elapsed reported to observers.
    var elapsed: Duration = .zero
    /// Waveform bars reported to observers.
    var levelSamples: [LevelSample] = []
    /// Paste target reported to observers.
    var targetApp: FrontmostApp?

    /// `transcribeKept` scripted answer.
    var keptResult = true

    func transcribeKept(id _: UUID) async -> Bool {
        keptResult
    }

    func start() {
        calls.append(.start)
    }

    func requestStop() {
        calls.append(.requestStop)
    }

    func requestCancel() {
        calls.append(.requestCancel)
    }

    func dismiss() {
        calls.append(.dismiss)
    }

}
