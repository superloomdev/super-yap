# Architecture

> Mixed audience. Human summary first, then normative tables.

Super Yap is a single-process macOS app. All logic lives in the app target,
organized into layers with one dependency rule: **UI depends on Core and
Engines; Core and Engines never depend on UI.** State flows down through
observable objects; events flow up through async calls and closures. There is
no IPC, no helper process, no webview.

## Layers

| Layer (`sources/` dir) | May depend on |
|---|---|
| `app` | everything — composition root only, no logic |
| `ui` | `core`, `models` (read-only) |
| `core` | `engines` (via protocol), `models` |
| `engines` | `models` |
| `models` | nothing below it |

## Module rules (non-negotiable)

Every capability is its own **module**: one folder under its layer, one public
protocol, one production implementation, one fake in `tests/support/`, one
test suite. Modules talk to each other **only through protocols injected in
`init`** — never by constructing a concrete sibling, never through a
singleton. A module must be instantiable and fully testable in isolation with
only its fakes. This is how encapsulation, DRY, and reuse are enforced here:
not by review, by structure.

- Protocol name = capability (`AudioCapturing`); production type = noun
  (`AudioCaptureService`); fake = `FakeAudioCapture` in `tests/support/`.
- Pure logic (level math, word counts, period math, state transitions) lives
  in value types or free functions with no dependencies, tested directly.
- Anything that touches a system API (AVFoundation, AppKit, CGEvent,
  NSWorkspace, URLSession, FileManager, UserDefaults, SMAppService) is wrapped
  behind a protocol so tests never hit the real system.
- A module exposes state through `@Observable` or `AsyncStream`, never through
  NotificationCenter or global mutable state.
- No module in `core`/`engines`/`models` imports SwiftUI or AppKit, except the
  four explicitly AppKit-bound modules (`FrontmostApp`, `TextInserter`,
  `Indicator`, `StaleCopies` — `NSWorkspace.urlsForApplications` is the only
  non-deprecated LaunchServices query), and those still hide AppKit behind
  their protocol.

## Module catalog

| Module (folder) | Layer | Protocol | Does | Wraps | Tested by |
|---|---|---|---|---|---|
| `recordings/` | core | `RecordingStoring` + `RecordingWriting` | kept takes on disk (16 kHz mono Int16 WAV under `<app support>/recordings/<id>/`) until transcribed; `list()` parses id + date from `<id>_<date>.wav` names | `AVAudioFile`, `FileManager` | temp-root store tests |
| `settings/` | core | `SettingsProviding` + `KeyValueStoring` | typed read/write of all user settings (hotkey, placement, launch-at-login, leave-on-clipboard, engine/model choice) on a `JSONFileStore` at `~/Library/Application Support/SuperYap/settings.json` | `FileManager`, `FileManager` | temp-dir file store + migration suite |
| `hotkey/` | core | `HotkeyMonitoring` | global two-press toggle; emits `.pressed` | KeyboardShortcuts | fake emits presses; coordinator tests |
| `audio-capture/` | core | `AudioCapturing` | start/stop mic; streams 16 kHz mono `[Float]` chunks + `Float` RMS levels | `AVAudioEngine` | injected sample buffers; verifies chunking + level stream |
| `level-meter/` | core | — (pure) | splits each chunk into 10 ms blocks; per block `sqrt(peak)` → `LevelSample(time, level)` for the waveform pipeline | nothing | numeric tests with known signals |
| `sound-feedback/` | core | `SoundPlaying` | plays the Tink/Pop system sounds at record start/stop (silent on cancel/error) | AudioToolbox | `FakeSoundPlayer` records cues |
| `frontmost-app/` | core | `FrontmostAppProviding` | snapshot of the app that should receive the paste (bundle id, name, icon, process id); latched at stop into `PasteDestination.captured` and matched on bundle id + PID before posting | `NSWorkspace` | fake returns fixtures |
| `text-inserter/` | core | `TextInserting` + `PasteboardAccessing` + `KeyEventPosting` | snapshot clipboard → write text → ⌘V → restore after settle (unless leave-on) → report `.pasted/.copiedOnly/.failed` | `NSPasteboard`, `CGEvent` | fake pasteboard + fake poster; asserts exact restore semantics |
| `permissions/` | core | `PermissionChecking` | mic + AX status, request, deep-link URLs, re-check on activate, "granted but untrusted" detection | `AVCaptureDevice`, `AXIsProcessTrusted`, `NSWorkspace.open` | fake statuses; state-matrix tests |
| `stats/` | core | `StatsRecording` + `StatsClock` | append utterance, keep last 10, per-day word counts (today / last 7 days / all time); atomic JSON | `FileManager` | temp dir + fixed clock; period-boundary tests |
| `launch-at-login/` | core | `LaunchAtLoginControlling` | read/set | `SMAppService` | fake |
| `app-data/` | core | `AppDataManaging` | `removeAll()` + `sizeOnDisk()` on `~/Library/Application Support/SuperYap/` (the complete reset behind Overview's Remove All Data; the size feeds Overview's on-disk row) | `FileManager` | fake records both |
| `stale-copies/` | core | `StaleCopyCleaning` | unregisters LaunchServices registrations of other app copies outside `/Applications` at launch | `NSWorkspace` + `lsregister -u` | canned URL list + recorded unregister |
| `engine/` | engines | `TranscriptionEngine` | `prepare()`, `transcribe([Float]) -> Transcript`, `status`, `makePreview() -> EnginePreviewing?` | `PreviewUpdate` | `FakeEngine`, `FakePreview` |
| `engine-parakeet/` | engines | conforms | FluidAudio Parakeet, arm64 only; live preview = rolling ≤14 s re-decode (4 s left context), words commit by absolute-time 3-hypothesis agreement + 1 s tail margin, force-commit on window exit, no settle decode | FluidAudio | integration test gated on model presence |
| `engine-selector/` | engines | `EngineSelecting` | exactly one engine (Parakeet v3); protocol kept for a v2 remote engine | nothing | one table test |
| `catalog/` | models | — (data) | static list of models: id, engine, size, URL, checksum, languages | — | decoding tests |
| `store/` | models | `ModelManaging` | install dir, download with progress + cancel, verify checksum, repair, delete, update | `FileManager` + FluidAudio via `EngineModelDownloading` | fake downloader + temp dir; corrupt-file tests |
| `indicator/` | ui | `IndicatorPresenting` | `IndicatorPanel` (NSPanel) + `IndicatorViewModel` (pure, observable) + `WaveformView` | AppKit | view-model tests: state→layout/label/visibility; waveform view takes `[Float]` only |
| `menu-bar/` | ui | — | status item icon per state, menu items, recent submenu; `MenuBarViewModel` + `MenuBarAssets` (glyph imagesets + frame cycling) | AppKit status item | view-model + asset-name tests |
| `main-window/` | ui | — | the single window: Overview / Settings / History / Practice tabs (decision 0008); Settings › Recording indicator cards (`IndicatorPickers`, looping real-pill recordings from `resources/indicator-previews/`); `StatusBarViewModel` + `StatusBarView` (28 pt strip), `PermissionRow`, `HotkeyRecorderViewModel` + `HotkeyRecorderView` (keycaps), onboarding | SwiftUI | view-model tests per tab |
| `system-info/` | core | `SystemInfoProviding` + `SystemInfoBackend` | chip/memory/macOS snapshot + app memory footprint (`task_info`) for Overview's This Mac rows | `sysctlbyname`, `ProcessInfo` | fake backend formatting tests |
| `app/` | app | — | `@main`, builds every module, injects, starts | — | smoke: composition compiles & boots with fakes |

`DictationCoordinator` is the only module that knows the order of
operations. Every other module answers one question. If a module needs a
second responsibility, it is two modules.

### Test support (`tests/support/`)

One `Fake*` per protocol, recorded-call style (`fake.calls == [.start, .stop]`),
plus `TestClock` (manual advance) used by `dictation/`, `stats/`, and
`indicator/` so timing tests are deterministic and instant.

## Concurrency model

- Swift 6 strict concurrency. The compiler must pass with zero warnings.
- All UI-facing state: `@MainActor` + `ObservableObject`/`@Observable`.
- Long-running work (transcription, download): `async` on a service `actor` or
  a `Task` off the main actor. Never block the main thread.
- Audio tap callback runs on CoreAudio's realtime thread: it must only append
  to a lock-free-ish buffer (a small ring buffer or a locked array — pick one,
  document it) and return. No allocation-heavy work in the tap.
- Model loading is serialized per engine; a second `prepare()` while loading
  returns the in-flight task.

## Data flow for one dictation

```
HotkeyService ──event──▶ DictationCoordinator
                           │ start
                           ▼
                  AudioCaptureService ──[Float] @16kHz──▶ buffer
                           │ stop
                           ▼
                  engine.transcribe(samples) ──Transcript──▶ TextInserter.insert
                                                              │
                            StatsRecording.record ◀───────────┘
                           │
                           ▼
                  indicator state updates (observed)
```

Rules:

- `DictationCoordinator` must emit every state transition on the main actor
  so the indicator animates correctly.
- Recording start does not read, write, or paste the clipboard.
- After transcription, `TextInserter` snapshots the clipboard and checks
  that ownership did not change during the read. It writes the transcript,
  checks the target and ownership, and posts Cmd+V via `CGEvent`.
- Restore the snapshot after the settle delay (~500 ms) only while the
  inserter still owns the clipboard and the user did not enable
  "Keep text on clipboard after pasting".
- If the target or clipboard changes before Cmd+V, refuse the paste.
  Keep the transcript in History. If Accessibility is missing, copy
  only and report `.copiedOnly`.

## Threading hazards

- **AppKit off the main thread crashes on macOS 26/27+.** Every `NSPanel`,
  `NSWindow`, `NSView` touch happens on the main actor. No exceptions. If an
  async path needs UI, hop with `await MainActor.run`.
- Carbon hotkey callbacks hop to the main actor. Deliver tap work in
  main-run-loop common modes so it can cancel menu tracking. Check the
  main thread at that synchronous boundary instead of querying the
  Swift executor.
- `CGEventTap` can be disabled by the system if the callback is slow —
  re-enable on `tapDisabledByTimeout` events.

## Engine boundary

`TranscriptionEngine` is a protocol in `sources/engines/engine/`. `DictationCoordinator` holds
`any EngineSelecting` (`sources/engines/engine-selector/`) and resolves the
engine for the active-or-default model at the start of each dictation, so a
model operation from the Settings model row takes effect immediately. A network engine
(v2) conforms to the same `TranscriptionEngine` protocol and plugs in
without touching the pipeline — it just reports `status = .remote(endpoint)`
instead of a model path.

## What does not exist (by design)

- No persistence framework — `stats.json` (counts), `history.json`
  (transcripts) + `settings.json` only, all under
  `~/Library/Application Support/SuperYap/`.
- No DI framework — services are created in `sources/app` and passed down. A
  `@Observable` `AppState` holds references; tests construct their own.
- No reactive framework — Swift concurrency + Observation only.

`StatsFeed` (`ui/main-window`) owns the observable stats snapshot: the lock-based `StatsStore` is not `@Observable`, so History and the menu bar read through the feed, which refreshes on dictation results and window activation.

## Audio capture ownership

One capture per consumer. `DictationCoordinator` alone holds
`core.capture`; any other surface that needs live mic levels
(the Practice meter) builds its own
`AudioCaptureService`. A second `start()` on a running capture throws
`AudioCaptureError.alreadyRunning`, and `.AVAudioEngineConfigurationChange`
reinstalls the tap without losing captured samples.
