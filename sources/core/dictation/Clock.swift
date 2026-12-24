//
//  Clock.swift
//  Dictation module: A source of time and suspension for production logic.
//

import Foundation

/// A source of time and suspension for production logic.
///
/// Time-aware modules take a `Clocking` instead of calling `Task.sleep` or
/// `ContinuousClock` directly, so fixed timings (indicator dwell, settle
/// delays, the safety stop) advance deterministically in tests via the
/// `TestClock` in `tests/support/`.
public protocol Clocking: Sendable {

    /// Suspends the caller for `duration` of this clock's time.
    /// Throws `CancellationError` when the task is cancelled.
    func sleep(for duration: Duration) async throws

    /// Time since an arbitrary epoch, for measuring elapsed intervals.
    /// The epoch is unspecified; only differences are meaningful.
    func now() -> Duration

}

/// Production clock backed by `ContinuousClock`.
public struct SystemClock: Clocking {

    /// Arbitrary epoch this instance measures `now()` from — only
    /// differences between `now()` values are meaningful.
    private let base = ContinuousClock().now

    /// Creates the wall-clock time source.
    public init() {}

    /// Suspends for real wall-clock `duration`.
    public func sleep(for duration: Duration) async throws {
        try await ContinuousClock().sleep(for: duration)
    }

    /// Continuous-clock time since this clock's `base`.
    public func now() -> Duration {
        base.duration(to: ContinuousClock().now)
    }

}
