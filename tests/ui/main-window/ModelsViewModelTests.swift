//
//  ModelsViewModelTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `ModelsViewModel` behavior — the single catalog row, status→actions
/// mapping, verb routing, size formatting. Fakes only.
@MainActor
struct ModelsViewModelTests {

    private let store = FakeModelStore()

    private func makeViewModel() -> ModelsViewModel {
        ModelsViewModel(store: store)
    }

    // MARK: - Rows

    @Test("the tab lists exactly the Parakeet v3 row")
    func singleRow() {
        let viewModel = makeViewModel()
        #expect(viewModel.rows.map(\.id) == ["parakeet-v3"])
        #expect(viewModel.footer
            == "Runs on this Mac's Neural Engine. Nothing to configure.")
    }

    @Test("row falls back to the catalog default when no active selection")
    func activeFallback() {
        #expect(makeViewModel().rows.map(\.isActive) == [true])
    }

    @Test("row isActive follows the store selection")
    func activeFromStore() {
        store.activeModel = ModelCatalog.parakeetV3
        #expect(makeViewModel().rows.first?.isActive == true)
    }

    // MARK: - Status → actions

    @Test("not-downloaded rows offer Download")
    func notDownloadedActions() {
        let row = makeViewModel().rows[0]
        #expect(row.status == .notDownloaded)
        #expect(row.actions == [.download])
        #expect(row.statusText == "Not downloaded")
    }

    @Test("downloading rows offer Cancel and show progress")
    func downloadingActions() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloading(progress: 0.42)
        let row = makeViewModel().rows[0]
        #expect(row.actions == [.cancel])
        #expect(row.progress == 0.42)
        #expect(row.statusText == "Downloading Parakeet v3")
        #expect(row.subtitle == "Downloading Parakeet v3 · 42%")
        #expect(row.isBusy)
    }

    @Test("preparing rows offer Cancel and an indeterminate bar")
    func preparingActions() {
        store.statuses[ModelCatalog.parakeetV3.id] = .preparing
        let row = makeViewModel().rows[0]
        #expect(row.actions == [.cancel])
        #expect(row.progress == nil)
        #expect(row.isBusy)
        #expect(row.statusText == "Preparing Parakeet v3")
        #expect(row.subtitle == "Preparing Parakeet v3")
    }

    @Test("downloaded rows offer Re-download and Delete")
    func downloadedActions() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloaded
        let row = makeViewModel().rows[0]
        #expect(row.actions == [.redownload, .delete])
        #expect(row.statusText == "Ready")
        #expect(row.subtitle == "Ready")
    }

    @Test("a failed download offers a retry")
    func downloadFailedActions() {
        store.statuses[ModelCatalog.parakeetV3.id] = .downloadFailed
        let row = makeViewModel().rows[0]
        #expect(row.actions == [.retryDownload])
        #expect(row.statusText == "Download failed. Try again.")
        #expect(row.isBusy == false)
    }

    @Test("a failed preparation offers retry, re-download and delete")
    func preparationFailedActions() {
        store.statuses[ModelCatalog.parakeetV3.id] = .preparationFailed
        let row = makeViewModel().rows[0]
        #expect(row.actions == [.retryPreparation, .redownload, .delete])
        #expect(row.statusText == "Model couldn't prepare. Try again.")
        #expect(row.isBusy == false)
    }

    @Test("an uncancellable preparation shows no actions")
    func preparingWithoutCancel() {
        store.statuses[ModelCatalog.parakeetV3.id] = .preparing
        store.canCancelResults[ModelCatalog.parakeetV3.id] = false
        let row = makeViewModel().rows[0]
        #expect(row.actions == [])
        #expect(row.isBusy)
    }

    @Test("corrupted rows offer Repair and Delete")
    func corruptedActions() {
        store.statuses[ModelCatalog.parakeetV3.id] = .corrupted(reason: "bad checksum")
        let row = makeViewModel().rows[0]
        #expect(row.actions == [.repair, .delete])
        #expect(row.statusText == "Needs repair")
    }

    // MARK: - Verbs

    @Test("download routes to the store")
    func downloadVerb() async {
        await makeViewModel().download(ModelCatalog.parakeetV3).value
        #expect(store.calls == [.download("parakeet-v3")])
    }

    @Test("cancel routes to the store")
    func cancelVerb() {
        makeViewModel().cancelDownload(ModelCatalog.parakeetV3)
        #expect(store.calls == [.cancel("parakeet-v3")])
    }

    @Test("set active routes to the store")
    func setActiveVerb() {
        makeViewModel().setActive(ModelCatalog.parakeetV3)
        #expect(store.calls == [.setActive("parakeet-v3")])
    }

    @Test("repair routes to the store")
    func repairVerb() async {
        await makeViewModel().repair(ModelCatalog.parakeetV3).value
        #expect(store.calls == [.repair("parakeet-v3")])
    }

    @Test("delete routes to the store")
    func deleteVerb() {
        makeViewModel().delete(ModelCatalog.parakeetV3)
        #expect(store.calls == [.delete("parakeet-v3")])
    }

    @Test("retry download starts a fresh transfer on the store")
    func retryDownloadVerb() async {
        await makeViewModel().retryDownload(ModelCatalog.parakeetV3).value
        #expect(store.calls == [.download("parakeet-v3")])
    }

    @Test("retry preparation routes to the store")
    func retryPreparationVerb() {
        makeViewModel().retryPreparation(ModelCatalog.parakeetV3)
        #expect(store.calls == [.retryPreparation("parakeet-v3")])
    }

    @Test("re-download routes to the store")
    func redownloadVerb() async {
        await makeViewModel().redownload(ModelCatalog.parakeetV3).value
        #expect(store.calls == [.redownload("parakeet-v3")])
    }

    // MARK: - Formatting

    @Test("size text formats megabytes with one decimal")
    func sizeFormatting() {
        #expect(ModelCopy.sizeText(147_951_465) == "141.1 MB")
        #expect(ModelCopy.sizeText(487_601_967) == "465.0 MB")
        #expect(ModelCopy.sizeText(2048) == "2 KB")
        #expect(ModelCopy.sizeText(512) == "512 B")
    }

    @Test("engine-managed models show the catalog's approximate size")
    func parakeetSize() {
        #expect(makeViewModel().rows[0].sizeText == "About 480 MB")
        #expect(makeViewModel().rows[0].subtitle == "About 480 MB · Not downloaded")
    }

}
