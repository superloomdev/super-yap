//
//  TextInserterTests.swift
//  Text inserter module tests.
//

import AppKit
import Foundation
@testable import SuperYap
import Testing

/// `TextInserter` over `FakePasteboard`/`FakeKeyPoster`/`FakePermissions`/
/// `FakeSettings`/`TestClock` — the M2 gate behaviors: snapshot → write →
/// ⌘V → settle → restore order, leave-on skips restore, no-AX copies only,
/// and a throwing post still restores the snapshot.
@MainActor
struct TextInserterTests {

    /// The inserter plus every fake it observes.
    private struct Fixture {

        let inserter: TextInserter
        let pasteboard: FakePasteboard
        let poster: FakeKeyPoster
        let settings: FakeSettings
        let permissions: FakePermissions
        let clock: TestClock
        let log: CallLog
        let frontmost: FakeFrontmostApp

    }

    /// Builds the inserter plus every fake, sharing one `CallLog` between
    /// pasteboard and poster so the cross-module call order is assertable.
    private func makeFixture(
        trusted: Bool = true,
        frontmost: FrontmostApp? = nil
    ) -> Fixture {
        let settings = FakeSettings()
        let permissions = FakePermissions()
        permissions.accessibility = trusted ? .trusted : .notTrusted
        let pasteboard = FakePasteboard()
        let poster = FakeKeyPoster()
        let clock = TestClock()
        let log = CallLog()
        pasteboard.log = log
        poster.log = log
        let fakeFrontmost = FakeFrontmostApp()
        fakeFrontmost.result = frontmost
        let inserter = TextInserter(
            settings: settings,
            permissions: permissions,
            pasteboard: pasteboard,
            poster: poster,
            clock: clock,
            frontmost: fakeFrontmost
        )
        return Fixture(
            inserter: inserter,
            pasteboard: pasteboard,
            poster: poster,
            settings: settings,
            permissions: permissions,
            clock: clock,
            log: log,
            frontmost: fakeFrontmost
        )
    }

    @Test("insert re-checks permissions before anything else")
    func rechecksPermissions() async {
        let fixture = makeFixture(trusted: false)
        _ = await fixture.inserter.insert(text: "hi")
        #expect(fixture.permissions.calls == [.recheck])
    }

    @Test("missing Accessibility writes the transcript and reports copiedOnly")
    func noAccessibilityCopiesOnly() async {
        let fixture = makeFixture(trusted: false)
        let result = await fixture.inserter.insert(text: "hello world")
        #expect(result == .copiedOnly)
        #expect(fixture.pasteboard.calls == [.write("hello world")])
        #expect(fixture.pasteboard.writtenText == "hello world")
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("trusted insertion snapshots, writes, posts, settles, then restores")
    func pasteFlowOrder() async {
        let fixture = makeFixture()
        let original = PasteboardSnapshot(items: [["public.utf8-plain-text": Data("original".utf8)]])
        fixture.pasteboard.items = original.items
        let insertion = Task { @MainActor in await fixture.inserter.insert(text: "spoken words") }
        await fixture.clock.waitForSleepers()
        fixture.clock.advance(by: .milliseconds(500))
        let result = await insertion.value
        #expect(result == .pasted)
        #expect(fixture.log.entries == ["snapshot", "write", "post", "restore"])
        #expect(fixture.pasteboard.items == original.items)
        #expect(fixture.poster.postCount == 1)
    }

    @Test("the restore waits for the settle delay on the injected clock")
    func restoreWaitsForSettle() async {
        let fixture = makeFixture()
        let insertion = Task { @MainActor in await fixture.inserter.insert(text: "x") }
        await fixture.clock.waitForSleepers()
        #expect(fixture.pasteboard.calls == [.snapshot, .write("x")])
        fixture.clock.advance(by: .milliseconds(499))
        await Task.megaYield()
        #expect(fixture.pasteboard.calls == [.snapshot, .write("x")])
        fixture.clock.advance(by: .milliseconds(1))
        _ = await insertion.value
        #expect(fixture.pasteboard.calls.last == .restore(PasteboardSnapshot()))
    }

    @Test("leave-transcript-on-clipboard skips the restore")
    func leaveOnSkipsRestore() async {
        let fixture = makeFixture()
        fixture.settings.leaveTranscriptOnClipboard = true
        let insertion = Task { @MainActor in await fixture.inserter.insert(text: "kept") }
        await fixture.clock.waitForSleepers()
        fixture.clock.advance(by: .milliseconds(500))
        let result = await insertion.value
        #expect(result == .pasted)
        #expect(fixture.pasteboard.calls == [.snapshot, .write("kept")])
        #expect(fixture.pasteboard.writtenText == "kept")
        #expect(fixture.poster.postCount == 1)
    }

    @Test("a throwing post restores the snapshot and reports failed")
    func failingPostRestores() async {
        let fixture = makeFixture()
        fixture.pasteboard.items = [["public.utf8-plain-text": Data("original".utf8)]]
        fixture.poster.errors = [TextInserterError.eventCreationFailed]
        let result = await fixture.inserter.insert(text: "words")
        #expect(result == .failed(.eventCreationFailed))
        #expect(fixture.log.entries == ["snapshot", "write", "post", "restore"])
        #expect(fixture.pasteboard.items == [["public.utf8-plain-text": Data("original".utf8)]])
        #expect(fixture.pasteboard.writtenText == nil)
    }

    // MARK: - Paste destination

    /// The take's stop-time app — bundle + PID pair.
    private func textEdit(pid: Int32? = 4242) -> FrontmostApp {
        FrontmostApp(
            bundleID: "com.apple.TextEdit", name: "TextEdit",
            processID: pid
        )
    }

    @Test("a captured destination that still matches pastes")
    func capturedSameAppPastes() async {
        let fixture = makeFixture(frontmost: textEdit())
        let insertion = Task { @MainActor in
            await fixture.inserter.insert(
                text: "hi",
                destination: .captured(textEdit())
            )
        }
        await fixture.clock.waitForSleepers()
        fixture.clock.advance(by: .milliseconds(500))
        let result = await insertion.value
        #expect(result == .pasted)
    }

    @Test("a different frontmost app refuses the paste before any clipboard write")
    func capturedWrongAppRefuses() async {
        let fixture = makeFixture(frontmost: FrontmostApp(
            bundleID: "com.apple.Safari", name: "Safari", processID: 99
        ))
        let result = await fixture.inserter.insert(
            text: "hi",
            destination: .captured(textEdit())
        )
        #expect(result == .failed(.targetChanged))
        #expect(fixture.pasteboard.calls.isEmpty)
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("same bundle, different process refuses — a relaunch is not the target")
    func capturedRelaunchedAppRefuses() async {
        let fixture = makeFixture(frontmost: textEdit(pid: 7777))
        let result = await fixture.inserter.insert(
            text: "hi",
            destination: .captured(textEdit(pid: 4242))
        )
        #expect(result == .failed(.targetChanged))
        #expect(fixture.pasteboard.calls.isEmpty)
    }

    @Test("an unverifiable destination refuses the paste")
    func capturedNilRefuses() async {
        let fixture = makeFixture(frontmost: textEdit())
        let result = await fixture.inserter.insert(
            text: "hi", destination: .captured(nil)
        )
        #expect(result == .failed(.targetChanged))
        #expect(fixture.pasteboard.calls.isEmpty)
    }

    @Test("a destination without a process id refuses — identity is unverifiable")
    func capturedNoPidRefuses() async {
        let fixture = makeFixture(frontmost: textEdit())
        let result = await fixture.inserter.insert(
            text: "hi",
            destination: .captured(textEdit(pid: nil))
        )
        #expect(result == .failed(.targetChanged))
    }

    @Test("a clipboard write while reading the snapshot is not overwritten")
    func foreignWriteDuringSnapshotRefusesPaste() async {
        let fixture = makeFixture()
        fixture.pasteboard.onSnapshot = { [pasteboard = fixture.pasteboard] in
            pasteboard.write(text: "new copy")
        }
        defer { fixture.pasteboard.onSnapshot = nil }
        let result = await fixture.inserter.insert(text: "dictation")
        #expect(result == .failed(.clipboardChanged))
        #expect(fixture.pasteboard.calls == [.snapshot, .write("new copy")])
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("a clipboard write before the shortcut is not pasted or restored over")
    func foreignWriteBeforePostingRefusesPaste() async {
        let fixture = makeFixture(frontmost: textEdit())
        fixture.frontmost.onSnapshot = { [frontmost = fixture.frontmost, pasteboard = fixture.pasteboard] in
            if frontmost.callCount == 2 {
                pasteboard.write(text: "new copy")
            }
        }
        defer { fixture.frontmost.onSnapshot = nil }
        let result = await fixture.inserter.insert(
            text: "dictation", destination: .captured(textEdit())
        )
        #expect(result == .failed(.clipboardChanged))
        #expect(fixture.pasteboard.calls == [.snapshot, .write("dictation"), .write("new copy")])
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("a paste blocked by secure input can be followed by a normal paste after it clears")
    func pasteResumesAfterSecureInputClears() async {
        let fixture = makeFixture()
        fixture.poster.secureEventInputEnabled = true
        let blocked = await fixture.inserter.insert(text: "first take")
        #expect(blocked == .secureInput)
        #expect(fixture.pasteboard.writtenText == "first take")
        #expect(fixture.poster.calls.isEmpty)

        fixture.poster.secureEventInputEnabled = false
        let next = Task { @MainActor in
            await fixture.inserter.insert(text: "next take")
        }
        await fixture.clock.waitForSleepers()
        fixture.clock.advance(by: .milliseconds(500))
        #expect(await next.value == .pasted)
        #expect(fixture.poster.calls == [.postPasteShortcut])
    }

    @Test("secure input enabled before the post leaves the transcript copied without sending keys")
    func secureInputEnabledBeforePosting() async {
        let fixture = makeFixture(frontmost: textEdit())
        fixture.frontmost.onSnapshot = { [frontmost = fixture.frontmost, poster = fixture.poster] in
            if frontmost.callCount == 2 {
                poster.secureEventInputEnabled = true
            }
        }
        defer { fixture.frontmost.onSnapshot = nil }
        let result = await fixture.inserter.insert(
            text: "dictation", destination: .captured(textEdit())
        )
        #expect(result == .secureInput)
        #expect(fixture.pasteboard.calls == [.snapshot, .write("dictation")])
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("secure input does not replace the clipboard when the paste target changed")
    func secureInputWithChangedTargetRefusesCopy() async {
        let fixture = makeFixture(frontmost: textEdit(pid: 123))
        fixture.poster.secureEventInputEnabled = true
        let result = await fixture.inserter.insert(
            text: "dictation", destination: .captured(textEdit())
        )
        #expect(result == .failed(.targetChanged))
        #expect(fixture.pasteboard.calls.isEmpty)
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("a foreign write during the settle keeps its clipboard")
    func foreignWriteSkipsRestore() async {
        let fixture = makeFixture()
        let insertion = Task { @MainActor in
            await fixture.inserter.insert(text: "x")
        }
        await fixture.clock.waitForSleepers()
        // Somebody else wrote while our transcript sat on the
        // clipboard — restoring would clobber their write.
        fixture.pasteboard.simulateForeignWrite()
        fixture.clock.advance(by: .milliseconds(500))
        let result = await insertion.value
        #expect(result == .pasted)
        #expect(fixture.pasteboard.calls.contains(.restore(PasteboardSnapshot())) == false)
    }

    @Test("pressReturn refuses a moved destination")
    func returnRefusesMovedTarget() async {
        let fixture = makeFixture(frontmost: FrontmostApp(
            bundleID: "com.apple.Safari", name: "Safari", processID: 99
        ))
        await fixture.inserter.pressReturn(destination: .captured(textEdit()))
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("pressReturn refuses under secure input")
    func returnRefusesSecureInput() async {
        let fixture = makeFixture(frontmost: textEdit())
        fixture.poster.secureEventInputEnabled = true
        await fixture.inserter.pressReturn(destination: .captured(textEdit()))
        #expect(fixture.poster.calls.isEmpty)
    }

    @Test("pressReturn posts while the captured target still matches")
    func returnPostsOnMatch() async {
        let fixture = makeFixture(frontmost: textEdit())
        await fixture.inserter.pressReturn(destination: .captured(textEdit()))
        #expect(fixture.poster.calls == [.postReturn])
    }

    @Test("settleDelay defaults to 500 milliseconds")
    func settleDelayDefault() {
        let fixture = makeFixture()
        #expect(fixture.inserter.settleDelay == .milliseconds(500))
    }

}

/// `FakeTextInserter` as protocol consumers use it.
@MainActor
struct FakeTextInserterTests {

    @Test("queued results are returned in order")
    func queuedResults() async {
        let fake = FakeTextInserter()
        fake.results = [.copiedOnly, .failed(.targetChanged)]
        #expect(await fake.insert(text: "a") == .copiedOnly)
        #expect(await fake.insert(text: "b") == .failed(.targetChanged))
        #expect(await fake.insert(text: "c") == .pasted)
        #expect(fake.insertedTexts == ["a", "b", "c"])
    }

}
