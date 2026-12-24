//
//  MenuBarAssetsTests.swift
//  Menu bar module tests.
//

import AppKit
@testable import SuperYap
import Testing

/// `MenuBarAssets` — the catalog imageset names for the non-recording
/// states — plus `StatusMark`'s drawn listening frames
/// (`docs/ui.md` "Menu bar item").
@MainActor
struct MenuBarAssetsTests {

    @Test("states name their imagesets")
    func imageNames() {
        #expect(MenuBarAssets.imageName(for: .idle) == "menubar-idle")
        #expect(MenuBarAssets.imageName(for: .transcribing) == "menubar-transcribing")
        #expect(MenuBarAssets.imageName(for: .attention) == "menubar-attention")
    }

    @Test("every state renders as a template image")
    func template() {
        #expect(MenuBarAssets.isTemplate(for: .idle))
        #expect(MenuBarAssets.isTemplate(for: .transcribing))
        #expect(MenuBarAssets.isTemplate(for: .attention))
        #expect(MenuBarAssets.isTemplate(for: .recording))
    }

    @Test("the listening dance caches 18 template frames at a stable 18×16")
    func listeningFrames() {
        let mark = StatusMark()
        #expect(mark.recordingFrames.count == 18)
        for frame in mark.recordingFrames {
            #expect(frame.isTemplate)
            #expect(frame.size == NSSize(width: 18, height: 16))
        }
    }

    @Test("Reduce Motion pins the resting frame for every tick")
    func reducedMotionPinsRestingFrame() {
        let reduceMotion = FakeReduceMotion()
        reduceMotion.shouldReduceMotion = true
        let mark = StatusMark(reduceMotion: reduceMotion)
        let resting = mark.recordingImage(frame: 0)
        for tick in [1, 5, 17] {
            #expect(mark.recordingImage(frame: tick) === resting)
        }
    }

    @Test("a moving dance returns frame-cycle images, not the resting mark")
    func danceCyclesFrames() {
        let mark = StatusMark()
        #expect(mark.recordingImage(frame: 1) !== mark.recordingImage(frame: 0))
        #expect(mark.recordingImage(frame: 18) === mark.recordingImage(frame: 0))
    }

}
