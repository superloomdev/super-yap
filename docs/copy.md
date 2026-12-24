# Copy and terminology

Every user-facing string follows this file. A change to a visible string
updates this table in the same commit. No em dashes in UI strings: use a
period, comma, colon, or ` · `.

## Glossary

| Term | Use | Never |
|---|---|---|
| speech recognition model | section header, onboarding step, sentences | "model" alone in a header, "transcription model" |
| Parakeet v3 | the model's name in rows and the status strip | "Parakeet" without version |
| shortcut | the key combination that starts and stops dictation | "hotkey" in the UI (code may keep `hotkey`) |
| Allowed / Not allowed / Turned off | permission state | "Granted", "Needed", "Denied" |
| Open at login | the login item toggle (Apple's System Settings wording) | "Launch at login" |
| dictation | one recording turned into text | "utterance" in the UI |
| Recording indicator | the pill | "pill" in the UI |

## Window

| Place | String |
|---|---|
| Tabs | Overview · Settings · History · Practice |
| Overview sections | Hero · status line · Privacy · Show More (Speech recognition · This Mac · Storage · Limits · Credits and licenses — see credits rows below) |
| Settings sections | Speech recognition model · Permissions · Dictation · Recording indicator position · Recording indicator style · General · Reset |
| Overview status, ready | Great, everything is working. |
| Overview status, getting ready | the status strip's model title ("Downloading Parakeet v3 · 42%", "Preparing Parakeet v3", a failure title) · button: Open Settings |
| Overview status, needs attention | Something needs your attention. · button: Open Settings |
| Show More toggle | Show More · Show Less |
| Overview credits | Muted "CC BY 4.0 license" on the trailing edge of the model group. "Downloading the model requires a one-time internet connection." |
| Overview speech recognition | Parakeet v3: "Audio and transcription stay on this Mac." |
| Reset to Default Settings | button: Reset to Default Settings… — "Reset settings to defaults?" · "Shortcut, recording indicator, waveform, sound, clipboard, and open at login go back to their defaults. Your model, permissions, and history stay." · Reset / Cancel |
| Dictation rows | Shortcut (keycaps + Change; recorder while editing, Cancel returns) · Sound on start and stop ("A soft sound when the mic starts hearing you and when you stop.") |
| Recording indicator sections | "Recording indicator position" (cards Top / Bottom / Hidden) · "Recording indicator style" (cards Live words / Waveform / Particles, dimmed when Hidden) |
| Stats rows | Today · Last 7 days · All time |
| History sections | Stats · Recent (last 10) |
| History footer | Super Yap keeps only your last 10 dictations, on this Mac. |
| History empty | Nothing dictated yet. |
| History row | `<text>` · `<relative time> · <n> words` · Copy (icon, help "Copy") |

## Speech recognition model

| State | Subtitle | Buttons |
|---|---|---|
| not downloaded | About 480 MB · Not downloaded | Download |
| download checking | Downloading Parakeet v3 | Cancel |
| downloading | Downloading Parakeet v3 · 42% | Cancel |
| preparing | Preparing Parakeet v3 | none (install finishing: Cancel) |
| download failed | About 480 MB · Download failed. Try again. | Retry download |
| preparation failed | About 480 MB · Model couldn't prepare. Try again. | Retry preparation, Re-download, Delete |
| ready | Ready | Re-download, Delete |
| needs repair | Needs repair | Repair |
| footer | Runs on this Mac's Neural Engine. Nothing to configure. | |

## Permissions

| Place | String |
|---|---|
| Section header | Permissions |
| Section footer | Super Yap needs these to hear you and to type for you. It checks again when you come back to this window. |
| Microphone row | Microphone · Hears you while you dictate. |
| Accessibility row | Accessibility · Types the text at your cursor, and lets Esc cancel. |
| Allowed | Allowed (green `checkmark.circle.fill`) |
| Not allowed | button: Allow… |
| Turned off | Turned off in System Settings · button: Open System Settings |
| Waiting hint | Switched it on in System Settings? It updates here in a second. |

## Onboarding

| Place | String |
|---|---|
| Title | Set up Super Yap |
| Subtitle | Two permissions and one speech recognition model, then you're dictating. |
| Step 1 | Microphone · So Super Yap can hear you. |
| Step 2 | Accessibility · So Super Yap can type at your cursor. |
| Step 3 | Speech recognition model · Parakeet v3, 480 MB, runs on this Mac. |
| Practice | Practice · Microphone level · Press [⌥] + [Space], say something, press again — the text lands below. A Return in the box shows a small "Return" marker for 2 s. |
| Footer | Skip for now · Continue |

## Upgrade alerts

Native NSAlerts on the first launch of an installed copy over existing
data, asked once per version — no new UI assets.

| Alert | Strings |
|---|---|
| Update Super Yap | "Keep your data, or start with default settings. Clean Upgrade keeps your downloaded speech model and word counts, and removes recent transcripts, saved recordings, settings, and shortcuts." · buttons "Keep My Data" (default), "Clean Upgrade…", "Quit" (Escape) |
| Clean Upgrade? | "Super Yap will keep Parakeet and your word counts. It will delete recent transcripts and recoverable audio, reset settings and shortcuts, turn off Open at Login, and ask for Microphone and Accessibility access again. This cannot be undone." · buttons "Go Back" (default), "Clean Upgrade" (destructive, no key equivalent) |
| Quit the other copy of Super Yap | "Another copy is still running. Quit it from its menu bar, then reopen Super Yap from Applications." · button "Quit" |
| Couldn't finish Clean Upgrade | "Some cleanup steps may have run. Quit, then reopen Super Yap to try again. Escape or Quit won't erase any more data." · button "Quit" |
| Allow access again | "Allow Microphone and Accessibility when Super Yap asks. If Accessibility looks on but Super Yap says Not allowed, remove the old Super Yap entry in System Settings. Add the copy in Applications and turn access on." · button "Continue" |

## Status strip

| State | String |
|---|---|
| shortcut | [⌥] + [Space] |
| microphone off | Microphone off |
| accessibility off | Accessibility off |
| model missing | No speech recognition model |
| model downloading | Downloading Parakeet v3 · 42% |
| model preparing | Preparing Parakeet v3 |
| model download failed | Parakeet v3 download failed |
| model preparation failed | Parakeet v3 couldn't prepare |
| model needs repair | Parakeet v3 needs repair |
| model ready | Parakeet v3 |

## Recording indicator

Messages never end with a period.

| State | String |
|---|---|
| pasted | Pasted · `<n>` words |
| copied | Copied · press ⌘V |
| too short | Too short |
| no permission, line | Copied · press ⌘V · button "Open Settings" (opens Settings › Permissions; the whole dock clicks through) |
| transcribing | Transcribing |
| error, blocked press | Model is downloading / Preparing speech recognition / Open Settings to download the speech recognition model / Open Settings to retry the model download / Open Settings to retry model preparation / Open Settings to repair the model / Allow Accessibility in Settings to dictate |
| error, at stop | Paste target changed. Copy the text from History. / Couldn't send paste. Copy the text from History. / No microphone input device. Check Sound settings. |
| hover control tooltips | Stop · Cancel |
| notice tile tooltip + accessibility label | Dismiss notice |

| menu item + Settings switch | Floating Mic Button (menu state as a trailing On/Off badge) |
| floating mic Settings caption | Show a small button at the recording indicator's position. Click it to dictate. |
| launcher dot tooltip + accessibility label | Start dictation |

## Overview

| Row | Value |
|---|---|
| Memory used | `<n> MB` · the speech recognition model runs on the Neural Engine |
| Disk used | `<n> MB` |

## Typography

- Values and labels stay regular — no italics on section headers, footers, buttons or numbers.
- Qualifiers and explanations are italic + secondary: the "Memory used" qualifier sits on its own line under the value; the How it works sentences (Hotkey, Maximum dictation, Clipboard, Runs on, Security) and the privacy tag captions.
- File paths are monospaced `.callout`, secondary, middle-truncated, selectable: Models folder, the data folder in Uninstall.
- Links (GitHub) use `Link` in the accent colour.

| History header action | Recent · Clear History — "Clear history?" · "Removes your recent dictations. Stats are kept." · Clear History / Cancel · footer "We only keep the last 10 dictations." |
| Overview Storage | "Reset Super Yap…" — "Reset Super Yap?" · "Deletes your settings, history, stats and the speech recognition model, then restarts Super Yap as new. The app stays installed." · Reset/Cancel · "Uninstall Super Yap…" — "Uninstall Super Yap?" · "Deletes all its data, moves Super Yap to the Trash and quits." · Uninstall/Cancel |
| Overview | Glass waveform mark · Super Yap · `Version <version> (build <build>)` · "Private dictation for your Mac" · status · Privacy · Show More. See the Overview rows above for credits and model copy. |
| Stats header action | Reset · confirm "Reset stats?" — "Sets Today, Last 7 days and All time back to zero. History is kept." — Reset Stats / Cancel |

| Onboarding Accessibility why | So Super Yap can type at your cursor. |

| Menu status line | Ready · Recording · 0:07 · Transcribing… — first item, disabled grey |
| History row | click or the copy icon copies the dictation; the secondary line shows "Copied" (green) for 1.2 s |
| Speech recognition model | Ready: green `Ready` + "…" menu (Re-download, Delete); not downloaded: Download; transfer: progress (or indeterminate) + Cancel; preparing: indeterminate, no Cancel; download failed: Retry download; preparation failed: Retry preparation, Re-download, Delete; needs repair: red `Needs repair` + Repair + "…" menu |
