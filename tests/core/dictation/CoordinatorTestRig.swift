//
//  CoordinatorTestRig.swift
//  Dictation module tests.
//

import Foundation
@testable import SuperYap

/// A fully-wired `DictationCoordinator` + its fakes, shared by the
/// coordinator suites so each test scripts only the behavior it asserts.
@MainActor
struct CoordinatorTestRig {

    /// Samples for a full second of audio — over the 0.5 s minimum.
    static let enoughSamples = [Float](repeating: 0.1, count: AudioConstants.sampleRate)

    let coordinator: DictationCoordinator
    let clock: TestClock
    let hotkey: FakeHotkey
    let capture: FakeAudioCapture
    let engine: FakeEngine
    let inserter: FakeTextInserter
    let permissions: FakePermissions
    let stats: FakeStats
    let sounds: FakeSoundPlayer
    let settings: FakeSettings
    let frontmost: FakeFrontmostApp
    let recordings: FakeRecordingStore

    /// Builds the rig with a granted mic, downloaded model, and a canned
    /// transcript — the happy path; tests flip what they need.
    /// `postRoll` defaults to zero so stop tests see `working` at once;
    /// the post-roll suite passes the production 250 ms.
    static func make(
        transcript: String = "hello world",
        postRoll: Duration = .zero
    ) -> CoordinatorTestRig {
        let clock = TestClock()
        let hotkey = FakeHotkey()
        let capture = FakeAudioCapture()
        let engine = FakeEngine()
        engine.defaultResult = .success(Transcript(text: transcript))
        let engines = FakeEngineSelector()
        engines.engineResult = engine
        let inserter = FakeTextInserter()
        let permissions = FakePermissions()
        permissions.microphone = .granted
        permissions.accessibility = .trusted
        let stats = FakeStats()
        let sounds = FakeSoundPlayer()
        let recordings = FakeRecordingStore()
        let settings = FakeSettings()
        let frontmost = FakeFrontmostApp()
        frontmost.result = FrontmostApp(
            bundleID: "com.apple.TextEdit", name: "TextEdit",
            processID: 4242
        )
        let coordinator = DictationCoordinator(
            hotkey: hotkey,
            capture: capture,
            engines: engines,
            inserter: inserter,
            permissions: permissions,
            stats: stats,
            frontmost: frontmost,
            sounds: sounds,
            recordings: recordings,
            settings: settings,
            clock: clock,
            timings: {
                var timings = DictationTimings()
                timings.postRoll = postRoll
                return timings
            }()
        )
        coordinator.start()
        return CoordinatorTestRig(
            coordinator: coordinator, clock: clock, hotkey: hotkey,
            capture: capture, engine: engine, inserter: inserter,
            permissions: permissions, stats: stats, sounds: sounds,
            settings: settings, frontmost: frontmost,
            recordings: recordings
        )
    }

    /// Delivers a hotkey press and lets the MainActor consumer run.
    func press() async {
        hotkey.emitPress()
        await Task.megaYield()
    }

    /// Starts a dictation and waits until its timed work is registered.
    func startDictation() async {
        await press()
        await clock.waitForSleepers()
        await Task.megaYield()
    }

    /// Yields until the coordinator reaches `expected` (bounded like
    /// `waitForSleepers`) — deterministic under parallel-suite load where a
    /// fixed `megaYield` can starve a just-resumed task of executor turns.
    /// Advances through the 250 ms post-roll in small steps until the
    /// take reaches `working` — the post-roll sleeper registers a few
    /// hops after the press, so one fixed advance can land too early.
    func passPostRoll() async {
        for _ in 0 ..< 100 where coordinator.state == .listening {
            clock.advance(by: .milliseconds(50))
            await Task.megaYield()
        }
    }

    func waitForState(_ expected: DictationState) async {
        for _ in 0 ..< 2000 where coordinator.state != expected {
            await Task.yield()
        }
    }

}
