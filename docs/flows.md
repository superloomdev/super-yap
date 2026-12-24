# Flows — what every click does

> Agent-facing. One row per CTA: trigger, positive path, negative path,
> side effects. A new or changed CTA updates this table in the same commit
> (`AGENTS.md` "Conventions"). Used to validate behavior against the UI.

Legend: **+** positive path · **−** negative path · **→** side effect.

## Onboarding ("Set up Super Yap")

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| Model · Download | click | store starts download; row shows transfer (indeterminate until measurable) + Cancel; verified install prepares, then "Ready ✓" | transfer error → "Download failed. Try again." + Retry download; verification failure → "Needs repair"; engine-load failure → "Model couldn't prepare. Try again." + Retry preparation | download continues after Skip/Continue (store owns the task); a second Download tap awaits the in-flight install |
| Model · Cancel | click while downloading | row returns to Download; partial directory reaped after the downloader stops | — | a retry waits out the cancelled attempt's cleanup before starting |
| Model · Retry download | click on download failed | fresh download for the same model | same failure cycle | — |
| Model · Retry preparation | click on preparation failed | re-verifies the install, then re-runs the local engine load — no network | missing files → the scanned state, no warm-up | — |
| Microphone · Allow… | click, state `.notDetermined` | system prompt → Granted | user denies → Settings opens on Privacy › Microphone (the request created the row), badge Denied | permission service re-reads status after the prompt |
| Microphone · Open System Settings | click, state denied/restricted | Settings opens on Privacy › Microphone | deep link fails → nothing (never crashes) | no state change until window re-activates (`recheck`) |
| Accessibility · Allow… | click | app resets its stale row, system prompt registers the running build (first press is prompt-only) | alert dismissed → press again, Settings opens on Privacy › Accessibility | toggle the Super Yap entry; row flips on next activation |
| Granted row · Open System Settings (tiny link) | click | Settings opens on the pane | — | — |
| Skip for now | click | onboarding dismissed for **this session**; menu bar appears, window lands on the start tab | — | onboarding returns at next launch while anything is still missing |
| ⓘ | click | popover explains skipping | — | — |
| Continue | click, enabled when mic + AX granted and no model transfer is in flight | onboarding dismissed; `hasCompletedOnboarding = true`; tabs appear on the start tab (Overview when ready, else Settings); menu bar appears | disabled otherwise | — |

## First launch after an upgrade

An offer runs once per version before any data file opens when the
installed `/Applications/Super Yap.app` copy finds existing support
data; another running copy blocks it with "Quit the other copy of
Super Yap".

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| Keep My Data | click (default) | decision marked done for this version; startup continues with existing history, counts, and settings | — | the offer returns only on a later version |
| Clean Upgrade | click | "Clean Upgrade?" confirmation opens; on approval keeps the speech model and word counts, removes transcripts, saved recordings, settings and shortcuts, unregisters Open at Login, resets Microphone + Accessibility for this bundle, marks done | — | Go Back returns to the first alert; a failed step shows the critical alert and the app quits for a retry |
| Quit / Escape | click or ESC | app terminates without touching data | — | reopening runs the offer again |
| Other copy running | automatic check before the offer | "Quit the other copy of Super Yap" alert; Quit terminates | — | the other copy is never stopped programmatically |
| Permission reset failed | automatic after Clean Upgrade | "Allow access again" explains the manual re-grant; startup continues | — | onboarding then asks for access as usual |

## Tabs

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| Overview | toolbar click | shows Overview; the hero mark pulses once unless Reduce Motion is on | — | — |
| Settings | toolbar click | shows the Settings tab | — | — |
| History | toolbar click | shows the History tab | — | — |
| Finder/Dock reopen (running app) | `applicationShouldHandleReopen` | window shows on the start tab (Overview when ready, else Settings) | — | — |

## Overview

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| Open Settings (status line) | click while getting ready / needs attention | window opens on the Settings tab | — | — |
| Show More / Show Less | click | reveals/hides Speech recognition, This Mac, Storage, Limits; collapsed on every window opening | — | memory/disk refresh runs only while visible and expanded |

## Settings

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| Shortcut field (recorder) | click → first responder | every registered global shortcut pauses while the field records (`KeyboardShortcuts.isPaused`); a chord with a non-Shift modifier, or a bare F-key, is captured; held modifiers show live | a bare key without modifiers is rejected (beep) | Esc ends recording, Delete/Backspace clears → ⌥ Space restored |
| Sound on start and stop | switch | Tink on the first real audio chunk, Pop on user stop | — | cancel, safety stop, errors stay silent |
| Open Settings (pill `no_permission`) | click the button or anywhere on the dock | the window opens on Settings › Permissions | — | — |
| Pill · stop (■ in the band's left cap, x 30…56) | hover the dock while listening, then click | same as a second hotkey press → `working` | — | resting tint white 0.10, white 0.22 while hot; native "Stop" tooltip |
| Pill · cancel (× over the app icon in the tile, x 0…26) | hover the dock while listening, then click | same as Esc → spring-out; the take is transcribed and kept in History, never pasted, clipboard untouched | — | tile tint while hot; native "Cancel" tooltip |
| Pill · body click | click outside the buttons | dismisses a notice/result state (coordinator ignores it while listening) | — | — |
| Pill · dismiss notice (× in the tile, x 0…26) | click while an amber notice shows | same as a body click — the notice dismisses; it is not the listening cancel | — | native "Dismiss notice" tooltip + accessibility label; the tile rides the band's midline on the 60 pt notice |
| SuperYapSample (dev) | `scripts/sample-ui.sh` | builds + launches the approval app with seeded state | — | no mic, Accessibility, network, or real model needed |
| Recording indicator position · card Top/Bottom/Hidden | click | setting persisted; card takes the accent ring | — | next dictation uses it |
| Recording indicator style · card Live words/Waveform/Particles | click | setting persisted; card takes the accent ring | disabled while the position is Hidden | next dictation uses it; Live words shows committed + in-flight text, pill widened to 280 pt |
| Launch at login | toggle | `SMAppService` registered/unregistered; menu badge On/Off | registration throws → toggle reflects real state | — |
| Esc cancels dictation | toggle | setting persisted | — | when on, Esc stops recording or transcription: the take is kept in History, never pasted; when off, Esc does nothing |
| Press Return after pasting | toggle | setting persisted | — | next paste sends Return after the text lands |
| Language | menu | `AppleLanguages` override (system read at launch) | — | "Relaunch to use the new language?" → Relaunch opens a second instance and quits; Later keeps it for next launch; onboarding has the same picker at the header's top-right |
| Secure input notice | pill state after insert | text on clipboard, no keys posted | — | "Secure input is on · press ⌘V", green check |
| Paste target changed notice | pill error state when the app frontmost at stop no longer matches at insert | paste refused before any clipboard write; the take stays in History | — | "Paste target changed. Copy the text from History." |
| Paste failure notice | pill error state when the ⌘V event cannot be created | snapshot restored while the clipboard is still ours; the take stays in History | — | "Couldn't send paste. Copy the text from History." |
| Missing input device notice | pill error state when the mic device is gone at start | no capture starts | — | "No microphone input device. Check Sound settings." |

| Floating Mic Button (menu) | click | `settings.showsFloatingMicButton` toggles; the launcher's observation shows or hides the dot | — | trailing `NSMenuItemBadge` reads `On`/`Off`; the same switch lives in Settings › Recording indicator position |
| Floating Mic Button (Settings) | toggle | same persisted setting | — | caption: "Show a small button at the recording indicator's position. Click it to dictate."; `hidden` placement always wins |
| Launcher dot · hover | pointer enter | the 9 pt ring blooms to a 26 pt band-material circle with an inset hot tint + `mic.fill` (0.14 s, centered mask) | exit → back to the dot | panel never takes key/main status; no focus stolen |
| Launcher dot · click | click | `DictationCoordinator.requestStart()` — same preflight as a hotkey press, no synthesized key events; the circle unfolds into the pill from the band's center, the mic glyph fading inside the first ~35 ms | blocked → the normal notice shows; repeat click mid-take is a no-op | on the take's exit the pill folds back into the dot; the app tile fades on its own clock |
| Menu mark · hover | pointer enter while idle | one vertical bounce (~0.28 s, eight frames) | exit/menu open/live state → resting frame | under Reduce Motion and while recording/transcribing/attention the mark sits still |
| Menu mark · recording | take live | the five bars dance in place (~24 fps, 18 frames, dots still) | state change → timer stops | Reduce Motion pins the resting frame; the image stays template with no explicit tint |
| Launch · recordings reconcile | startup | files without History rows → Recovered entries; audio rows without files → removed | — | leftover takes never vanish silently |
| Keep recordings until transcribed | toggle | setting persisted (default on) | — | each take streams to `<app support>/recordings/<id>/` while recording; a transcribe races a limit (60 s min, 2× take length); success deletes the file, failure keeps it in History with "Transcribe failed · saved"; retry via `transcribeKept` |
| Keep text on clipboard after pasting | toggle | setting persisted | — | next paste honors it |
| Reset to Default Settings… | click → Reset in the alert | stored keys `indicatorPlacement`, `indicatorStyle`, `showsFloatingMicButton`, `playsSounds`, `escapeCancels`, `pressReturnAfterPaste`, `keepsRecordingsUntilTranscribed`, `leaveTranscriptOnClipboard`, `launchAtLogin`, `hotkeyShortcut` removed; `hotkey.resetShortcut()`; `launchAtLogin.set(false)` | Cancel → nothing | model, permissions, history, and the onboarding record untouched; controls re-read defaults |
| Recent row · Copy | hover + click | transcript on clipboard | — | — |

## Models

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| Download | click | indeterminate → NN% transfer → indeterminate finishing → "Ready ✓" | error → "Download failed. Try again." + Retry; prepare error → "Model couldn't prepare. Try again." + Retry | Parakeet: FluidAudio compiles CoreML after download (indeterminate phase); the local engine load follows in the same preparing phase |
| Cancel | click while downloading | partial removed, "Not downloaded" | — | not offered during the engine load |
| Set Active | click on a downloaded, non-active row | row becomes active | — | — |
| Re-download | click | artifact removed then downloaded again | — | only Super Yap's copy is removed before a fresh transfer |
| Repair | click on corrupted row | re-download | — | — |
| Delete | click | files + manifest entry removed; "Not downloaded"; active falls back | — | Only Super Yap's model files are removed |

## Settings › Permissions

Same rows as onboarding steps 2–3 (shared `PermissionRow`); see above.
A missing permission tints its row amber; granted rows show green
"Allowed".

## Overview (Show More)

| CTA | Trigger | + | − | → |
|---|---|---|---|---|
| GitHub | click | browser opens `github.com/superloomdev/super-yap` | — | nothing fetches on expand |
| Superloom | click | browser opens the build website https://superloom.co | — | nothing fetches on expand |
| Model card | click | browser opens the NVIDIA Parakeet card | — | nothing fetches on expand |
| Core ML on Hugging Face | click | browser opens the FluidInference conversion repo | — | nothing fetches on expand |
| Open-source notices | click | local sheet shows the bundled `NOTICE.txt` (scrollable, selectable) | resource missing → "Notices are unavailable." | Done dismisses (Esc) |
| Show in Finder | click | Finder reveals the models folder | folder missing → Finder opens parent | — |
| Show in Finder · recordings | click | Finder reveals the recordings folder; created when missing | — | — |
| Remove All Data… | click | confirmation alert → `removeAll()` deletes `~/Library/Application Support/SuperYap` → app quits | cancel → nothing | next launch is a fresh first run (onboarding, no model) |

## Status bar (every tab)

| Item | Click | → |
|---|---|---|
| Microphone | amber only: opens Settings tab | green: not clickable |
| Model | amber only: opens Settings tab (its model section) | green / downloading: not clickable |
| Hotkey keycaps | amber only: opens Settings tab | green: not clickable |

Only amber items are buttons: a full-height block with a 0.12 s hover highlight and the pointing hand. Green and in-flight items are plain text.

## Menu bar

| Item | + | − | → |
|---|---|---|---|
| Copy Last Transcript | last transcript on clipboard | disabled when none | — |
| Recent ▸ row | copies that transcript | submenu disabled when empty | — |
| Settings | window opens on Settings; app icon appears in Dock | — | Dock icon leaves when window closes |
| Launch at Login | toggles; badge On/Off | — | — |
| Quit Super Yap | app terminates | — | in-flight dictation cancelled |

## Window

| Event | → |
|---|---|
| Activation (click, ⌘Tab) | both permissions re-read; permission rows/status bar update |
| ⌘W / close | window hides; app leaves the Dock; menu bar item stays |

| Long recording (>2 min) | hotkey stop or 60-min safety stop | One engine shot first; on failure the audio splits at the quietest block near each ~2 min cut and the surviving segments join | every segment fails → the original error surfaces | `ResilientTranscriber` wraps the engine in `DictationCoordinator` |

| Shortcut "Change" (Settings) | Button | swaps the keycaps for `KeyboardShortcuts.Recorder`, focused so it starts recording (pauses the global shortcut) | Esc / Cancel / focus loss returns to keycaps | recorded chord → `set(shortcutData:)`; cleared → `resetShortcut()` (⌥ Space) |
| Clear History (History) | button in the Recent header, disabled when empty | confirm "Clear History" → `stats.clearRecent()` empties Recent; totals kept; menu Recent ▸ shows empty | Cancel | persists `stats.json`; "Copy Last Transcript" disabled |
| Reset (Stats header) | button, disabled when all counts are zero | confirm "Reset Stats" → `stats.resetStats()` zeroes Today/Last 7 days/All time; history kept | Cancel | persists `stats.json` |

| Hotkey while a menu is open | key press during menu tracking | macOS holds the Carbon hotkey, so the Escape tap matches the chord (`ShortcutMatcher`), calls `menu.cancelTracking()` and yields a press — identical to a normal press | without Accessibility trust the tap is not installed, so the shortcut fires when the menu closes | `menuWillOpen`/`menuDidClose` toggle `hotkey.menuOpen` + the cancel closure |

| Hotkey while a menu is open | key press during menu tracking | macOS holds the Carbon hotkey, so the Escape tap matches the chord (`ShortcutMatcher`), calls `menu.cancelTracking()` and yields a press; a held Carbon press landing within 400 ms of the tap's press is dropped so the same chord never starts then immediately stops | without Accessibility trust the tap is not installed, so the shortcut fires when the menu closes | `menuWillOpen`/`menuDidClose` toggle `hotkey.menuOpen` + the cancel closure |

| Reset Super Yap (Overview) | "Reset Super Yap…" → confirmation | deletes data folder + clears defaults + relaunches → onboarding | Cancel or a failed step names it and leaves the app running | `AppResetting` steps: deleteDataFolder, clearDefaults, relaunch, terminate |
| Uninstall Super Yap (Overview) | "Uninstall Super Yap…" → confirmation | deletes data + clears defaults + resets TCC rows + trashes the bundle, then quits | Cancel or a failed step names it and stays | `AppResetting` steps: deleteDataFolder, clearDefaults, resetPermissions, trashApp, terminate |

| One capture per consumer | `DictationCoordinator` owns `core.capture`; every other surface builds its own `AudioCaptureService` (onboarding's meter, Permissions › Test) | a second consumer's `start()` throws `AudioCaptureError.alreadyRunning` instead of silently sharing the stream | a meter's `stop()` can does not empty a running dictation |
| Engine configuration change | `.AVAudioEngineConfigurationChange` while recording (device switch, AirPods, sample-rate change) | the tap is reinstalled on the new format and the engine restarts; already-captured samples are kept | — |
| Dictation with no audio | press after ≥ 2 s of recording that captured 0 samples | error notice "No audio was captured" | "Too short" only for genuinely short presses |

| History row click | click anywhere on the row (or the copy icon) | copies the dictation; the row's secondary line flashes "Copied" (green) for 1.2 s | no indicator change — the pill is untouched | the 1.2 s timer runs on the injected clock |
