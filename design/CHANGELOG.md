# Design changelog

Dated entries, newest first. Approved UI is recorded here after sample
review (`docs/ui-prototype.md` "Change process").

## 2026-12-24 · Overview build label

- Overview labels the build number: `Version 1.0.7 (build 8)`. The native
  capture set is the website handoff; the historical HTML prototype is
  retired.
## 2026-12-24 · Website capture set

- The window shots refreshed from the native release captures: neutral
  sample fixtures and the version reported by the built app (1.0.6).
  The expanded Overview scrolls to Speech recognition and the indicator
  Settings shot keeps the placement and style rows together.

## 2026-12-23 · Overview model credits

- Approved in the native sample: a muted model license aligns with
  the model heading on the trailing side. The two links stay below
  on the leading side. The privacy note sits under Parakeet v3.

## 2026-12-22 · Overview credits footer (sample, pending review)

- Sample only, pending approval: the hero has no credit line. The
  final Credits and licenses section after Limits pairs a Superloom
  build link on the left with plain MIT License text above the GitHub
  link on the right. Each model has one row headed by its name, with
  its conversion credit, model card and distribution links, and a
  muted license label. The license URL stays in the bundled notices.
  Compare the trailing license beside the links and beside the model
  heading (`-creditsLicenseByTitle`). The model row carries its own
  privacy note. Credits keeps the one-time download note and notices
  sheet. The shipped layout is unchanged.
- The sample's secure-input preview shows the past-tense result
  ("Secure Input blocked paste · press ⌘V") — the shipped notice
  keeps the live-condition wording.
- No tracked snapshots replaced.

## 2026-12-07 · Live words frame handoff

- Approved in the native Release sample: `-capture live-words-opening`
  shows the quiet line moving from open, then the first two-tone
  phrases arriving with their gap — same visual design, staged text
  now lands on one display frame instead of a mid-cycle redraw.
- No still captures re-rendered: layout and the tape's look are
  unchanged.

## 2026-12-05 · Overview waveform replay

- Approved in the native sample: one brief waveform pulse when
  returning to the active Overview tab. The mark rests after about one
  second and stays still with Reduce Motion.
- No still capture changes: layout and resting mark are unchanged.

## 2026-11-24 · Notice pill prototype (sample only, proposal)

- Native-sample prototype of a revised error-notice layout, compiled
  only under `SY_SAMPLE`: the amber message centers and wraps inside
  the band (34 pt one line, 60 pt two), and the × moves into the 26 pt
  icon tile as a labeled "Dismiss notice" button, replacing the app
  icon. No in-band status glyph.
- Scope: sample builds only. Production keeps the shipped result band
  (in-band glyph + message) pending founder review; `shots/` unchanged
  until approval.
- Docs workflow cleanup: `docs/principles/documentation.md` now states
  the sample-first order, `docs/ui-prototype.md` marks the HTML page a
  historical reference, and this page carries a matching notice.

## 2026-11-24 · Paste-target notices + privacy row

- New pill error copy: "Paste target changed. Copy the text from
  History." (captured destination no longer frontmost at insert — the
  paste is refused before the clipboard is touched) and "Couldn't send
  paste. Copy the text from History." Both wrap to two lines inside the
  60 pt error band; verified with the sample's scripted `target-changed`
  capture and the controls' "Paste target changed" pill action, plus the
  "Paste target changed" window-state preset.
- Fixed the error band's wrap check (it compared against the retired
  56 pt height, so long error messages clipped at one line).
- Overview privacy row reworded: "Audio and text aren't uploaded" (the
  model download does use the network).
- `shots/` unchanged — the notice uses the shipped error band.

## 2026-11-24 · Overview attribution + notices

- Speech recognition section (Show More) gained Model source
  (NVIDIA Parakeet TDT 0.6B v3, Core ML by FluidInference), Download
  host (Hugging Face), a secondary internet/locality callout, three
  named external links (NVIDIA model card · Core ML download on
  Hugging Face · CC BY 4.0 model license), and the local
  Open-source notices button opening the bundled NOTICE.txt sheet.
- Reviewed via offscreen snapshots (flat glass, layout truth only):
  `shots/window-overview-expanded.png`,
  `shots/window-notices.png`. The collapsed `window-overview.png` is
  unchanged and was not recaptured.
- Also reviewed: model-row copy fix — "About 480 MB" now only
  prefixes states that offer Download/Retry; preparing and Ready
  show the bare status. Onboarding ready badge reads "Ready".

## 2026-11-12 · Super Yap

- Brand: Super Yap. The mark is five uneven waveform bars trailing into
  two dots, voice turning into the quiet line the pill draws between
  phrases; Icon Composer glass on indigo (decision 0002). The menu bar
  uses the same bar glyph as a template image.
- Recording pill: one design at 34 pt on untinted system glass, frosted
  fallback below macOS 26. × sits over the app icon in the tile, ■ sits
  in the band's left cap; hover controls are slots (`bandControls`).
- Window idiom: one window, grouped forms, Overview · Settings ·
  History · Practice tabs; the menu bar icon is the always-on UI.

## 2026-11-24 · Approved notice + onboarding alignment (plan 013 WP1)

- **Notice pill shipped**: the reviewed notice layout moved from the
  sample into production — the amber message centers in the band and
  the *rendered* text decides the height (one line 34 pt, two lines
  60 pt). The × sits in the icon tile as a labeled "Dismiss notice"
  button in place of the app icon; no in-band status glyph, and the
  passive label lets a body click dismiss too. Approved earlier in
  the native sample; `scripts/capture-ui.sh` shots
  `pill-short-error.png` + `pill-target-changed.png` copied into
  `shots/`. Older `pill-error.png`/`pill-too-short.png` predate the
  notice and refresh with the next stills pass.
- **Onboarding aligned**: step numbers 1·2·3 and the row icons share
  one neutral 22×22 top slot (`.secondary` everywhere — state colour
  stays on the Allowed/Ready badge), so a wrapped subtitle no longer
  knocks number and icon off their midline. Verified in the native
  sample's onboarding replay.
- **Sample-only under review (not shipped)**: plan 013 WP2/WP3 — a
  five-bars-and-dots menu mark with a one-shot hover ripple, and an
  opt-in desktop mic dot that reveals a glass mic on hover and starts
  a take on click through the sample's own hotkey seam. Both live
  behind `SY_SAMPLE` / sample files only; the production menu icon,
  menu, and idle desktop are unchanged.

## 2026-11-24 · Second sample pass — mark bounce + morphing launcher (plan 013)

- **Menu mark, vertical bounce**: the pointer-entry motion is now an
  up/down bounce — one shared envelope scaled per bar (~0.28 s), the
  tall middle bars travelling furthest — replacing the left-to-right
  ripple. The mark stays the brand's five bars + two dots at 18×16.
- **Recording ring in the menu**: recording shows a fixed 4.5 pt core
  inside a concentric ring that breathes ±1 pt over ~0.7 s, tinted
  system green; Reduce Motion pins the neutral ring.
- **Floating Mic Button naming**: the menu item shows a trailing
  On/Off badge (Launch-at-Login style, no checkmark) and the same
  toggle sits in Settings › Recording indicator position — one
  boolean across menu, Settings, and sample controls.
- **Dot as the pill's head**: the resting launcher moved to the
  waveform head's screen position — a 5 pt indigo core inside a
  faint 9 pt ring with a real gap. Hover grows the pill's 26 pt
  glass circle (scale + fade, reversible mid-flight, 0.11 s).
- **Connected unfold/fold**: a take grows the dock's `CAShapeLayer`
  mask from the dot's footprint to the full capsule in 0.16 s; the
  exit folds the clip back to the dot at the same head anchor —
  same shape both ways, no travel and no fade between two separate
  objects. Theme-ink markers hold the dot's look at the small end;
  the launcher returns on the fold's actual completion. Reduce
  Motion snaps the same endpoints.

## 2026-11-24 · Third sample pass — centered morph + dancing mark (plan 013)

- **Menu mark keeps dancing while listening**: the recording glyph
  is the same five bars waving in place (per-bar phase and
  amplitude, ~0.75 s cycle) — the concentric-ring design is out.
- **Launcher sits at the band's center**: the resting dot moved
  from the waveform head to the band's geometric middle, so the
  reveal and the morph expand as two equal halves with no lateral
  travel.
- **Centered hover reveal**: the mic circle grows through a
  centered `CAShapeLayer` mask in exact sync with the ring (0.14 s)
  — no view scaling, no crossfaded second origin. The revealed
  circle is a true 26 pt segment of the band carrying the control
  slots' exact inset hot tint (the shared `BandGlyphButton`
  highlight call, no decorative stroke); the ring's stroke fades
  out as the surface lands and the mic glyph lands late.
- **Centered unfold/fold**: the band's clip grows from the seed to
  the band capsule and back (~0.19 s) around the same center; the
  app tile fades in and out on its own clock, never scaling or
  travelling. A revealed seed is the band surface itself under the
  clip — only a mic-glyph stand-in bridges the first ~35 ms — and
  dot ink bridges the small end without a white flash. Reduce
  Motion snaps the same endpoints.
- Still sample-only behind `SY_SAMPLE` — production menu, pill, and
  idle desktop are unchanged; no preference is persisted.

## 2026-11-24 · Production promotion — menu mark + Floating Mic Button (plan 013)

- **Approved and shipped**: the third-pass design promoted from the
  sample into production — the sample-only `SY_SAMPLE` boundaries are
  gone; `SampleDesktopMic`/`SamplePillMorph`/`SampleStatusMark` moved
  to shared sources as `FloatingMicButton`/`PillMorph`/`StatusMark`.
- **Persisted setting**: `showsFloatingMicButton` (default off) is the
  one boolean across the menu's On/Off badge, the Settings row, and the
  launcher — stored via `SettingsService` (now `@Observable`; the two
  computed accessors `indicatorPlacement` + `showsFloatingMicButton`
  carry explicit `access`/`withMutation` so bound surfaces invalidate).
- **Direct start**: the click calls `DictationCoordinator.requestStart()`
  — the same idle-gated preflight a hotkey press takes, no synthesized
  key events; the in-flight guard moved ahead of Escape-monitor
  enabling so a duplicate start is non-mutating.
- **Menu mark**: `StatusMark` owns the idle five-bars-two-dots glyph,
  the one-shot hover bounce, and the 24 fps listening dance for every
  state machine path — recording keeps `contentTintColor = nil` so the
  template image renders the menu bar's own tint (the black-bars fix).
- **Morph**: the unfold/fold, independent tile fade, centered reveal,
  and Reduce Motion snapping ship unchanged; the panel's dock is the
  two `PillContentGroup` wrappers on both builds.
- **Lifecycle**: the launcher starts when the menu bar installs (after
  onboarding) and `applicationWillTerminate` stops it, the indicator,
  and the status item.
