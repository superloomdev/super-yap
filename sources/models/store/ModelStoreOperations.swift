//
//  ModelStoreOperations.swift
//  Store module: installs + runtime preparation — the operation-id machinery.
//

import Foundation

/// Install + runtime-preparation machinery for `ModelStore`
/// (`docs/models.md`). Kept in an extension so `ModelStoreService`
/// stays scannable: status/scan/manifest live there; every line below
/// is lifecycle plumbing for `download`, `cancel`, and the engine
/// warm-up hooks.
extension ModelStore {

    // MARK: - Download

    /// Downloads and installs `model`; a second call while a download
    /// is in flight awaits the same task. A call that finds the
    /// previous attempt mid-cancellation waits for its cleanup, then
    /// re-enters — the retry never overlaps a dying transfer.
    /// All catalog models are engine-managed and route through the
    /// injected `engineDownloader`.
    public func download(_ model: ModelDescriptor) async throws {
        if let existing = operations[model.id] {
            if cancelledOperations.contains(existing.id) {
                await waitForOperationEnd(existing.id)
                try Task.checkCancellation()
                return try await download(model)
            }
            return try await existing.task.value
        }
        // An install never overlaps its own local prepare — the UI
        // offers no download then, so callers race anyway.
        guard prepareTasks[model.id] == nil else {
            throw ModelStoreError.operationInProgress
        }
        // A direct download on a verified install is a no-op: ready
        // stays ready, and a failed-but-complete install re-runs only
        // the local prepare — never a redundant transfer.
        if status(of: model) == .downloaded {
            return
        }
        if scanStatus(of: model, checkChecksum: false) == .downloaded {
            if prepareHook != nil {
                startPreparation(model)
            } else {
                statuses[model.id] = .downloaded
            }
            return
        }
        let operationID = UUID()
        let pair = AsyncStream<ModelDownloadEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        relays[model.id] = startRelay(
            model: model, operationID: operationID, stream: pair.stream
        )
        // Cancellation is classified inside the task so dedup callers
        // awaiting `task.value` get the same `CancellationError` —
        // upstream URL cancellation need not be a `CancellationError`.
        let task = Task { @MainActor in
            // Terminal state publishes inside the task — the
            // ready/prepare handoff and operation teardown both land
            // before any awaiting caller resumes, so dedup callers and
            // the originator all see the same terminal result.
            defer { self.endOperation(model: model, operationID: operationID) }
            do {
                try await self.performDownload(
                    model, operationID: operationID,
                    yield: pair.continuation
                )
            } catch {
                if self.cancelledOperations.contains(operationID) || error is CancellationError {
                    // Terminal cleanup first — a waiting retry is only
                    // released after the partial is reaped.
                    await self.finishCancelledDownload(
                        model: model, operationID: operationID
                    )
                    throw CancellationError()
                }
                if (error as? ModelStoreError) != .verificationFailed {
                    // `performDownload` already published `.corrupted`
                    // for verification failures.
                    self.statuses[model.id] = .downloadFailed
                }
                throw error
            }
            if self.prepareHook != nil {
                self.startPreparation(model)
            } else {
                // No preparation hook (store unit fixtures): the
                // install already verified, so publish ready directly.
                self.statuses[model.id] = .downloaded
            }
        }
        operations[model.id] = InstallOperation(id: operationID, task: task)
        statuses[model.id] = .downloading(progress: nil)
        try await task.value
    }

    /// Suspends until the operation with `id` has fully ended —
    /// serializes a retry behind a cancelled attempt's cleanup.
    func waitForOperationEnd(_ id: UUID) async {
        await withCheckedContinuation { continuation in
            operationEndWaiters[id, default: []].append(continuation)
        }
    }

    /// Drops the finished operation's tracking and wakes deduped
    /// `download` callers. Only the operation's own id may end it.
    func endOperation(model: ModelDescriptor, operationID: UUID) {
        guard operations[model.id]?.id == operationID else { return }
        operations[model.id] = nil
        cancelledOperations.remove(operationID)
        relays[model.id]?.cancel()
        relays[model.id] = nil
        highWater[model.id] = nil
        let waiters = operationEndWaiters[operationID] ?? []
        operationEndWaiters[operationID] = nil
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// Cancels the in-flight install for `model` — marks the operation
    /// cancelled and cancels the store's task; the downloader honors
    /// `Task` cancellation (`EngineModelDownloading`). The partial is
    /// reaped only after the operation ends, so a retry can never race
    /// the file write. No-op when nothing is in flight.
    public func cancel(_ model: ModelDescriptor) {
        guard let operation = operations[model.id] else { return }
        cancelledOperations.insert(operation.id)
        operation.task.cancel()
    }

    /// The cancelled operation's terminal cleanup: reaps the
    /// attempt's files, then republishes the scanned state so a
    /// waiting retry can start (flows.md "Model · Cancel").
    func finishCancelledDownload(
        model: ModelDescriptor, operationID: UUID
    ) async {
        // Only this operation may clean up. Cancel guarantees no new
        // install: downloads no-op on verified installs, so this
        // attempt began from missing/partial — its files are reaped
        // even if they finished writing during the cancellation.
        guard operations[model.id]?.id == operationID else { return }
        do {
            try removeArtifact(model)
        } catch {
            logger.error("partial-install cleanup failed: \(error, privacy: .private)")
        }
        statuses[model.id] = scanStatus(of: model, checkChecksum: false)
    }

    /// Runs one install to completion on the main actor; the awaited
    /// downloader itself runs off-actor. The event stream is finished
    /// on every exit so the relay never outlives the operation.
    func performDownload(
        _ model: ModelDescriptor,
        operationID: UUID,
        yield: AsyncStream<ModelDownloadEvent>.Continuation
    ) async throws {
        defer {
            yield.finish()
        }
        guard let engineDownloader else {
            throw ModelStoreError.engineDownloaderUnavailable(modelID: model.id)
        }
        try await engineDownloader.download { event in
            // `yield` is thread-safe — the callback may run on any
            // queue; the relay publishes on the main actor.
            yield.yield(event)
        }
        try Task.checkCancellation()
        // Only the current operation may finish the install — a
        // superseded attempt never writes the manifest.
        guard operations[model.id]?.id == operationID,
              !cancelledOperations.contains(operationID)
        else { throw CancellationError() }
        // Verify the actual files BEFORE writing the manifest or any
        // ready state — a partial or empty directory is never a
        // silent success.
        let verified = verify(model)
        guard verified == .downloaded else {
            statuses[model.id] = verified == .notDownloaded
                ? .corrupted(reason: "model files are incomplete")
                : verified
            throw ModelStoreError.verificationFailed
        }
        manifest[model.id] = ModelManifestEntry(
            version: model.version,
            sha256: model.sha256,
            fileName: "parakeet"
        )
        saveManifest()
    }

    /// The per-install event drain: forwards each
    /// `ModelDownloadEvent` to `publish` on the main actor while the
    /// operation it belongs to is still current.
    func startRelay(
        model: ModelDescriptor,
        operationID: UUID,
        stream: AsyncStream<ModelDownloadEvent>
    ) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            for await event in stream {
                guard let self, Task.isCancelled == false,
                      operations[model.id]?.id == operationID,
                      !cancelledOperations.contains(operationID)
                else { return }
                publish(event, for: model)
            }
        }
    }

    /// One observed event → the observable status. Ordered within an
    /// operation: determinate fractions only rise (monotonic high
    /// water, capped at .99 by the downloader), a `nil` fraction keeps
    /// the last measured value, and `.finishing` never regresses back
    /// to a transfer on cache chatter.
    func publish(_ event: ModelDownloadEvent, for model: ModelDescriptor) {
        switch statuses[model.id] {
        case .downloading, .updating, .preparing, nil:
            break
        case .notDownloaded, .downloaded, .downloadFailed,
             .preparationFailed, .corrupted:
            // A terminal state won already (e.g. the verify-failed
            // `.corrupted` while a buffered event still drains).
            return
        }
        switch event {
        case let .transferring(fraction):
            if statuses[model.id] == .preparing {
                return
            }
            guard let fraction, fraction.isFinite, fraction > 0 else {
                statuses[model.id] = .downloading(progress: highWater[model.id])
                return
            }
            let water = max(highWater[model.id] ?? 0, fraction)
            highWater[model.id] = water
            statuses[model.id] = .downloading(progress: water)
        case .finishing:
            statuses[model.id] = .preparing
        }
    }

    /// Only an in-flight install is user-cancellable — the local
    /// engine warm-up after it is short and gets no Cancel.
    public func canCancelDownload(_ model: ModelDescriptor) -> Bool {
        guard let operation = operations[model.id],
              !cancelledOperations.contains(operation.id)
        else { return false }
        return true
    }

    // MARK: - Runtime preparation

    /// Wires the engine's load/invalidate seams — called once by the
    /// composition root before the window exists. A launch-verified
    /// install publishes `.preparing` synchronously and warms
    /// immediately, so the first take never pays the model-load cost.
    public func configurePreparation(
        prepare: @escaping @MainActor (ModelDescriptor) async throws -> Void,
        invalidate: @escaping @MainActor (ModelDescriptor) -> Void
    ) {
        prepareHook = prepare
        invalidateHook = invalidate
        for model in ModelCatalog.all where statuses[model.id] == .downloaded {
            startPreparation(model)
        }
    }

    /// Retries the local prepare of an installed model — no network.
    /// Re-verifies first: a `.preparationFailed` whose files went
    /// missing drops to the scanned state instead of warming nothing.
    public func retryPreparation(_ model: ModelDescriptor) {
        guard status(of: model) == .preparationFailed else { return }
        guard scanStatus(of: model, checkChecksum: false) == .downloaded else {
            statuses[model.id] = scanStatus(of: model, checkChecksum: false)
            return
        }
        startPreparation(model)
    }

    /// One tracked runtime job per model: `.preparing` → `.downloaded`
    /// on success, `.preparationFailed` on error. A completion only
    /// counts when its job id is still current — a delete or replace
    /// during the await can never mark the replacement ready.
    func startPreparation(_ model: ModelDescriptor) {
        guard let prepareHook else { return }
        let job = UUID()
        prepareJobs[model.id] = job
        statuses[model.id] = .preparing
        prepareTasks[model.id] = Task { @MainActor [weak self] in
            defer { self?.prepareTasks[model.id] = nil }
            do {
                try await prepareHook(model)
                guard let self, prepareJobs[model.id] == job else { return }
                // Recheck after the await — a delete/replace during
                // prepare must not read as ready, and the just-warmed
                // engine is untrusted on a failed verify.
                let disk = scanStatus(of: model, checkChecksum: false)
                if disk == .downloaded {
                    statuses[model.id] = .downloaded
                } else {
                    invalidateHook?(model)
                    statuses[model.id] = disk
                }
            } catch {
                guard let self, prepareJobs[model.id] == job else { return }
                statuses[model.id] = .preparationFailed
            }
        }
    }

}
