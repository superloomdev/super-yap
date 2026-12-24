# Developer Environment & the `__dev__/` folder

> Mixed audience. Convention for everything machine-specific or secret.

## The rule

Anything that is **about your machine, not about the project** lives in
`__dev__/` at the repo root. That folder is gitignored except for its own
`README.md`. It is where every developer — human or agent — keeps the things
that must never be committed:

- environment files (`*.env`): signing identity, notary profile name,
  Hugging Face token if a model source ever needs one
- local tool paths or overrides
- scratch notes, local experiment logs, personal checklists
- a copy of any per-machine setup that `CONTRIBUTING.md` asks you to do

If you are about to write a value into a doc or script and it would differ on
another person's Mac, it goes in `__dev__/` instead and the doc references the
*key*, not the value.

## Layout

```
__dev__/
├── README.md          committed — explains this folder (the only tracked file)
├── release.env        SY_SIGN_IDENTITY=…  SY_INSTALLER_IDENTITY=…  SY_NOTARY_PROFILE=…
├── local.env          any local overrides scripts may read
└── notes/             anything you like; never committed
```

Scripts source `__dev__/*.env` **if present** and must behave sensibly when
the folder is empty — a fresh clone with no `__dev__/` builds and tests fine.

## Toolchain (what a fresh Mac needs)

| Tool | Why | Install |
|---|---|---|
| Xcode 16+ (full app — CLT alone has no `xcodebuild`) | compiler, SDK, `xcodebuild`, `codesign` | App Store, then `sudo xcode-select -s /Applications/Xcode.app` |
| Homebrew | installs the CLI tools below | official installer at brew.sh (needs admin password) |
| XcodeGen | generates `.xcodeproj` from `project.yml` | `brew install xcodegen` or release binary |
| SwiftFormat, SwiftLint | lint gate | `brew install swiftformat swiftlint` |
| `gh` (optional) | publishing releases | `brew install gh` |
| `python3`, `ffmpeg` | the capture workflow (`scripts/capture-ui.sh`) | `brew install ffmpeg` |

No Homebrew? Each tool has a standalone release binary; put them on `PATH`
and note the paths in `__dev__/local.env` (`SY_XCODEGEN=…`). Scripts honor
those overrides.

## Environment variables scripts understand

| Var | Used by | Default |
|---|---|---|
| `SY_SIGN_IDENTITY` | `generate.sh`, `build.sh`, `test.sh`, `release.sh`, `build-installer.sh --public` | `-` (ad-hoc). For a Developer ID build set the full identity in `__dev__/release.env` (`docs/release-process.md`); credentials live only in Keychain. |
| `SY_INSTALLER_IDENTITY` | `package-pkg.sh --public`, `build-installer.sh --public` | unset → public mode refuses before building |
| `SY_NOTARY_PROFILE` | `package-pkg.sh --public`, `build-installer.sh --public` | unset → public mode refuses before building |
| `SY_XCODEGEN`, `SY_SWIFTFORMAT`, `SY_SWIFTLINT` | all scripts | tool name on `PATH` |
| `SY_BUILD_DIR` | all scripts | `build/` |

Prefix is always `SY_`. New variables are added to this table in the same
commit that introduces them.

## Models & app data during development

Debug builds use the same `~/Library/Application Support/SuperYap/` as a
release build — there is no separate sandbox. To test a clean first run,
delete that folder (or point `SY_APP_SUPPORT_DIR` at a temp path — debug
builds honor this override; release builds ignore it).
`scripts/dev-reset.sh --data` does the same and also unregisters stale
app copies and resets TCC for the bundle id.

## Known pitfalls — read before touching scripts, windows, or the release

Each of these cost a build or a release once. The rule next to each is the
guard; do not remove a guard without replacing it.

| # | Pitfall | What happened | Guard |
|---|---|---|---|
| P1 | **XcodeGen variable syntax.** `$(VAR)` in `project.yml` is Xcode *build-time* syntax; env vars from `generate.sh` are gone by then, so the value is empty and Xcode drops the plist key. | About showed `Version 0.0.0`. | Use `${VAR}` (shell-style) in `project.yml`. `generate.sh` asserts the literal version is baked into `project.pbxproj`; `build.sh`/`release.sh` assert `CFBundleShortVersionString` in the built app. |
| P2 | **`NSHostingController` resizes the window.** Assigning `contentViewController` lets SwiftUI shrink the window to the view's fitting size, discarding the size set before. | Window opened at ~390 pt instead of 600; onboarding clipped. | Set `contentSize`/`minSize` *after* assigning the hosting controller. `MainWindowControllerTests` lock this. |
| P3 | **Stale DMG mounts break `hdiutil convert`.** A previous volume with the same name stays mounted (user double-clicked an old DMG; or a failed run left the RW image attached) → the new image mounts as `Name 1`, the detach misses it, `convert` fails with `Resource temporarily unavailable`. | 1.0.2 release aborted mid-DMG. | `release.sh` ejects any mounted `Super Yap*` volume first, attaches at an explicit unique mountpoint, detaches with a forced retry before converting. |
| P4 | **Finder layout needs a `/Volumes` mountpoint.** `tell application "Finder" to tell disk "X"` resolves by volume name under `/Volumes`; a mountpoint under `build/` is invisible to Finder (`Can't get disk`, -1728). | 1.0.2 DMG shipped without the icon layout. | Mount at `/Volumes/<unique name>`; treat an osascript failure as a release **failure**, not a warning, once WP9 lands. |
| P5 | **Hosted test run stalls on a brand-new binary.** The app doubles as the XCTest host; the first hosted run of a freshly built binary at a new path can wait forever for the test session (LaunchServices/TCC first-launch work). No test frames ever appear. | Fresh-clone gate looked hung for 20 min. | Kill and re-run `scripts/test.sh` once; every later run is fast. Not a code path. |
| P6 | **Test host launched the real app.** The composition root ran inside the test runner, touching AppKit/AVFoundation. | Test runs timed out with audio-engine logs. | `SuperYapApp` skips composition when `XCTestBundlePath`/`XCTestConfigurationFilePath` is set. Keep the guard. |
| P7 | **Fixed-yield async tests flake under load.** Tests that `await Task.yield()` N times assume scheduling order. | Coordinator tests failed only when the whole suite ran. | Poll for the target state with a bounded `waitForState` and `TestClock.waitForSleepers()`; never count yields. |
| P8 | **Lint limits.** SwiftLint `function_body_length` 60, `function_parameter_count` 5, file length 350, trailing commas off (SwiftFormat strips them). | Composition root and a test file failed `--strict`. | Split into builders/bundle structs and sibling test files up front; run `scripts/lint.sh` before every commit. |
| P9 | **Old artifacts accumulate.** `build/dist/` and verify dirs filled with stale DMGs/ZIPs. | Founder had to pick the right DMG by eye. | `release.sh` deletes every `super-yap-*` not of the current version and opens `build/dist/` in Finder when done. `scripts/clean.sh` for everything else. |
| P10 | **Screenshots from the shell are not available.** No Screen Recording / UI-automation permission for the agent shell. | Could not visually verify the window. | Run the native capture workflow on an unlocked main display with Screen Recording allowed. Do not substitute mockups for the website capture set. |
| P12 | **Ad-hoc signing is not a TCC identity.** An ad-hoc (`-`) signature's code requirement is the binary's own hash — every rebuild is a *new* app to TCC. Microphone and Accessibility showed granted in System Settings yet the rebuilt binary read untrusted, with duplicate entries per build. | 1.1.0 review: both permissions "did not work" after a rebuild. | Accepted for now (decision 0005 §1): delete the old app, install the new build, grant Microphone + Accessibility again; `scripts/dev-reset.sh` resets TCC for the bundle id and unregisters stale copies. Onboarding returns whenever a grant is missing, so the re-grant is guided. A Developer ID (parked) makes the identity stable. |
| P13 | **Build products pollute Finder/Spotlight/Settings.** Every `.app` under `build/` registers with LaunchServices, so mdfind, Finder search and System Settings list stale copies with old icons (five at the 1.1.0 review). | Duplicate "Super Yap" entries confused which app held the TCC grant. | `generate.sh` writes `build/.metadata_never_index`; `build.sh`/`test.sh`/`release.sh` run `lsregister -u` on their product after building; `scripts/dev-reset.sh` unregisters every non-`/Applications` copy and resets TCC. |

| `TEST_RUNNER_SY_LONG_AUDIO_SMOKE` | `test.sh` | unset → the long-audio smoke test is skipped. Set to `1` with `/tmp/sy-long.f32` (16 kHz mono float32) present to run ~10 min of real speech through the installed Parakeet model (`say -o /tmp/sy-long.aiff` + afconvert). |

## UI snapshots

`TEST_RUNNER_SY_SNAPSHOTS=1 scripts/test.sh` writes offscreen renders of
every screen and pill state to `/tmp/sy-snapshots/` — layout and text
for review without launching the app. Liquid Glass and the pill's glass
capsule do not render offscreen, so the PNGs show the structure and
copy, not the glass treatment.
