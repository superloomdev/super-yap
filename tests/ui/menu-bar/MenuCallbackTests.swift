//
//  MenuCallbackTests.swift
//  Menu bar tests: the synchronous AppKit callback bridge.
//

import Foundation
@testable import SuperYap
import Testing

/// `runMenuCallback` — same-thread entry only, no suspension, no
/// off-main fallthrough into main-actor UI.
struct MenuCallbackTests {

    @Test("an AppKit menu callback finishes synchronously on the main thread")
    @MainActor
    func runsSynchronously() {
        var ran = false
        runMenuCallback {
            #expect(Thread.isMainThread)
            ran = true
        }
        #expect(ran)
    }

    @Test("a menu callback from a worker does not enter main-actor UI")
    func ignoresWorkerThread() async {
        await Task.detached {
            #expect(pthread_main_np() == 0)
            runMenuCallback { Issue.record("an off-main callback entered UI") }
        }.value
    }

}
