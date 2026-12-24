# Swift code shape

How Swift source files in this codebase are shaped. The skeletons at the
end are normative: generate new files from them, never from a sibling
that may have drifted.

## Naming

The Swift API Design Guidelines (swift.org) are the authority. On top of
them, this codebase fixes a verb catalog so the same job always gets the
same verb.

| Verb family | Use for | Returns |
|---|---|---|
| `make` | Factories and builders | the artifact |
| `is`, `has`, `can`, `should` | Pure predicates | `Bool` |
| `get` | A read that can fail | `throws` or `Result`, never a bare value |
| property name (no verb) | A read that cannot fail | bare value |
| `load`, `save`, `delete` | I/O: disk, defaults, keychain | `throws` or `Result` |
| `format`, `parse` | Rendering a value into a notation, and reading it back | `String` / structured value |
| `validate` | Checking input or config | `[ModuleError]` or `throws` at load |
| `assert` | Programmer-error guard | `assert`/`assertionFailure`; never returns |
| `start`, `stop`, `cancel` | Lifecycle of a running operation | the op's result shape |

Rules:

- **Banned verbs:** `construct`, `deconstruct`, `ensure`, `transform`,
  `xToY` conversions (use `format`/`parse`), any `do`-prefix filler.
- **No placeholder type names:** never `Manager`, `Helper`, `Utils`.
  Name the capability: `StatsStore`, `HotkeyService`, `ModelStore`.
- Methods with side effects read as imperative verb phrases
  (`startRecording()`). Non-mutating queries and properties read as
  nouns (`currentLevel`, `distance(to:)`). Never a noun-first name for
  an action (`recordingStart()`).

## File header

Three comment lines, Xcode-native:

```swift
//
//  FileName.swift
//  <Module> module: <one-line purpose, full sentence>.
//
```

## Vertical spacing and sections

Apple-native, not imported: one blank line between members and between
logical steps inside a function. `// MARK: - <Section>` groups members
in this order:

1. Properties (injected, then state)
2. `init`
3. Public API
4. Private helpers
5. Protocol conformances, in extensions

Reason: the language layer owns blank-line counts, and Apple codebases
use single blank lines plus MARK groups. `swiftformat` enforces it.
An imported rule that fights the formatter creates two sources of
formatting truth.

## Comments

- `///` doc comments on every public and internal API that is not
  trivially self-describing.
- **Step comments:** functions with I/O or more than ~10 lines carry a
  short full-sentence comment before each logical step: validate,
  prepare, call, handle result, return. Write plain human English, no
  abbreviations.
- Comments explain intent and contract, never what the line does.

## Types

- Value types (`struct`, `enum`) and protocols first.
- `final class` only when identity or observation requires it.
- `@MainActor` on anything touching AppKit, SwiftUI view state, or UI.
  Swift 6 strict concurrency; zero warnings is the bar.
- Forbidden in production: `try!`, `as!`, forced unwrap, `fatalError`,
  `precondition`, `print`. Logging uses `os.Logger` (see
  `docs/principles/errors.md`).

## Skeletons

One skeleton per file role. The fixed elements are the contract.

### Module protocol

```swift
//
//  DictationCoordinating.swift
//  Dictation module: the one orchestrator the UI talks to.
//

/// What the dictation module can do for its consumers.
@MainActor
protocol DictationCoordinating {

    /// Current lifecycle state; observable by the UI.
    var state: DictationState { get }

    /// Toggles one dictation session.
    func toggle() async

}
```

### Production type

```swift
//
//  DictationCoordinator.swift
//  Dictation module: coordinates capture, transcription, and insertion.
//

@MainActor
final class DictationCoordinator: DictationCoordinating {

    // MARK: - Dependencies
    private let capture: AudioCapturing
    private let engine: TranscriptionEngine
    private let clock: Clocking

    // MARK: - State
    private(set) var state: DictationState = .idle

    // MARK: - Init
    init(capture: AudioCapturing, engine: TranscriptionEngine,
         clock: Clocking) {
        self.capture = capture
        self.engine = engine
        self.clock = clock
    }

    // MARK: - Public API
    func toggle() async {
        // Decide whether to start or stop from the current state.
    }

    // MARK: - Private helpers

}
```

### Fake

```swift
//
//  FakeDictation.swift
//  Dictation module: in-memory test double.
//

@MainActor
final class FakeDictation: DictationCoordinating {

    private(set) var state: DictationState = .idle
    private(set) var toggleCalls = 0

    func toggle() async {
        toggleCalls += 1
        state = .listening
    }

}
```

### Test suite

```swift
//
//  DictationCoordinatorTests.swift
//  Dictation module tests.
//

import Testing
@testable import SuperYap

@MainActor
struct DictationCoordinatorTests {

    @Test("toggle starts a dictation session from idle")
    func toggleStartsADictationSessionFromIdle() async throws {
        let clock = TestClock()
        let sut = DictationCoordinator(
            capture: FakeAudioCapture(),
            engine: FakeEngine(), clock: clock)

        await sut.toggle()

        #expect(sut.state == .listening)
    }

}
```

### SwiftUI view

```swift
//
//  SettingsView.swift
//  Main window module: the Settings tab.
//

import SwiftUI

struct SettingsView: View {

    let viewModel: SettingsViewModel

    var body: some View {
        Form {
            // Sections in the order docs/ui.md specifies.
        }
        .formStyle(.grouped)
    }

}
```

### AppKit view

```swift
//
//  IndicatorPanel.swift
//  Indicator module: the floating dictation panel.
//

import AppKit

/// Non-activating panel; never steals focus from the front app.
final class IndicatorPanel: NSPanel {

    override init(contentRect: NSRect,
                  styleMask: NSWindow.StyleMask,
                  backing: NSWindow.BackingStoreType,
                  defer flag: Bool) {
        super.init(contentRect: contentRect,
                   styleMask: [.nonactivatingPanel, .borderless],
                   backing: backing, defer: flag)
        isFloatingPanel = true
        level = .floating
    }

}
```
