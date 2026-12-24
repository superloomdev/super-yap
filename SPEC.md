# Super Yap — Product & Engineering Spec

> Mixed audience. Summary is for humans; requirements use RFC-2119 semantics
> (**must / must not / should / may**). See `docs/principles/documentation.md`.

A lightweight, native macOS voice-typing utility. Press a global hotkey, speak,
press it again — the text is pasted at the cursor. No account, no license, no
telemetry, fully local. The MIT-licensed source lives at
[superloomdev/super-yap](https://github.com/superloomdev/super-yap).

The product focuses on voice typing without an account, telemetry, or a remote transcription service.

## 1. Scope

### In scope (v1)

- Global hotkey to start/stop dictation (toggle only).
- Local transcription: Parakeet v3 via Core ML on the Apple Neural Engine.
  Apple Silicon only.
- Paste-at-cursor with clipboard preservation.
- Menu bar icon as the always-on presence: state-aware icon, click menu with
  copy/paste-last, recent list, settings, launch-at-login, quit.
- Floating recording indicator that appears **only while dictating**: a
  glass dock with a live voice-history tail, the frontmost-app icon in
  its own glass tile, and a spring animation. Placement setting:
  top / bottom / hidden — three options, shown with visual previews on
  the Settings tab.
- Model manager: download, verify, repair, re-download, delete, update.
- Permission onboarding: Microphone + Accessibility, first-class UI.
- Stats: last 10 utterances + word counts for Today / Last 7 days / All time.
- One window: Overview / Settings / History / Practice tabs (decision 0008, amended). Opens on
  Overview when everything is ready, else on Settings.

### Out of scope (v1)

- Network/shared transcription. Reserved for v2 behind `TranscriptionEngine`.
- Cloud engines. Never.
- History browser/search beyond the last-10 list.
- AI post-processing, text replacement rules, snippets.
- Auto-updater, analytics, crash reporting.
- Windows/Linux.

## 2. Platform & toolchain

| Item | Decision |
|---|---|
| macOS | 14.0 minimum; **Apple Silicon only** (`arm64`), decision 0005 |
| Language | Swift 6 strict concurrency; `@MainActor` UI |
| UI | SwiftUI for windows; AppKit `NSPanel` for the overlay |
| Project file | XcodeGen `project.yml` — generated `.xcodeproj` is gitignored |
| Deps | SPM only. FluidAudio (Parakeet), KeyboardShortcuts |
| Tests | Swift Testing (`@Test`), not XCTest |
| Lint/format | SwiftFormat + SwiftLint, config in repo, run via `scripts/lint.sh` |
| Build | `scripts/build.sh` → `.app` in `build/`; `scripts/test.sh` → `swift test` |

## 3. Core behavior

### Dictation loop

1. Hotkey pressed → request mic permission if missing → start capture.
2. Indicator springs in at the screen edge, shows a live waveform and the
   frontmost app's icon.
3. Hotkey pressed again (Esc or × cancels: nothing is pasted, the text
   is still kept in History) → stop capture → indicator shows
   "Transcribing" → engine transcribes → text inserted at cursor →
   indicator shows result (word count), then springs out and hides.
4. If paste fails (no Accessibility permission), text stays on the clipboard
   and the indicator says so — never lose the transcript.

### Recording constraints

- Minimum utterance: 0.5 s of audio; shorter = "too short" notice.
- No product maximum. There is an **internal safety stop at 60 minutes**
  (protects memory and the engine); it is not a feature, is not
  configurable, and is only mentioned in the Limits. At the limit
  recording stops and transcribes what it has (same path as a user stop).
- Silence during recording is fine; the engine decides utterance
  boundaries.
- Hotkey is a **toggle only**: press to start, press again to stop. There is
  no push-to-talk / hold-to-talk mode, now or planned.
- Audio input: the system default input device. No device picker in v1.
- Language: auto-detected by the engine. No dictation-language setting.
  The interface language is a separate picker (String Catalog, English
  fallback; Parakeet v3 languages only).
- Transcript post-processing: trim leading/trailing whitespace only. No
  casing, punctuation, or formatting changes — the engine's output is the
  output.
- Hotkey pressed while our own window is frontmost: behaves exactly the same
  (the paste goes to whatever text field has focus — this is how the
  Practice tab's field works).

### Recording indicator (see `docs/ui.md` for the full spec)

- Borderless `NSPanel`, `.nonactivatingPanel`, level `.statusBar`,
  `canJoinAllSpaces`, ignores mouse except its hit regions.
- Exists only during dictation — no resting dot, no always-on overlay by
  default. The opt-in Floating Mic Button (off by default) may show a
  launcher dot at the indicator's band center; `hidden` placement wins.
  The menu bar icon is the persistent UI.
- Dock: 216 pt wide × 34 pt tall — the frontmost-app icon in a floating
  glass tile beside a unified glass band carrying a scrolling
  voice-history tail, a glowing level head, and a timer; hover reveals
  bare stop/cancel glyphs. Reduce Transparency swaps the glass for the
  frosted surface. An amber notice centers its message — one measured
  line keeps 34 pt, two grow the band to 60 pt — and the tile carries a
  labeled "Dismiss notice" × in place of the app icon.
- States: hidden → start (800 ms, hotkey hint) → listening → working →
  pasted/copied/error → spring-out → hidden. Timings in `docs/ui.md`.
- Honors `prefers-reduced-motion`: crossfade instead of spring animation.
- Placement: `top` / `bottom` / `hidden` — three options, previewed
  visually on the Settings tab.

## 4. Engines

```swift
protocol TranscriptionEngine {
    var id: String { get }                 // "parakeet-v3"
    var displayName: String { get }
    var status: ModelStatus { get }        // see docs/models.md
    func prepare(progress: @Sendable (Double) -> Void) async throws
    func transcribe(_ samples: [Float]) async throws -> Transcript  // 16 kHz mono
}
```

| Engine | Source | Notes |
|---|---|---|
| Parakeet **v3** via FluidAudio | `AsrModels.download(to:)` + `load` | The only engine. Core ML models pinned to `.cpuAndNeuralEngine` (the Apple Neural Engine). Pinned to `.v3`; other variants (`.ultra`, `.redux`) are not offered. |

There is exactly **one engine and one model**: Parakeet v3 (decision
0005). No engine picker, no second row. `EngineSelector` has one answer;
the protocol boundary exists for a v2 remote engine, not for user choice.

**Languages.** Parakeet v3 transcribes 25 European languages (Bulgarian,
Croatian, Czech, Danish, Dutch, English, Estonian, Finnish, French, German,
Greek, Hungarian, Italian, Latvian, Lithuanian, Maltese, Polish,
Portuguese, Romanian, Russian, Slovak, Slovenian, Spanish, Swedish,
Ukrainian) and detects the language automatically. The model has **no
language input**, so the app has **no language setting**: Overview › Speech recognition
lists the languages as a fact. Any other language needs a different model
and a new decision record.

### Packaging & capabilities (fixed)

- **App Sandbox: off.** Posting ⌘V via `CGEvent` and Accessibility trust are
  not available to sandboxed apps; we do not target the Mac App Store.
- **Hardened Runtime: on**, entitlements: `com.apple.security.device.audio-input`
  only. `NSMicrophoneUsageDescription` set in Info.plist.
- `LSUIElement = true` (menu bar app). The window still opens normally from
  the menu; while the window is open the activation policy is `.regular`
  so a Dock icon appears, returning to `.accessory` when it closes.
- Minimum deployment target macOS 14.0; `ARCHS = arm64` only. Website
  installer: `super-yap-X.Y.Z-build-N-arm64.pkg`.

Engine selection lives in one place (`engine-selector`); there are no
architecture checks anywhere in the app.

## 5. Permissions

See `docs/permissions.md`. Summary:

- **Microphone** — required to record. `AVCaptureDevice.requestAccess(for: .audio)`.
- **Accessibility** — required for the global hotkey (CGEventTap) and the
  simulated paste (Cmd+V). `AXIsProcessTrustedWithOptions` with prompt.
- Denied permission never crashes; app shows the state and a deep link into
  the correct System Settings pane.
- The window is adaptive: it opens on Settings while anything is missing.
  Settings › Permissions shows each missing permission as an amber-tinted
  row with an inline fix button (relaunch hint when AX needs it); the
  model row above it carries Download. Overview's status line points to
  Settings.
- Dictation preflights Accessibility before recording ("Allow
  Accessibility in Settings to dictate" when missing). If trust is
  revoked mid-take, the transcript is written to the clipboard instead
  of pasted and the indicator says so.
- No idle network: only an explicit model download uses the network.
  Dictation — audio and text — never leaves the Mac.

## 6. Data & storage

```
~/Library/Application Support/SuperYap/
├── models/
│   └── parakeet/      # Core ML bundles, downloaded by FluidAudio into this folder
├── stats.json         # all-time + per-day word counts only
├── history.json       # last 10 utterances (transcripts + audio refs)
└── settings.json      # all user settings
```

All app data lives under that one folder (`docs/decisions/0004`). Settings
live in `settings.json` (atomic writes); legacy `UserDefaults` values are
migrated once on first launch of a build that has the file store, then
ignored. Removing the folder is a complete reset — onboarding returns as
on a fresh install. Both stats files are plain JSON, human-readable,
gitignore-able by the user. A legacy combined `stats.json` migrates once
on open — counts stay in `stats.json`, `recent` moves to `history.json` —
and an interrupted write finishes from `.stats-transaction.json` on the
next open.

`stats.json` — counts only:

```json
{
  "totals": { "words": 0 },
  "dailyWords": { "2026-10-23": 0 }
}
```

`history.json` — recent utterances only:

```json
{ "recent": ["…"] }
```

Week/month counts are computed from `dailyWords` at read time.

## 7. Quality bar

- Doc comments (`///`) on every public type, method, and non-obvious property.
- Unit test for every feature: hotkey parse, stats math, paste payload,
  engine selection, permission-state transitions, model path/integrity logic.
- No `try!`, no force unwrap, no `fatalError` outside tests.
- All errors surface to the UI as a readable state, not a crash.
- `swift test` and `scripts/build.sh` must pass from a clean clone.

### Modularity (see `docs/architecture.md` for the rules)

- Every capability is a module: one folder, one protocol, one production
  implementation, one fake in `tests/support/`, one suite.
- System APIs are always wrapped behind protocols — tests never hit the OS.
- `DictationCoordinator` is the only orchestrator; modules talk through
  injected protocols only.
- Timings are fixed constants injected via a clock (`TestClock`) so they
  are unit-testable.

## 8. Repo layout (target)

```
project.yml            # XcodeGen manifest → SuperYap.xcodeproj (gitignored)
sources/               # one folder per module — see docs/architecture.md
  app/                 # composition root: @main, builds + injects modules
  core/                # settings, hotkey, audio-capture, level-meter,
                       # frontmost-app, text-inserter, permissions, stats,
                       # launch-at-login, dictation (DictationCoordinator)
  engines/             # engine (protocol + fake), engine-parakeet,
                       # engine-selector
  models/              # catalog, store
  ui/                  # indicator, menu-bar, main-window
tests/                 # suites mirroring sources/<layer>/<module>/
  support/             # Fake* per protocol + TestClock
resources/             # Info.plist, entitlements, Assets.xcassets
design/                # UI change log
scripts/               # generate/build/test/lint/bump/release/clean
docs/                  # this spec set
__dev__/               # machine-local config (gitignored except README)
.github/               # CI workflow (added before going public)
CHANGELOG.md           # Keep-a-Changelog
version                # the only place the version number lives
LICENSE                # MIT
```

## 9. Decisions log

All product and engineering decisions are frozen as of 2026-10-30. Anything
not written here or in `docs/` is decided by the smallest implementation that
satisfies the spec — not by adding a setting.

- [x] Parakeet pinned to `.v3`. Not `.ultra`, not `.redux`.
- [x] Apple Silicon only; Parakeet v3 is the only engine. No engine
      picker, no language setting (decision 0005).
- [x] No push-to-talk. Toggle hotkey only, permanently.
- [x] No product recording limit; 60-minute internal safety stop, Limits
      only.
- [ ] Overview carries the **Limits** box behind Show More, listing every
      fixed limit and engine fact (docs/ui.md).
- [x] One window (Overview/Settings/History/Practice); no separate Settings window.
- [x] Indicator: dictation-only, top/bottom/hidden, timings fixed (docs/ui.md).
- [x] App Sandbox off, Hardened Runtime on, `LSUIElement`.
- [x] Versions start at 1.0.0; PATCH auto-bumps per release build.
- [x] Folder names lowercase; `__dev__/` for machine-local config.
- [x] Final public name — Super Yap; see `docs/decisions/0002` and
      `docs/legal.md`.
