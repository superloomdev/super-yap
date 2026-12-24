# AGENTS.md · Super Yap

Agent-facing project guide. STE-lite style (see `docs/principles/documentation.md`).
Detail lives in `docs/`.

## Session start

When the founder says "start" (or at the first message of a session), reply with at most 6 short lines, nothing else:

```
**AGENTS.md active.**
**Superloom principles** · **Native first** · **Liquid Glass + fallback** · **Full accessibility** · **Sample-first UI** · **Clean-room MIT** · **Owner-approved pushes** · **No AI attribution** · **Fusion / High / Low understood**
Current plan: <name from `__dev__/plans/README.md` (local only)> · Next: <next open WP>.
```

If the person seems new to the repo, add one line: "Everything this project needs is in the repo. Tell me the feature and I will build it the house way."
Then talk to the founder in short, plain sentences; minimum text; tags over paragraphs.

## What this is

Native macOS voice-typing utility · hotkey → record → transcribe → paste.
Dictation stays local. MIT source: `superloomdev/super-yap` on GitHub.

**Read path:** `AGENTS.md` → `SPEC.md` → `docs/architecture.md` → `docs/principles/` → `docs/platform/` → `docs/ai/` → `docs/conventions.md` → `__dev__/plans/README.md` (local only) → the module's doc.

## Hard rules

- **Original work.** Implement from `docs/` and platform documentation only. Clean-room: never copy code from other projects. See `docs/principles/git-and-licensing.md`.
- **macOS only, Apple Silicon only.** Minimum 14.0, `arm64`.
- **Main-thread AppKit.** All window/view calls on the main actor. No exceptions.
- **Never crash on permissions.** Missing mic/AX → UI state + deep link. Refresh at activation and before protected work. Poll only while a visible setup surface needs it.
- **Local dictation.** Only explicit model acquisition may use the network. No updater, analytics, or telemetry.
- **Idle means quiet.** Stop capture, refresh timers and observers when their owning surface or operation no longer needs them.
- **Owner-approved pushes.** Use only `origin` at `https://github.com/superloomdev/super-yap.git`. Push only when SJ asks. Never force-push or add another remote.
- **No AI attribution.** No `Co-Authored-By`, no `Generated with`, no AI tool named as author. The human operator is the sole author.
- **Smallest implementation.** Spec silent → no new setting or dependency; note it in `__dev__/notes/questions.md` and continue.

## Stack

- Swift 6, strict concurrency, `@MainActor` UI, Swift Testing (`@Test`).
- SwiftUI for windows; AppKit `NSPanel` for the overlay indicator.
- XcodeGen `project.yml` → `SuperYap.xcodeproj` (gitignored).
- SPM deps only: FluidAudio (Parakeet), KeyboardShortcuts. Pin to tags. Licenses in `docs/legal.md`.

## Commands

```bash
scripts/generate.sh        # xcodegen + version from `version` → SuperYap.xcodeproj
scripts/build.sh           # debug build → build/debug/Super Yap.app
scripts/test.sh            # all unit tests
scripts/lint.sh            # swiftformat + swiftlint --strict
scripts/bump.sh            # bump `version` (major|minor) + commit
scripts/release.sh         # lint → test → bump PATCH → arm64 build → dmg + tag
scripts/clean.sh           # delete build/
scripts/dev-reset.sh       # unregister stale apps, reset TCC, wipe build/ [--data]
scripts/sample-ui.sh       # build + launch the native sample (UI approval)
scripts/capture-ui.sh      # native window/pill captures → build/ui-captures/, Style loops → resources/indicator-previews · --release-output + --match-app = website capture set
tests/perf/bench.sh       # engine benchmark (real model, live preview, final transcribe) · docs/performance.md
tests/perf/motion_trace.py # pill motion trace over a screencapture .mov · docs/performance.md
```

## Where things live

| Path | Contents |
|---|---|
| `SPEC.md` | product + engineering requirements (the contract) |
| `sources/app/` | composition root: `@main`, builds + injects modules |
| `sources/core/` | settings, hotkey, audio-capture, level-meter, frontmost-app, text-inserter, permissions, stats, launch-at-login, system-info, app-data, dictation |
| `sources/engines/` | `engine` (protocol+fake), `engine-parakeet`, `engine-selector` |
| `sources/models/` | `catalog`, `store` |
| `sources/ui/` | `main-window` (Overview/Settings/History/Practice, decision 0008), `indicator`, `menu-bar` |
| `tests/` | suites mirror `sources/<layer>/<module>/`; `tests/support/` = fakes + TestClock |
| `resources/` | Info.plist, entitlements, assets |
| `design/` | Native UI change log |
| `docs/principles/` | universal engineering rules (language-free) |
| `docs/platform/` | Swift + native macOS layer (code shape, native-ui, packaging, bootstrap) |
| `docs/ai/` | agent operation + tool configuration |
| `docs/conventions.md` | settled micro-decisions; search before inventing |
| `__dev__/plans/` | iteration plans, local only, never committed · README = index + current plan |
| `docs/decisions/` | decision records · do not re-litigate without a new record |
| `docs/dev-environment.md` | toolchain, `__dev__/` convention, `SY_*` env vars, Known pitfalls P1–P13 |
| `.agents/skills/` | agent skills (the only skills folder; no vendor shims) |
| `__dev__/` | machine-local config + secrets; gitignored except README |

## Model vocabulary

**High** = high-tier model alone (plans, standards, hard design). **Low** = low-tier model alone (executes plan steps exactly; stops at `>>> SWITCH <<<`). **Fusion** = high-tier lead + low-tier sidekick. Full rules: `docs/ai/agent-operation.md`.

## Module contract

- One folder per module: `sources/<layer>/<module>/`. Nothing unrelated.
- Ship together in one change: protocol + production type + `tests/support/Fake<Name>.swift` + `tests/<layer>/<module>/<Name>Tests.swift` + `///` docs on public API + matching `docs/*.md` row.
- System APIs are always behind the module's protocol. Tests never hit the OS.
- `SwiftUI`/`AppKit` only in `ui/` + `frontmost-app`, `text-inserter`, `indicator`.
- `DictationCoordinator` is the only orchestrator. Modules never construct siblings; everything arrives injected as a protocol.
- Time comes from the injected clock (`TestClock` in tests). Never `Task.sleep` in production code.
- Forbidden in production code: `try!`, `as!`, force unwrap, `fatalError`, `print`.
- File shape: `docs/platform/swift-code-shape.md` (header, MARK order, step comments, skeletons).

## Non-negotiable behaviors

- Dictation loop: hotkey → indicator in → record → transcribe → paste → result → out. Clipboard restored unless "leave on clipboard" is set.
- Indicator exists only during dictation · no resting dot. Placement `top`/`bottom`/`hidden`. The Floating Mic Button is an optional launcher dot — off by default, `hidden` wins. Menu bar icon is the always-on UI.
- No product max on recording; internal 60-minute safety stop only (not configurable, Limits only).
- One engine, one model: Parakeet v3 on Core ML / Apple Neural Engine. No model picker, no dictation-language setting (Parakeet detects the language). The app's interface language is a separate picker (English fallback).
- Window tabs: Overview · Settings · History · Practice. Opens on Overview when mic + AX + model are ready, else on Settings (decision 0008).
- Use one readiness result across surfaces. Distinguish setup needed, work in progress, failure with a next step, and ready.
- Missing permission → amber-tinted row in Settings › Permissions; turns green by itself when fixed.
- Indicator shows frontmost app icon + the chosen Style (Live words · Waveform · Particles); honors `prefers-reduced-motion`.
- Stats: last 10 utterances + today / last 7 days / all-time word counts in `stats.json`.
- Model ops: download, verify, repair, re-download, update, delete · with progress. Corrupt model never crashes the app.
- Overview carries the Limits box behind Show More (fixed limits + engine facts from code constants).

## Conventions

- Commits: Conventional Commits (`feat:`, `fix:`, `docs:`). No `Co-Authored-By`, no `Generated with`, no AI trailers. Lint must pass.
- Tests: Swift Testing, sentence-style names, one behavior per test, no sleeps · advance `TestClock`.
- Lessons: a fixed bug goes into `docs/testing.md` "Lessons and their guards" only if it is typical of the domain, likely to recur, and guardable; write it generically (no versions, dates, numbers, names). Performance budgets and the measuring routine: `docs/performance.md`.
- Docs: human prose for humans, STE-lite for agents · see `docs/principles/documentation.md`. Verify external claims into `docs/research.md`.
- Versioning: `version` file is source of truth; PATCH auto-bumps per release build · see `docs/release-process.md`.
- **UI changes are sample-first, always** (decision 0007): `scripts/sample-ui.sh` builds and launches the native sample. (1) wire the change into the sample, (2) review it running, (3) update `docs/copy.md` + `docs/ui.md` (+ `docs/flows.md`, `docs/ui-motion.md`), (4) recapture only what changed (`scripts/capture-ui.sh stills|windows|loops`; loops only when the pill's look in the Style cards changes, see CONTRIBUTING "When to recapture") and record the review in `design/CHANGELOG.md`, (5) wire to production.
- Give each new loading or recovery state a named sample scenario. The sample must not download models, request system grants, or inject real input.
- Every click has a documented flow. `docs/flows.md` lists each CTA; a new or changed CTA updates that table in the same commit.
- UI strings localizable; never colour alone; RTL-safe layout → `docs/accessibility-and-localization.md`.
- User-visible change → update `docs/user-guide/` in the same commit (the website is generated from it).
- Before a website handoff, run the release checklist in `docs/release-process.md`. Use `scripts/build-installer.sh` to produce the installer and native capture set together. Review the Overview version, sample data, and all ten assets. Never send screenshots from the installed app or publish from this workflow.
- Clean code only: no past-tense comments, commented-out or dead code, or leftovers of removed features → CONTRIBUTING "Keeping the code clean".
- UI copy: no em dashes in user-facing strings. Use a period, comma, colon, or ` · `.

## Execution mode

Current plan: `__dev__/plans/README.md` (local only) → the row marked current. Execute its WPs in order, nonstop, same stop rules. Do not stop to ask about implementation detail · the docs decide; otherwise pick the smallest option and log it in `__dev__/notes/questions.md`. Stop only for a missing product decision, a `>>> SWITCH <<<` marker, or a blocker you cannot resolve after a real attempt.
