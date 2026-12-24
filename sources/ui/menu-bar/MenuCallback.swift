//
//  MenuCallback.swift
//  Menu bar module: bridges synchronous AppKit callbacks to main-actor UI.
//

import Foundation
import os

/// Runs an AppKit menu callback synchronously on the UI thread.
/// The thread check avoids the Swift executor query that can fault during menu tracking.
nonisolated func runMenuCallback(_ action: @MainActor () -> Void) {
    guard Thread.isMainThread else {
        menuCallbackLogger.error("AppKit menu callback arrived off the main thread")
        return
    }
    // AppKit calls these selectors on the main thread. Keep the cast local
    // to this boundary so the rest of the controller stays actor-isolated.
    withoutActuallyEscaping(action) { body in
        let call = unsafeBitCast(body, to: (() -> Void).self)
        call()
    }
}

private let menuCallbackLogger = Logger(subsystem: "co.superloom.superyap", category: "menu-bar")
