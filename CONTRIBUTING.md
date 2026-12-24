# Contributing

Thanks for helping. This project keeps a deliberately small scope — the spec
in `SPEC.md` is the contract, and `docs/` explains the details.

## Setup

- macOS 14+, Xcode 16+, XcodeGen (`brew install xcodegen`)
- `xcodegen generate && open SuperYap.xcodeproj`
- Tests: `scripts/test.sh` — everything must pass before a PR (see
  "Testing and performance").

## Local configuration

Anything tied to your machine — signing identities, local tool paths, `.env`
files, scratch notes — goes in `__dev__/` at the repo root. The folder is
gitignored except for its README, and the scripts work fine without it, so
never put machine-specific values in tracked files. See
`docs/dev-environment.md` for the details.

## How to propose a change

1. Check open issues first. For anything user-facing or architectural, open an
   issue before writing code — this project says no to scope creep on purpose.
2. One change per pull request. Small diffs review fast.
3. If behavior changes, update the matching doc in `docs/` in the same PR.

## Using AI tools

Any AI assistant is welcome here. The repo instructs it through `AGENTS.md`
(read by most tools natively; skills live in `.agents/skills/`). You stay the author of every commit: no
`Co-Authored-By`, no `Generated with`, no AI trailers.

## Code principles

The codebase follows SOLID in a practical way. Single responsibility means
one module per capability — see the catalog in `docs/architecture.md`.
Open/closed means new engines join through the `TranscriptionEngine`
protocol without touching dictation code. Dependency inversion means every
module receives its collaborators as protocols in `init`, never constructs
siblings, and never calls the OS directly — system APIs live behind the
module's own protocol.

Keep facts in one place. Timings live in `dictation/`, model facts in
`catalog/` — the Limits box reads those constants rather than repeating
them. Modules expose a protocol and value types, nothing more. Write for
the reader: obvious names over clever tricks, and a doc comment on every
public API. Tests are part of the feature, not a follow-up — a module
without its fake and suite is unfinished (see plan 001, local). For
UI, follow the Apple HIG and prefer native controls over custom ones.

## Code conventions

- Swift 6 strict concurrency. Zero warnings is the bar.
- `@MainActor` for anything touching AppKit or UI state.
- Swift Testing (`@Test`), not XCTest.
- Doc comments on public API. No `try!`, no force unwraps.
- File shape, naming, and skeletons: `docs/platform/swift-code-shape.md`.
- Run `scripts/lint.sh` (SwiftFormat + SwiftLint `--strict`) before pushing.

## Testing and performance

UI consistency: `docs/testing.md` "UI consistency checklist".

## Accessibility and languages

VoiceOver labels, announcements, no colour-only states, localizable
strings, RTL-safe layout: `docs/accessibility-and-localization.md`.

The app's promise is a small native utility that costs nothing while
idle, so performance is tested like behavior.

- **Every change:** `scripts/lint.sh` and `scripts/test.sh` pass with
  zero violations and zero failures.
- **Visible change:** review it in the sample (`scripts/sample-ui.sh`),
  then regenerate captures with `scripts/capture-ui.sh` and look at them.
- **Engine, preview, or audio change:** run `tests/perf/bench.sh` (the real
  model on synthesized speech) and compare preview CPU, commit lag,
  preview accuracy, and memory with the latest results in
  `docs/performance.md`.
- **UI lifecycle or animation change:** run the footprint routine in
  `docs/performance.md` (`top`, `footprint`, `sample` on a Release
  build): idle must stay at 0 % CPU and 0 wakeups, a closed window at 0 %.
- **Before a release:** the real-app smoke checklist in `docs/testing.md`,
  with real speech on real hardware.

`docs/testing.md` keeps a short list of lessons typical of this kind of
app, each with the test or check that guards it. A fixed bug joins the
list only if it is typical of the domain, likely to recur, and
guardable; most fixes don't qualify.

## UI graphics: how they are made

Nothing visual is hand-drawn when the real UI can be captured.

- **Settings › Recording indicator, Style cards** (Live words, Waveform,
  Particles): looping recordings of the real indicator, in
  `resources/indicator-previews/` (`style-<style>.mp4` + `-poster.png`).
  Regenerate them with `scripts/capture-ui.sh loops`. The script builds
  the sample, launches it in capture mode (`-capture live-words` etc.,
  see `sample/SampleCapture.swift`), which puts the real pill at the
  bottom of the screen on a wallpaper backdrop and drives it with a
  scripted dictation (a fixed phrase-and-pause script for Live words, a
  periodic level envelope for the others). The script records the
  screen around the pill with `screencapture -v`, cuts one loop period
  against the script's clock with `ffmpeg` (seamless loop, 384×240 px,
  H.264), and grabs the poster frame. It needs Screen Recording
  permission for the terminal and `ffmpeg`.
- **Placement cards** (Top, Bottom, Hidden): drawn in SwiftUI in
  `sources/ui/main-window/IndicatorPickers.swift`: a Mac screen
  silhouette (bezel, notch, wallpaper, menu bar, window, Dock) with a
  miniature pill. Edit the code; there are no image assets.
- **Native screenshots** (`build/ui-captures/`): run `scripts/capture-ui.sh`
  with no arguments for all windows, pill states and Style clips. Pass
  `stills`, `windows` or `loops` to retake one group.
- **App icon**: `resources/AppIcon.icon`, an Icon Composer package
  (`icon.json` + `Assets/bars.svg`: five bold near-white bars of uneven
  height trailing into two dots, on an indigo automatic gradient, solid
  with specular; glass bars pick up dark refraction rims, so they stay
  solid).
  Edit it in Icon Composer (bundled with Xcode) or by hand; Xcode's
  `actool` builds it and the macOS 14–25 fallback. To check a real
  render, build the app and read its icon with
  `NSWorkspace.shared.icon(forFile:)`. LaunchServices caches icons
  per bundle id and version, so a fresh bundle id shows changes at once.
- **Menu-bar glyphs**: `swift scripts/make-icon.swift`.

### When to recapture

Captures are expensive and churn binary files, so retake only what a
change makes visibly stale:

| Change | Retake |
|---|---|
| The pill's look in normal recording (bar, band, tail, words, timer, icon tile, sizes) | `loops` (Style cards) + `stills` |
| A pill state that the Style cards never show (countdown chip, result notices, hover controls) | `stills` only |
| A window tab, Settings row, onboarding | `windows` only |
| Behaviour with no visual change | nothing |

The Style card loops show plain recording only, so features such as
the quiet countdown never require new loops.

For a website handoff, use the versioned native capture set in
[`docs/release-process.md`](docs/release-process.md).

## Keeping the code clean

- Zero compiler warnings in Debug and Release builds of the app and the sample.

The code describes what the app does now. History lives in git.

- **No past tense in code or comments.** No "used to", "no longer",
  "previously", "replaces", "was", "old", "legacy", "still", "now" in
  the sense of a change. A comment explains why the code is the way it
  is today, not how it got there.
- **No commented-out code, no dead code.** Delete unused types,
  properties, parameters, cases, flags, and test helpers. If it might
  come back, git has it.
- **No leftovers of removed features.** When a feature or setting is
  removed, its names, keys, copy, docs rows, tests and fakes go in the
  same change.
- **No migrations without users.** Settings migrations exist only for
  versions people actually run. Until the first public release there
  are none.
- **Docs follow the same rule**, except history files (`design/CHANGELOG.md`,
  `docs/decisions/`, release notes), which are history by design.
- **Before a checkpoint**, sweep for the words above, `TODO`, `FIXME`,
  `XXX`, unused symbols (the build's warnings), and stale doc rows.

## Commit style

Conventional Commits: `feat:`, `fix:`, `docs:`, `refactor:`, `test:`,
`chore:`. One logical change per commit.

## Original work

Implement from `docs/` and platform documentation. Never copy code from
other projects. The project is MIT. Use the platform and dependency references in
`docs/references.md`. See `docs/principles/git-and-licensing.md`.

## Reporting issues

Email [support@superloom.co](mailto:support@superloom.co).

User guide: every user-visible change updates `docs/user-guide/` in
the same commit; the website is generated from it.
