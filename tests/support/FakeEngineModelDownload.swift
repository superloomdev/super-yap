//
//  FakeEngineModelDownload.swift
//  Test support: Recorded-call `EngineModelDownloading` (the Parakeet seam): emits.
//

import Foundation
@testable import SuperYap

/// Recorded-call `EngineModelDownloading` (the Parakeet seam): emits
/// `progressSteps`, optionally suspends on a gate, then creates
/// `installDirectory` (mirroring how the real engine writes into
/// `ModelStore.fileURL(for:)`'s `parakeet/` directory).
final class FakeEngineModelDownload: EngineModelDownloading, @unchecked Sendable {

    /// Every call, in order.
    enum Call: Equatable {

        case download
        case isInstalled

    }

    private let lock = NSLock()
    private var _calls: [Call] = []
    /// Every call, in order.
    var calls: [Call] {
        lock.withLock { _calls }
    }

    /// Directory the fake populates on success — tests pass the store's
    /// parakeet location so `verify`/`status` see a real install.
    var installDirectory: URL?

    /// Events emitted (in order) before the gate/return.
    var progressSteps: [ModelDownloadEvent] = [.transferring(fraction: 1)]

    /// When set, `download` throws this after emitting progress.
    var error: (any Error)?

    /// When true, `download` writes `installDirectory` *before*
    /// throwing `error` — a failed attempt whose files stayed behind.
    var installsBeforeError = false

    /// Thrown instead of `CancellationError` when the task is cancelled
    /// at a gate — an SDK that reports its own cancellation error.
    var cancelError: (any Error)?

    /// When true, `download` suspends after emitting progress until
    /// `finishDownload()` or task cancellation.
    var waitForRelease = false

    /// When set, `download` emits only this many events, suspends on
    /// the same gate, then emits the rest on release — deterministic
    /// mid-flight assertions.
    var gateAfterSteps: Int?

    /// The `progress` callback of every `download` call, in order —
    /// lets a test emit a stale event after the operation ended.
    private(set) var capturedCallbacks: [
        @Sendable (ModelDownloadEvent) -> Void
    ] = []

    private var gate: CheckedContinuation<Void, any Error>?
    /// Set when `finishDownload()` ran before the gate was installed.
    private var releasedEarly = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var hasStarted = false

    /// Creates the fake; `installDirectory` mimics the real wiring where
    /// the engine downloader is constructed with the store's
    /// `fileURL(for:)` output.
    init(installDirectory: URL? = nil) {
        self.installDirectory = installDirectory
    }

    func download(progress: @escaping @Sendable (ModelDownloadEvent) -> Void) async throws {
        let (steps, failure, gated, directory, waiters, gatePoint)
            = lock.withLock {
                _calls.append(.download)
                capturedCallbacks.append(progress)
                hasStarted = true
                let waiters = startWaiters
                startWaiters.removeAll()
                return (
                    progressSteps, error, waitForRelease,
                    installDirectory, waiters, gateAfterSteps
                )
            }
        for waiter in waiters {
            waiter.resume()
        }
        for step in steps.prefix(gatePoint ?? steps.count) {
            try Task.checkCancellation()
            progress(step)
        }
        if gatePoint != nil {
            try await suspendUntilReleased()
        }
        let rest = steps.suffix(from: min(gatePoint ?? steps.count, steps.count))
        for step in rest {
            try Task.checkCancellation()
            progress(step)
        }
        if let failure, installsBeforeError == false {
            throw failure
        }
        if gated {
            try await suspendUntilReleased()
        }
        if let directory {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try Data("parakeet-bundle".utf8).write(
                to: directory.appendingPathComponent("bundle.marker")
            )
        }
        if let failure {
            throw failure
        }
    }

    /// Suspends on the shared gate until `finishDownload()` or task
    /// cancellation — used at both the mid-stream and the end point.
    private func suspendUntilReleased() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                // The task can be cancelled between `waitUntilStarted`
                // resuming the test and this gate being installed —
                // `onCancel` then finds no gate, so check here too or
                // the download would never resume.
                // Same window for `finishDownload()`: a release that
                // landed before the gate existed is honored here.
                let verdict = lock.withLock { () -> Bool? in
                    if Task.isCancelled {
                        return false
                    }
                    if releasedEarly {
                        releasedEarly = false
                        return true
                    }
                    gate = continuation
                    return nil
                }
                switch verdict {
                case true?: continuation.resume()
                case false?: continuation.resume(
                        throwing: self.cancelError ?? CancellationError()
                    )
                case nil: break
                }
            }
        } onCancel: { [self] in
            lock.withLock {
                gate?.resume(throwing: cancelError ?? CancellationError())
                gate = nil
            }
        }
    }

    /// Value `isInstalled()` returns — `true` by default so existing
    /// downloads verify as complete; set `false` to emulate a partial.
    var installedResult = true

    /// Records the completeness check and returns `installedResult`.
    func isInstalled() -> Bool {
        lock.withLock { _calls.append(.isInstalled) }
        return installedResult
    }

    /// Suspends until `download` has been entered and has emitted its
    /// progress — deterministic mid-flight assertions, no sleeps.
    func waitUntilStarted() async {
        await withCheckedContinuation { continuation in
            var resumeNow = false
            lock.withLock {
                if hasStarted {
                    resumeNow = true
                } else {
                    startWaiters.append(continuation)
                }
            }
            if resumeNow {
                continuation.resume()
            }
        }
    }

    /// Releases a suspended `download` so it installs and returns.
    func finishDownload() {
        lock.withLock {
            if let gate {
                gate.resume()
            } else {
                releasedEarly = true
            }
            gate = nil
        }
    }

}
