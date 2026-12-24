//
//  DockLayoutTests.swift
//  Indicator tests: The single dock geometry + panel surface and controls.
//

import AppKit
@testable import SuperYap
import Testing
import XCTest

@Suite("Dock layout")
struct DockLayoutTests {

    @Test("the dock is 216×34 on axis 17") func dockSize() {
        #expect(DockLayout.size == NSSize(width: 216, height: 34))
        #expect(DockLayout.axisY == 17)
    }

    @Test("the band spans x 30 with 4 pt breathing room") func bandRect() {
        #expect(DockLayout.bandRect(dockWidth: 216, dockHeight: 34)
            == NSRect(x: 30, y: 4, width: 184, height: 26))
        #expect(DockLayout.bandRect(dockWidth: 216, dockHeight: 60)
            == NSRect(x: 30, y: 4, width: 184, height: 52))
        #expect(DockLayout.bandRadius == 13)
    }

    @Test("the icon tile is 26 pt at the left edge") func tile() {
        #expect(DockLayout.iconTileRect == NSRect(x: 0, y: 4, width: 26, height: 26))
        #expect(DockLayout.iconTileRadius == 9)
        #expect(DockLayout.iconRect == NSRect(x: 5, y: 9, width: 16, height: 16))
    }

    @Test("control slots tile right at a 24 pt pitch") func zones() {
        #expect(DockLayout.controlZone(index: 0)
            == NSRect(x: 30, y: 4, width: 26, height: 26))
        #expect(DockLayout.controlZone(index: 1)
            == NSRect(x: 56, y: 4, width: 24, height: 26))
        #expect(DockLayout.controlZone(index: 2)
            == NSRect(x: 80, y: 4, width: 24, height: 26))
    }

    @Test("the hover edge clears the last slot") func hoverEdge() {
        #expect(DockLayout.hoverLeftEdge(controlCount: 1) == 60)
        #expect(DockLayout.hoverLeftEdge(controlCount: 2) == 84)
    }

}

@MainActor
@Suite("Indicator panel surface and controls")
struct IndicatorPanelSurfaceTests {

    /// The three pieces a surface test drives — a tuple would trip
    /// `large_tuple`, so the rig gets a name.
    private struct PanelRig {

        let dictation: FakeDictation
        let viewModel: IndicatorViewModel
        let panel: IndicatorPanel

    }

    private func makePanel(
        state: DictationState,
        forceFallback: Bool = false,
        previewAsKeyWindow: Bool = false
    ) -> PanelRig {
        let dictation = FakeDictation()
        dictation.state = state
        let settings = FakeSettings()
        settings.indicatorPlacement = .bottom
        let viewModel = IndicatorViewModel(
            dictation: dictation,
            settings: settings,
            reduceMotion: FakeReduceMotion(shouldReduceMotion: false),
            announcer: FakeAnnouncer()
        )
        let panel = IndicatorPanel(
            viewModel: viewModel,
            onOpenSettings: {},
            forceFallbackMaterial: forceFallback,
            previewAsKeyWindow: previewAsKeyWindow
        )
        return PanelRig(dictation: dictation, viewModel: viewModel, panel: panel)
    }

    @Test("the band is untinted regular glass at radius 13")
    func glassBand() throws {
        guard #available(macOS 26, *) else {
            throw XCTSkip("NSGlassEffectView needs macOS 26")
        }
        let rig = makePanel(state: .listening)
        let glass = try #require(rig.panel.band as? NSGlassEffectView)
        #expect(glass.tintColor == nil)
        #expect(glass.cornerRadius == 13)
        #expect(glass.style == .regular)
    }

    @Test("forced fallback uses a frosted surface at radius 13")
    func frostedBand() {
        let rig = makePanel(state: .listening, forceFallback: true)
        let surface = rig.panel.band as? FrostedSurface
        #expect(surface?.cornerRadius == 13)
    }

    @Test("the band carries one control slot — the stop button")
    func controlSlots() {
        let rig = makePanel(state: .listening)
        #expect(rig.panel.bandControls.count == 1)
        #expect(rig.panel.bandControls[0] === rig.panel.stopButton)
    }

    @Test("listening lays out × in the tile and ■ in a circle slot")
    func controlFrames() {
        let rig = makePanel(state: .listening)
        rig.panel.applyState()
        #expect(rig.viewModel.height == 34)
        #expect(rig.panel.cancelButton.frame == DockLayout.iconTileRect)
        #expect(rig.panel.stopButton.frame == DockLayout.controlZone(index: 0))
        #expect(rig.panel.stopButton.highlight == .circle)
        #expect(rig.panel.cancelButton.highlight == .tile)
        #expect(rig.panel.stopButton.toolTip == "Stop")
    }

    @Test("the key-window preview switch flips canBecomeKey")
    func keyPreview() {
        let keyed = makePanel(
            state: .listening, previewAsKeyWindow: true
        )
        #expect(keyed.panel.canBecomeKey == true)
        let plain = makePanel(state: .listening)
        #expect(plain.panel.canBecomeKey == false)
    }

    @Test("a two-line error grows the dock to 60 pt")
    func tallError() {
        let rig = makePanel(
            state: .error(message: String(repeating: "long words ", count: 12))
        )
        #expect(rig.viewModel.height == 60)
    }

    @Test("the notice text lane is the band minus both insets")
    func noticeTextWidth() {
        #expect(NoticeLayout.textWidth(dockWidth: 280)
            == DockLayout.bandRect(dockWidth: 280, dockHeight: 34).width - 24)
    }

    @Test("a one-line notice keeps the dock at 34 pt")
    func shortNoticeHeight() {
        let rig = makePanel(
            state: .error(message: "No audio captured")
        )
        #expect(rig.viewModel.height == 34)
        #expect(NoticeLayout.height(for: "No audio captured", dockWidth: rig.viewModel.width) == 34)
    }

    @Test("a wrapped notice measures 60 pt before render")
    func tallNoticeHeight() {
        let message = "Paste target changed. Copy the text from History."
        let rig = makePanel(state: .error(message: message))
        #expect(rig.viewModel.height == 60)
        #expect(NoticeLayout.height(for: message, dockWidth: rig.viewModel.width) == 60)
    }

    @Test("the notice rides the tile on the band midline with the message centered")
    func noticeLayout() {
        let rig = makePanel(
            state: .error(message: "Paste target changed. Copy the text from History.")
        )
        rig.panel.applyState()
        let band = DockLayout.bandRect(dockWidth: rig.viewModel.width, dockHeight: rig.viewModel.height)
        // The 26×26 tile centers on the tall band's midline and the
        // cancel button covers it exactly — same hit rect, no drift.
        #expect(rig.panel.iconTile.frame.size == NSSize(width: 26, height: 26))
        #expect(abs(rig.panel.iconTile.frame.midY - band.midY) < 0.01)
        #expect(rig.panel.cancelButton.frame == rig.panel.iconTile.frame)
        #expect(rig.panel.cancelButton.toolTip == String(localized: "Dismiss notice"))
        // The message fills the inset band and centers on its midline.
        #expect(abs(rig.panel.messageLabel.frame.midY - band.midY) < 0.01)
        #expect(rig.panel.messageLabel.frame.minX == band.minX + NoticeLayout.horizontalInset)
        #expect(rig.panel.messageLabel.maximumNumberOfLines == 2)
        #expect(rig.panel.messageLabel.isEnabled == false)
        #expect(rig.panel.glyphView.isHidden)
        #expect(rig.panel.iconView.isHidden)
    }

    @Test("the notice tile × dismisses instead of cancelling")
    func noticeTileDismisses() {
        let rig = makePanel(
            state: .error(message: "No audio captured")
        )
        rig.panel.applyState()
        rig.panel.cancelButton.performClick(nil)
        #expect(rig.dictation.calls == [.dismiss])
    }

    @Test("leaving the notice restores the listening cancel affordance")
    func noticeBackToListening() {
        let rig = makePanel(
            state: .error(message: "No audio captured")
        )
        rig.panel.applyState()
        rig.dictation.state = .listening
        rig.panel.applyState()
        #expect(rig.viewModel.height == 34)
        #expect(rig.panel.cancelButton.toolTip == String(localized: "Cancel"))
        #expect(rig.panel.iconView.isHidden == false)
        #expect(rig.panel.messageLabel.isHidden)
        // The hover affordance re-enables the tile × as Cancel.
        rig.viewModel.hovered = true
        rig.panel.applyHover()
        rig.panel.cancelButton.performClick(nil)
        #expect(rig.dictation.calls.last == .requestCancel)
    }

    @Test("a short notice keeps the 34 pt band and tile at the dock axis")
    func shortNoticeLayout() {
        let rig = makePanel(
            state: .error(message: "No audio captured")
        )
        rig.panel.applyState()
        let band = DockLayout.bandRect(dockWidth: rig.viewModel.width, dockHeight: rig.viewModel.height)
        #expect(rig.panel.iconTile.frame == DockLayout.iconTileRect)
        #expect(rig.panel.cancelButton.frame == DockLayout.iconTileRect)
        #expect(abs(band.midY - DockLayout.axisY) < 0.01)
        #expect(rig.panel.messageLabel.maximumNumberOfLines == 1)
    }

}
