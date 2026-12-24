# UI Spec

> Mixed audience. Human summary, then normative spec. Follow Apple HIG:
> standard controls, SF Symbols, system fonts, vibrancy materials.
> Animation timings and state handovers live in `docs/ui-motion.md`.

Three surfaces: the **menu bar item** (always on, state-aware), the
**recording indicator** (appears only while dictating), and **the window**
(Overview · Settings · History · Practice tabs, decision 0008 as amended) — plus the **onboarding**
screen, which returns at every launch while a required permission is
missing (see `docs/permissions.md`).

UI copy rule: no em dashes (—) in user-facing strings. Use a period, a
comma, a colon, or ` · ` instead. `scripts/lint.sh` enforces it.

## Brand

- Public name: **Super Yap** (with a space). Bundle id stays
  `co.superloom.superyap`; Swift module/target stay `SuperYap`;
  `PRODUCT_NAME`/`CFBundleDisplayName`/window titles/user-facing copy are
  "Super Yap"; the app bundle is `Super Yap.app`.
- App icon: **flat** squircle (macOS 26 grid, 1024 canvas): one solid brand
  color — **Indigo `#4F46E5`** — with at most a 6 % vertical gradient, five
  white rounded **waveform bars** (heights 38/62/100/62/38 % of a 46 % tall
  box, gap = bar width). No specular, no rim, no bevel, no shadow in the
  asset.
- One glyph family across icon and menu bar; no `mic` SF Symbol anywhere in
  the brand.
- Rationale: `docs/decisions/0002-brand-name-and-icon.md`.

## Menu bar item (always present — the persistent UI)

The menu bar icon is the app's only always-visible element. It is **fixed,
not configurable** — there is no setting to hide it, and no always-on screen
overlay exists.

### Icon states

The idle and recording glyphs are `StatusMark`'s own five bars and two
trailing dots (18×16 pt, drawn template images): pointer entry runs one
short vertical bounce (~0.28 s); while listening the five bars dance in
place at ~24 fps with the dots holding still; Reduce Motion pins the
resting frame. Transcribing and attention keep the catalog glyphs:

| State | Icon |
|---|---|
| idle | template five-bars-two-dots mark |
| recording | template mark — the bars dance in place; static under reduced motion |
| transcribing | template bars with the middle three replaced by three clearly separated dots |
| attention (error/no-permission) | template bars + an 8 pt red badge with a white `!` at the top-right; auto-clears |

The mark is a template image with no explicit tint — the menu bar
renders it like every other icon. Animation must be subtle — a pulse or
small badge, not a flashing light.

### Menu (click on icon)

```
● Recording · 0:07            ← ONLY while recording / transcribing
───────────────────────────
Copy Last Transcript
Recent ▸
───────────────────────────
Settings
Floating Mic Button      Off  ← state as a trailing badge, click toggles
Launch at Login          Off  ← state as a trailing badge, click toggles
───────────────────────────
Quit Super Yap         ⌘Q
```

- The status line appears **only while recording or transcribing** — the
  idle menu starts directly with "Copy Last Transcript" (no status line, no
  leading separator). It is **non-interactive**, left-aligned, rendered in
  the disabled/tertiary text color with a small 6 px **grey** dot (never
  red). Text: `Recording · 0:07` / `Transcribing…`. The dot may pulse subtly
  while recording; the elapsed seconds update live.
- Everything trailing (▸, key equivalents, the On/Off word) sits at the far
  right as native menus do. "Floating Mic Button" and "Launch at Login" have
  no colon and no checkmark — the state is an `NSMenuItemBadge` (macOS 14+)
  reading `On` / `Off`.
  failed or went to the wrong window).
- Recent submenu items copy that utterance to the clipboard.
- "Settings" opens the window on the Settings tab. It is a plain title: no
  ellipsis, no key equivalent, and no item in this menu carries an `image`
  (macOS 26 decorates standard items itself; we set none).
- No history browser — the submenu is the whole history UI.

## The window (one window — Overview · Settings · History · Practice)

There is exactly **one** window. Tabs live in the title bar as four
selectable `NSToolbarItem`s (image + label) with
`window.toolbarStyle = .preference` — the System Settings look:
**Overview · Settings · History · Practice**, symbols `waveform.circle`,
`gearshape`, `clock.arrow.circlepath`, `mic` (decision 0008). `Settings` in the
menu opens this same window on the Settings tab. `⌘W` closes it; the app
lives on in the menu bar. Closing detaches the window's content, so
nothing in it (Style loops, symbol effects, the Practice mic meter) runs
while it is closed; Style loops also pause whenever the window is
minimized or covered. The toolbar is hidden while onboarding shows.

**Practice.** The mic meter runs only while the tab is up. The editor
is a normal multi-line box; a Return in it shows a small `return` +
"Return" marker under the box for 2 s and announces "Return pressed"
to VoiceOver.

**Start tab.** When the window opens without an explicit target —
launch, a Finder/Dock reopen of the running app
(`applicationShouldHandleReopen`), onboarding finishing — it shows
**Overview** when Microphone is granted, Accessibility trusted, and the
model installed, **Settings** otherwise. An explicit destination (menu
Settings, a status-bar item, an Open Settings button) always wins. No
selected-tab memory is persisted.

While the window is open the app shows a **Dock icon** (activation policy
`.regular`); it returns to `.accessory` when the window closes. The menu
bar item is unaffected.

### Shared components

- `PermissionRow` — a native permission row: `Label(title, systemImage:)`
  + secondary subtitle, trailing state (green `checkmark.circle.fill` +
  "Allowed" · an `Allow…` `.primaryAction` button · "Turned off in
  System Settings" + `Open System Settings` button); shared by
  Settings › Permissions and onboarding.
- `StatsSection` — the shared stats block (`LabeledContent` rows: Today,
  Last 7 days, All time — all word counts; monospaced digits); used on
  History.
- `KeyCapRow` — keycap glyphs; used only by the status strip and the
  Practice hint.
- `.primaryAction()` — the one prominent-button modifier:
  `.buttonStyle(.glassProminent)` on macOS 26+, `.borderedProminent`
  below it.

Opens at **640×520**, resizable with that as the minimum. Title bar text:
"Super Yap". Every tab is a `Form` with `.formStyle(.grouped)` and
`.toggleStyle(.switch)` — inset rounded sections on the window background.
Every tab scrolls so larger text scales instead of clipping.

**Status bar**: a 30 pt floating capsule whose items sit centred as a
group (not spread out). — `.safeAreaInset` at the
window bottom, inset 10 pt on the sides and below, so tab content
scrolls beneath it and the last row stays reachable. Glass
(`NSGlassEffectView` effect) on macOS 26+, a material capsule with
separator stroke and drop shadow below. Shared by all
tabs, `.bar` material, thin top separator. Only an item that needs
attention (amber) is clickable: a full-height block, 10 pt horizontal
padding, `Color.primary.opacity(0.08)` hover highlight animated 0.12 s,
pointing hand, opens Settings. Ready (green) and in-flight items are
plain status text: no hover, no pointer, no action. Three items, left to right, flush-left:

| Item | OK state | Missing state | Busy state |
|---|---|---|---|
| Microphone | `mic.fill` + "Microphone", green | `mic.fill` + "Microphone off", amber | — |
| Accessibility | `⌥ Space` keycaps (18 pt caps, green) | keycaps + "Accessibility off", amber | — |
| Model | "Parakeet v3", green | "No speech recognition model" / "Parakeet v3 needs repair" / "Parakeet v3 download failed" / "Parakeet v3 couldn't prepare", amber | "Downloading Parakeet v3 · NN%" (or no suffix while unmeasurable) / "Preparing Parakeet v3", secondary |

Missing states are amber, not red. Every item is clickable —
every item opens the Settings tab, where the section that owns its fix
lives (Permissions for mic/Accessibility, Speech recognition model for
the model). The keycaps come from the real shortcut
binding, rendered with the shared `KeyCapRow` component at 18 pt.

### Overview tab

Overview is the landing page — calm when everything works, a pointer to
Settings when it does not. One `Form`, `.formStyle(.grouped)`:

1. **Hero** · the 96 pt glass squircle holds the indigo app mark (five
   capsule bars and two dots). The mark pulses once in about one second
   when Overview becomes the selected tab in the visible, active window,
   then rests. Stop the pulse when the window or tab is no longer active.
   Keep the mark static under Reduce Motion and hidden from VoiceOver.
   Then show "Super Yap", "Version <version> (build <build>)", and the
   tagline.
2. **Status line** — its own section, one row combined for VoiceOver:
   - ready (every status-bar item green): green
     `checkmark.circle.fill` + "Great, everything is working."
   - getting ready (model downloading or preparing, nothing amber):
     secondary `arrow.down.circle` + the status strip's own model
     title ("Downloading Parakeet v3 · NN%" / "Preparing Parakeet v3",
     falling back to "Preparing <model>") + a bordered "Open
     Settings" button.
   - needs attention (any amber item): amber
     `exclamationmark.circle.fill` + "Something needs your
     attention." + "Open Settings" (`.primaryAction`).
   "Open Settings" opens the Settings tab.
3. **Privacy** — three `Label` rows: "Runs entirely on this Mac"
   (`lock.shield`) · "Audio and text aren't uploaded" (`wifi.slash`) ·
   "No account and no analytics" (`person.crop.circle.badge.xmark`).
4. **Show More** — a centered borderless `.controlSize(.small)` button
   toggling "Show More" / "Show Less"; collapsed on every window
   opening. Expanded it reveals, in order:
   - **Speech recognition** — Model, the model-specific privacy note
     below its name, Runs on, and Languages.
   - **This Mac** — Chip · Memory · macOS · Memory used · Disk used.
     The 2 s memory/disk refresh runs only while the tab is visible
     **and** Show More is expanded.
   - **Storage** — Models folder + Show in Finder; Recordings folder + Show in Finder (kept takes); the "Super Yap"
     row with Reset Super Yap… and Uninstall Super Yap….
   - **Limits** — Maximum dictation · Minimum dictation · Clipboard.
   - **Credits and licenses** — bold "Built by" and a linked
     "Superloom" on the leading side; a plain muted "MIT License"
     above the linked "GitHub" on the trailing side. One grouped row
     per model: the model's name and a plain muted license label on
     the same line, the optional conversion credit and the model-card
     and distribution links below (stacked vertically when they do
     not fit), then the one-time download note and the local
     "Open-source notices" button opening the bundled `NOTICE.txt`
     sheet (scrollable, selectable, keeps the license URL; "Notices
     are unavailable." fallback; Done). Nothing fetches on expand.

### Settings tab

One `Form` — every configurable thing plus the reset. Sections in
order:

1. **Speech recognition model** — one `ModelRowView` row (name · state
   subtitle — "About 480 MB · Not downloaded", "Downloading Parakeet
   v3 · 42%", "Preparing Parakeet v3", "Download
   failed. Try again.", "Model couldn't prepare. Try again.",
   "Ready", "Needs repair"); trailing native buttons
   (Download prominent, Cancel, Retry download, Retry preparation,
   Re-download, Delete, Repair; "Set
   Active" is not shown). Progress shows only while a transfer is
   measurable — an unmeasurable transfer and `.preparing` draw
   indeterminate bars, and preparing offers Cancel only while the
   install is still cancellable. The ready state shows green
   `checkmark.circle.fill` + "Ready". Footer: "Runs on
   this Mac's Neural Engine. Nothing to configure."
2. **Permissions** — the two `PermissionRow`s (Microphone ·
   Accessibility) with the AX relaunch hint; footer "Super Yap needs
   these to hear you and to type for you. It checks again when you come
   back to this window." A missing permission tints its row amber
   (`Color.orange.opacity(0.10)`); granted rows keep green "Allowed".
3. **Dictation** — `Shortcut` (a `KeyboardShortcuts.Recorder` field),
   `Sound on start and stop` (switch).
4. **Recording indicator position** — three visual cards in the
   System Settings Appearance idiom (16:10 thumbnail, 2.5 pt accent
   ring when selected, label below; VoiceOver "Placement, Top,
   selected"): Top / Bottom / Hidden, each a Mac screen silhouette
   (bezel, notch, wallpaper, menu bar, a faint window, the Dock) with a
   miniature pill under the menu bar or above the Dock; Hidden shows
   no pill and rings the menu-bar mark.
5. **Recording indicator style** — three visual cards: Live words /
   Waveform / Particles, each a looping recording of the real pill
   (`resources/indicator-previews/`, made by `scripts/capture-ui.sh`);
   Reduce Motion shows the still poster. The cards dim and disable
   while the placement is Hidden. Choices apply to the next dictation;
   Live words shows committed + in-flight text while listening,
   widened to 280 pt.
6. **General** — every switch has a gray caption line under its title:
   `Open at login` · `Esc cancels dictation` · `Press Return after
   pasting` (the clipboard caption carries the old footer text).
7. **Reset** — one right-aligned `.controlSize(.small)` "Reset to
   Default Settings…" button → alert "Reset settings to defaults?"
   ("Shortcut, recording indicator, waveform, sound, clipboard, and
   open at login go back to their defaults. Your model, permissions,
   and history stay.") with Reset (destructive) / Cancel. Reset removes
   the stored `indicatorPlacement`, `indicatorStyle`, `playsSounds`,
   `leaveTranscriptOnClipboard`, `launchAtLogin`, and `hotkeyShortcut`
   keys, then calls `hotkey.resetShortcut()` and
   `launchAtLogin.set(false)`; the model, permissions, history, and the
   onboarding record are untouched.

### History

Audio rows (`audio != nil`): `waveform` icon, "Not transcribed" (failed)
or "Recovered", `m:ss · relative` caption, and Transcribe / Show in
Finder / Delete actions — Transcribe retries via `transcribeKept`,
showing "Transcribing…", a green "Transcribed" flash on success, or
"Transcribe failed" on error.

### History tab

The shared `StatsSection`, then "Recent (last 10)": every stored
dictation, most recent first — text up to 3 lines, `relative time ·
N words`, a Copy icon button (`doc.on.doc`, borderless, help "Copy",
pointing hand). Footer: "Super Yap keeps only your last 10 dictations,
on this Mac." Empty state: "Nothing dictated yet."

Values (0.5 s, 60 min, model names, paths) are interpolated from the
constants in `dictation/`, `catalog/`, and `store/` so the text cannot
drift from the code.

## Onboarding

Before onboarding or the window, the installed app may show a
once-per-version native alert (`CleanUpgradeLaunch`, before any store
opens): "Update
Super Yap" offers **Keep My Data** (default) or **Clean Upgrade** —
the latter asks once more before it deletes. No setting for it.

Shown at launch whenever Microphone or Accessibility is missing — not only
on first run. Window title "Set up Super Yap". Header: 64 pt icon, "Set
up Super Yap", subtitle "Two permissions and one speech recognition
model, then you're dictating." Three numbered step rows in one grouped
section:

1. **Microphone** — "So Super Yap can hear you."
2. **Accessibility** — "So Super Yap can type at your cursor."
3. **Speech recognition model** — "Parakeet v3, 480 MB, runs on this
   Mac"; trailing `Download` → progress + `Cancel` → "Ready". The
   download keeps running if the user continues/skips.

Footer: left **Skip for now** with a small ⓘ icon that opens a popover;
right **Continue** (`.primaryAction`), enabled once both permissions
are granted and the model is Ready. Skip is session-only:
onboarding returns at the next launch while anything is still missing. The screen
leaves only on an explicit Continue or Skip — a grant landing mid-flow
does not dismiss it — and the window lands on the start tab afterwards
(Overview when everything is ready, else Settings).
Closing the window during onboarding quits the app (there is no menu
bar to live in yet); the menu bar item appears when onboarding is
dismissed, or at launch when it is not needed. Full spec:
`docs/permissions.md`.

## The indicator (recording indicator — dictation-only)

An `NSPanel` — borderless, `.nonactivatingPanel`, `level = .statusBar`,
`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`,
`isMovableByWindowBackground = false`, `ignoresMouseEvents` except explicit
hit regions.

**The indicator exists only during a dictation.** There is no resting dot, no
always-on bar, no idle presence on screen by default. When you are not
dictating there is nothing — the menu bar icon carries the persistent state
instead. The indicator appears when recording starts, and springs away
shortly after the result. One opt-in exception: the Floating Mic Button
(see below) places a launcher dot at the indicator's band center while
idle — off by default, and `hidden` placement always wins.

### Visibility setting (three options)

| Option | Behavior |
|---|---|
| Top | indicator anchors top-center of the focused screen, 8 pt from edge |
| Bottom | indicator anchors bottom-center, 8 pt from edge (default) |
| Hidden | indicator never appears; menu bar icon is the only feedback |

The placement control shows a **small visual preview** per option (a tiny
screen-edge illustration with the capsule in place — rendered in SwiftUI, not
a screenshot asset) so the choice is self-explanatory.

### Geometry & material

The **dock** is **216 pt wide × 34 pt tall** in every state — the
  pill never resizes on a hotkey press or on hover. A two-line
  `error` is **60 pt** tall (the band grows, same width).
  Anchored top/bottom, 8 pt from the screen edge — the **band** centers
  on the screen, so the icon tile sits off-center to the left. Every
  element centers on the axis y = 17 (`DockLayout` owns the geometry).
  Reduce Transparency swaps the glass for the frosted surface
  (`GlassPolicy`, decision D11).
- **Icon tile**: a 26×26 glass squircle (radius 9) at x 0…26, *outside*
  the band, holding the 16 pt frontmost-app icon at (5, 9). Its 26 pt
  span matches the band's so the two read as one row.
- **Glass band**: x 30…216, y 4…30, corner radius 13 — the glass
  surface everything inside listening lives on.
- Material: **untinted `NSGlassEffectView` `.regular`** on macOS 26+
  (`effectIsInteractive` on 27+) on both the tile and the band, no tint
  and no glow view. Below macOS 26 and under Reduce Transparency (or
  the sample's "Fallback material" switch), `FrostedSurface`: a plain
  `NSVisualEffectView` `.hudWindow` masked to the same radius, no
  border or highlight of its own, so it reads like the inactive glass
  (macOS 14–25 on Apple Silicon). The band ends 2 pt inside the window
  edge so the glass rim never clips, and no window shadow so the union
  silhouette never gets a stray rim. The pill is a non-activating
  panel, so the glass renders its inactive look — the sample's "Key
  window" switch previews the active look for comparison.

### Contents while listening (left→right)

1. **Frontmost-app icon 16 pt** — inside the floating glass tile; the
   app that will receive the paste, live during recording.
2. **Tail** (voice history, ~3.6 s visible): occupies x 36…156, newest
   bars emerging from the head dot, scrolling right → left *into* the
   icon at ~33 pt/s (120 ms slots × 4 pt pitch — slow enough to follow
   the wave shape, with enough gap that bars read as separate marks,
   not one bold line). `IndicatorStyle` (Live words default) picks
   what fills the zone: **Live words** — the live transcript (see
   "Live transcript preview"); **Waveform** — mirrored 2 pt bars, height `1 + level·10`,
   color cooling `rgba(199−57k, 200−60k, 255−15k)` and fading
   100 % → 12 % with age k, silent slots as 1 px axis dots;
   **Particles** — 3 dots per slot (r 0.5–1.4) scattered ±`level·7`
   around the axis, same cooling ramp. See `docs/ui-motion.md` "Tail".
3. **Head**: glowing dot at x 160 — the mic point the tail pours out
   of — radius `2.0 + level·3.5` plus a slow 1.8 s breathing swell so
   it pulses gently even at silence, core `#C7C8FF` + indigo halo
   (40 %). The head stays fully visible on hover.
4. **Timer** `0:04` — centered at x 190, monospaced digits 12 pt,
   near-white (`white 0.95`) like the rest of the chrome.
5. **Hover only**: two bare white glyphs fade in — **cancel** ✕ over
   the app icon inside the icon tile (the icon steps out while the
   pointer is over the pill) and **stop** ■ in the band's left cap at
   x 30…56, both in the same 8×8 box. The timer and head stay fully
   visible; the tail/preview left edge eases from x 36 to x 60 so
   nothing draws under the controls. Each control sits on a resting
   tint (`white 0.10`) so it reads as clickable, and brightens to
   `white 0.22` under the pointer, the way macOS 26 toolbar buttons
   do. Both tints are 22 pt, 2 pt inside the slot: a rounded square
   (radius 7) in the tile for ×, a circle for ■. Tooltips "Stop" / "Cancel"
   are native `toolTip`s — standard AppKit dwell + placement.

#### Adding a hover control

Hover controls are slots: `BandGlyphButton(highlight:glyph:description:)`
draws its glyph in the shared 8×8 box, tracks its own hot state, and
tints its slot `white 0.20`. To add one, create the button, append it
to `IndicatorPanel.bandControls` in slot order, and wire
`target/action`. `DockLayout.controlZone(index:)` frames each slot —
index 0 fills the band's 26 pt left cap, further slots tile right at a
24 pt pitch — and `hoverLeftEdge(controlCount:)` moves the tail edge
automatically. Use `.circle` for band slots, `.tile` for the icon
tile.

### Live transcript preview

While Style is `Live words` (Settings › Recording indicator) and the
dictation session is live, the tail zone is a transcript
marquee from the start: committed words render solid near-white, in-flight words
render dimmed and slightly slanted. Newest text stays pinned at the
right beside the head dot and slides left; the dock widens from 216
to 280 pt so the text has room. The icon tile, head, timer, and hover
controls are unchanged. One plain space separates the two tones.

**Quiet line** (`PreviewTape`, drawn by `PreviewTapeView`: each text
run is rendered once into a layer and each gap is a replicated dot
strip, so frames only move layers and the tape glides at sub-pixel
precision): silence draws as a dull dotted line
(the waveform's silent-slot dots, 4 pt pitch, cool tint at 50 %) on
the same tape as the words. The session opens with the zone already
full of line, moving left at the tail's 33 pt/s; the first words land
at the head and push it off. After 3 s without a new word the line
grows again from the head at 33 pt/s, carrying the text left; the next
word freezes that stretch between the two phrases and it scrolls away
with them. Under hover the tape's left edge eases to x 60 on the same
progress as the tail and control tints, so words never sit under the
controls mid-fade. The feed is `ParakeetPreview` — a decode-ahead
session that re-transcribes a rolling window of the take every half
second of new audio. Each decode lands as word timings anchored to
absolute audio time; `RollingTranscript` commits a word once three
consecutive hypotheses place the same word at the same start and it
ends at least 1 s before the window edge (`committed` only grows,
`interim` carries the still-volatile tail). The window spans at most
14 s with 4 s of left context behind the committed frontier; words
about to slide out force-commit, and ending the take runs no settle
decode. The pasted text always comes from the final `transcribe`,
never from the preview. A frame updates both words and their dotted
gap; a transcript revision does not re-layout the pill.


### Result and notice states

Glyph + label centered in the band (x 123): "Transcribing" shows the
word plus three dots animating in sequence (the ellipsis is the
animation — no spinner). `pasted`/`copied`: green check + label.
`tooShort`/`error`: the amber notice — the message centers in the
band, measured as rendered: one line stays at 34 pt, a wrapping
message grows the band to 60 pt (the rendered text itself decides,
not a length guess). The × lives in the icon tile as a labeled
"Dismiss notice" button in place of the app icon, with no in-band
status glyph; the label is passive so a body click also dismisses.
`noPermission` is a single line: amber "Copied · press ⌘V" left, an
"Open Settings" button right, and the whole dock clicks through to
Settings › Permissions.

### Floating Mic Button

An opt-in launcher at the band's center — a 5 pt indigo core inside a
faint 9 pt ring — sits where the pill's middle lands while idle. On
hover a 26 pt circular segment of the band itself grows around the same
center (same surface, the control slots' exact inset hot tint drawn by
`BandGlyphButton.drawHighlight`, a 13 pt `mic.fill` inside, the ring's
stroke fading out as the surface lands; the panel never takes key or
main status). A click calls `DictationCoordinator.requestStart()` — the
same gating path a hotkey press takes, no synthesized key events — and
the rendered mic circle unfolds into the pill while the white glyph
fades inside the first ~35 ms; when the pill exits it folds back into
the dot, the app tile fading in and out on its own clock. Toggled by
the menu's "Floating Mic Button" On/Off badge and the same switch in
Settings › Recording indicator position, persisted as
`showsFloatingMicButton` (default off; `hidden` placement always wins).
A repeated click while a take is starting or listening is a no-op — it
never stops or restarts the take.

### State machine

```
hidden ──hotkey──▶ start (spring-in, listening layout) ──────────▶ listening
                                          │ hotkey / stop        (waveform)
                                          ▼
                                    working ("Transcribing", min 200 ms)
                                          │ inserted
                                          ▼
                                    pasted ("Pasted · 3 words" ✓) ──1.2 s──▶ spring-out → hidden
                                          │
                                    copied / too_short / error /
                                    no_permission (timed, see table)
```

### State visuals and timings

Timings are **fixed constants** owned by `DictationCoordinator` and injected
into tests via `TestClock`. They are tuned values and must not be changed casually.

| State | Contents | Leaves after |
|---|---|---|
| start | dock springs in showing the listening layout immediately (icon tile, tail, head, timer) | → listening |
| listening | icon tile (follows the frontmost app live) + tail + head + timer; hover reveals × over the app icon and ■ in the left cap on resting tints | user stops |
| working | "Transcribing" + the three animated dots | result, but visible at least 200 ms (no flicker on fast engines) |
| pasted | green check + "Pasted · 3 words" | 1 200 ms → hidden; **the countdown is absolute — hover does not pause it**, leaving resumes it |
| copied | green check + "Copied · press ⌘V" (paste failed but clipboard set) | 2 400 ms |
| too_short | amber notice "Too short" — tile × dismisses | 1 400 ms |
| error | amber notice: the reason, one or two measured lines — tile × dismisses | 1 500 ms |
| no_permission | amber "Copied · press ⌘V" + "Open Settings" button, one line at 216×34; the whole dock opens Settings › Permissions | 30 s (needs the user; a click opens Settings, a hotkey dismisses + starts a new dictation) |
| cancelled (esc / ×) | nothing shown | immediate spring-out |

Width: **216 pt in every state** — the pill never resizes on a hotkey
press or on hover; the stop/cancel glyphs fade in inside the fixed
frame. Height: 34 pt single-line — including `noPermission` — and a
two-line `error` (the band grows to match, one glass surface). No hint
text is rendered anywhere in the pill.

### Animation

- One spring for everything: **response 0.34 s, bounce 0.22**
  (`.spring(duration: 0.34, bounce: 0.22)` in SwiftUI). Width, height,
  corner radius, icon position/scale, and control-cluster width all animate
  with it — the capsule grows out of and back into the screen edge.
- `NSWorkspace.accessibilityDisplayShouldReduceMotion` → crossfade only,
  springs snap to target.
- Tail and state transitions update at display rate
  (`CADisplayLink`/SwiftUI animation), not a timer. Timer label updates
  once per second. `prefers-reduced-motion`: the tail stops scrolling
  and the head stops pulsing — static, level-driven drawing at ~4 Hz.

## DMG window

Volume "Super Yap". Finder window 600×400 at (200,120), icon view,
**96 pt** icons, no toolbar/status bar/sidebar. Background PNG at 600×400
(+ @2x): brand color at ~12 % opacity over white; app icon at (150, 190);
Applications alias at (450, 190) sitting on a **drop target** — a 120×120
rounded-12 box with a 1.5 pt dashed `rgba(0,0,0,.18)` border and 4 % dark
fill, centered under the alias; a single clean curved arrow from the app to
the box whose head follows the curve's tangent (stroke 2.5 pt
`rgba(0,0,0,.28)`, round caps); caption "Drag Super Yap to Applications"
13 pt secondary at y≈330. Rendered by a Swift CoreGraphics script (no
external tool).
