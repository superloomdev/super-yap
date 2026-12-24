//
//  TestClock.swift
//  Test support: A manually-advanced `Clocking` for deterministic timing tests.
//

import Foundation
@testable import SuperYap

/// A manually-advanced `Clocking` for deterministic timing tests.
///
/// `sleep(for:)` suspends until `advance(by:)`/`advance(to:)` pushes the
/// clock's `now()` past the sleeper's deadline — no wall-clock waiting, so
/// tests of the indicator's 800 ms start, 2.4 s pasted dwell, and the
/// 60-minute safety stop run instantly.
final class TestClock: Clocking, @unchecked Sendable {

    /// A pending sleep: its deadline and the continuation to resume once.
    private final class Sleeper {

        let deadline: Duration
        var continuation: CheckedContinuation<Void, Error>?

        init(deadline: Duration, continuation: CheckedContinuation<Void, Error>) {
            self.deadline = deadline
            self.continuation = continuation
        }

        /// Resumes the continuation exactly once and returns whether it did.
        func resume(throwing error: (any Error)? = nil) -> Bool {
            guard let continuation else { return false }
            self.continuation = nil
            if let error {
                continuation.resume(throwing: error)
            } else {
                continuation.resume()
            }
            return true
        }

    }

    private let lock = NSLock()
    private var _now: Duration = .zero
    private var sleepers: [UUID: Sleeper] = [:]

    /// Current manual time; starts at zero and only moves via `advance`.
    func now() -> Duration {
        lock.withLock { _now }
    }

    /// Suspends until the clock reaches `now() + duration`.
    /// Resumes immediately when the deadline is already past, and with
    /// `CancellationError` on cancellation — both orderings of "cancel
    /// before/after registration" are covered so no sleeper is orphaned.
    func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                enum Outcome {

                    case resumeNow, resumeCancelled, pending

                }
                let outcome: Outcome = lock.withLock {
                    let deadline = _now + duration
                    if Task.isCancelled {
                        return .resumeCancelled
                    }
                    if deadline <= _now {
                        return .resumeNow
                    }
                    sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return .pending
                }
                switch outcome {
                case .resumeNow: continuation.resume()
                case .resumeCancelled: continuation.resume(throwing: CancellationError())
                case .pending: break
                }
            }
            // A real sleep always suspends at least once; the resume-now
            // path must too, or a polling loop (the indicator's hover-pause
            // countdown) spins synchronously without ever yielding the actor.
            await Task.yield()
        } onCancel: {
            lock.withLock {
                _ = sleepers.removeValue(forKey: id)?.resume(throwing: CancellationError())
            }
        }
    }

    /// Number of tasks currently suspended in `sleep(for:)`. Pollable —
    /// lets a test wait until a spawned task has actually registered its
    /// sleeper before calling `advance`, so the advance can never land
    /// before the deadline is computed (a `megaYield` is only a guess
    /// here and flakes under parallel load).
    var pendingSleeperCount: Int {
        lock.withLock { sleepers.count }
    }

    /// Yields until at least `count` sleepers are registered (bounded at
    /// ~2 000 cooperative yields so a task that never sleeps fails the
    /// test quickly instead of hanging the suite).
    func waitForSleepers(_ count: Int = 1) async {
        for _ in 0 ..< 2000 where pendingSleeperCount < count {
            await Task.yield()
        }
    }

    /// Moves `now()` forward and resumes every sleeper whose deadline passed.
    func advance(by duration: Duration) {
        let ready: [Sleeper] = lock.withLock {
            _now += duration
            return sleepers
                .filter { $0.value.deadline <= _now }
                .map(\.key)
                .compactMap { sleepers.removeValue(forKey: $0) }
        }
        for sleeper in ready {
            _ = sleeper.resume()
        }
    }

    /// Moves `now()` forward to `time` (no-op when already past it).
    func advance(to time: Duration) {
        let delta = lock.withLock { time - _now }
        if delta > .zero {
            advance(by: delta)
        }
    }

}

extension Task where Success == Never, Failure == Never {

    /// Yields the cooperative scheduler repeatedly so a just-spawned task
    /// gets to run before the next assertion — the deterministic substitute
    /// for a real-time sleep in clock tests.
    static func megaYield() async {
        for _ in 0 ..< 20 {
            await Task.yield()
        }
    }

}
