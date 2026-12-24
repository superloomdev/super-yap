//
//  WindowTabTests.swift
//  Main window module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `WindowTab` — the tab bar's labels and symbols (`docs/ui.md` "The
/// window", decision 0008: waveform.circle / gearshape /
/// clock.arrow.circlepath, in that order).
struct WindowTabTests {

    @Test("tabs are Overview, Settings, History, Practice in order")
    func titlesInOrder() {
        #expect(WindowTab.allCases.map(\.title)
            == ["Overview", "Settings", "History", "Practice"])
    }

    @Test("tab symbols match the mockup")
    func symbolsMatchMockup() {
        #expect(WindowTab.allCases.map(\.systemImage)
            == ["waveform.circle", "gearshape", "clock.arrow.circlepath", "mic"])
    }

}
