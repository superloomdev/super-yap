//
//  PracticeViewModelTests.swift
//  Main window module tests.
//

@testable import SuperYap
import Testing

/// `PracticeViewModel` — the hint's real shortcut and the meter's
/// lifecycle (`docs/ui.md` "Practice").
@MainActor
struct PracticeViewModelTests {

    private let hotkey = FakeHotkey()
    private let capture = FakeAudioCapture()

    private func makeViewModel() -> PracticeViewModel {
        PracticeViewModel(capture: capture, hotkey: hotkey)
    }

    @Test("the hint interpolates the real shortcut")
    func hintUsesRealShortcut() {
        hotkey.shortcutDescription = "⌃R"
        #expect(makeViewModel().hint
            == "Press ⌃R, say something, press again, the text lands below.")
    }

    @Test("the meter starts on appear and stops on disappear")
    func meterLifecycle() {
        let viewModel = makeViewModel()
        viewModel.onAppear()
        #expect(capture.calls.contains(.start))
        viewModel.onDisappear()
        #expect(capture.calls.contains(.stop))
    }

    @Test("the editor text is a plain binding")
    func textBinding() {
        let viewModel = makeViewModel()
        viewModel.practiceText = "hello"
        #expect(viewModel.practiceText == "hello")
    }

    @Test("the Return marker clears after the clock's two-second delay")
    func returnMarkerClears() async {
        let clock = TestClock()
        let viewModel = PracticeViewModel(capture: capture, hotkey: hotkey, clock: clock)
        viewModel.noteReturn()
        let clear = Task { await viewModel.clearReturnAfterDelay() }
        await clock.waitForSleepers()
        clock.advance(by: .milliseconds(1999))
        #expect(viewModel.returnPressed == true)
        clock.advance(by: .milliseconds(1))
        await clear.value
        #expect(viewModel.returnPressed == false)
    }

    @Test("a Return in the box raises the marker flag")
    func returnMarker() {
        let viewModel = makeViewModel()
        #expect(viewModel.returnPressed == false)
        viewModel.noteReturn()
        #expect(viewModel.returnPressed)
        viewModel.returnPressed = false
        #expect(viewModel.returnPressed == false)
    }

}
