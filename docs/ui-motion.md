# Motion & micro-handover guide

> Agent-facing. How every animated surface hands one state to the next,
> and the render discipline behind it. Update this file in the same
> commit as any change to these timings or handovers.

## 1. Principles

- One render owner per surface — the view model decides *what*, the
  view/panel decides *how*.
- Render at display rate, not at data rate. Data pushes set targets;
  a display link or animation context integrates to them.
- Animate only when a target changes. Never restart an in-flight
  animation for an unrelated update.
- Freeze content during an exit animation — the last visible content
  stays until the surface is gone.
- Subviews move in the same transaction as their container (one
  `NSAnimationContext` group / one SwiftUI `animation` value).
- Hover never blocks an exit forever — deadlines are absolute.
- Every clickable shows the pointing-hand cursor and a hover
  affordance.
- Reduced motion = crossfade only. No springs, no travel, no orb
  morph.
- Entrance = orb morph: a circle at the band's center expands on both
  sides into the pill (~0.18 s mask morph + 0.12 s fade). Recording
  and level ingest are unaffected — speech during the morph still
  lands in the tail and live preview.

## 2. Durations

| What | Value | Where |
|---|---|---|
| Spring (pill in/out, hover controls) | 0.34 s, bounce 0.22 | IndicatorPanel |
| Crossfade (state swap) | 0.25 s | window onboarding ↔ tabs, pill content |
| Tab content | 0.15 s opacity | MainWindowView |
| Hover highlight | 0.12 s | status bar, pointing hand |
| Tail slot | 120 ms per bar (~3.6 s of tail), latency 0.12 s | WaveformModel |
| Hover → native `toolTip` | system dwell | AppKit |
| Transcribing dot pulse | 1.05 s cycle, 0.18 s stagger | TranscribingDotsView |
| Level sample | 10 ms block, level = √(peak) | LevelMeter |
| Menu glyph frame | 0.2 s per frame, ping-pong 0,1,2,3,2,1 (1.2 s loop) | MenuBarController |
| Overview mark pulse | 0.74 s per glyph, 0.042 s stagger; 0.992 s total | HeroWaveform |

## 3. Per-surface handovers

### Pill (IndicatorPanel)

| From → To | Animates | Frozen | Interrupted by |
|---|---|---|---|
| hidden → listening | orb-to-pill morph (0.18 s) + 0.12 s fade; tile + tail + timer fade in | — | stop |
| listening → working | tail out, "Transcribing" + dots crossfade | band | cancel |
| working → result | glyph + text crossfade in | — | — |
| result → hidden | springs out, last content frozen | whole dock | hover never holds |
| starting → listening | no handover — `.starting` renders the listening layout immediately | icon tile | — |
| listening (levels) | tail scrolls 4 pt per 120 ms slot (~33 pt/s), sub-px glide; head breathes at 1.8 s | — | — |
| hover while listening | ✕ fades in over the app icon in the tile, ■ at the band's left cap; timer and head stay; tail and live-words tape ease their left edge to x 60 on one shared progress | — | — |
| button hot while listening | its slot tint brightens from white 0.10 to 0.22 (22 pt circle / rounded square, 2 pt inside the slot); native tooltip | — | — |

### Window

| From → To | Animates |
|---|---|
| onboarding → tabs | 0.25 s opacity crossfade |
| tab ↔ tab | 0.15 s opacity — the toolbar uses selectable items, no sliding highlight |
| banner in/out | 0.25 s ease-out move+opacity |
| status bar item hover | 0.12 s — interactive glass capsule (26+) / 8% fill + pointing hand |
| Overview becomes visible and active | One staggered pulse, then still; no pulse with Reduce Motion |
| Overview deselected or window loses focus, hides, minimizes, closes, or is fully covered | Remove the pulse immediately |

### Menu bar

| State | Renders |
|---|---|
| idle / transcribing / attention | template glyph, static |
| recording | template mark, bars dance in place ~24 fps |
| status line | menu item row while recording/transcribing |

The `StatusMark` pointer entry runs a one-shot vertical bounce — eight
frames at ~35 ms (~0.28 s), a shared
`[0.35, 0.78, 1, 0.42, -0.23, -0.45, -0.18, 0]` envelope scaled per bar
so the tall middle bars travel furthest — and the listening glyph is
the same five bars dancing in place (18 frames at ~24 fps, per-bar
phase and amplitude, dots still). The launcher's hover reveal grows a
centered circle mask around the dot's ring to its 26 pt tile size in
0.14 s — one shared center, no scale — the circle carrying the control
slots' exact inset hot tint while the ring's stroke fades out and the
mic ink lands late. The pill unfolds the band's clip from the dot's
footprint at the band's center and folds back to it in ~0.19 s each
way via `CAShapeLayer` mask paths while the app tile fades
independently; a revealed seed is the band surface under the clip, so
only a mic-glyph stand-in bridges the first ~35 ms and dot ink bridges
the small end. Reduce Motion snaps every step.

### Tail (the voice-history strip, x 36…150)

- `WaveformModel.ingest([LevelSample])` is the only input; each sample is
  a 10 ms block's `sqrt(peak)` level with its audio time.
- The display clock `displayTime` is real display-link dt accumulated,
  minus a fixed 0.12 s latency — never data-rate.
- The tail model runs 120 ms slots (`WaveformModel(slotSeconds: 0.12)`):
  slot k covers audio [k·0.035, (k+1)·0.035) and emits with the max of
  its samples; ≤ 96 slots, newest at x 156, emerging from the head.
- A bar's x is `150 − age·100` where age = `displayTime − (k+1)·0.035`
  — 3.5 pt per 35 ms slot, right → left *into* the app icon, ~1.1 s of
  visible history; slots past x 36 are clipped.
- **Waveform**: 2 pt rounded bars, height `1 + level·10`; silent slots
  (level < 0.05) draw a 1 px axis dot.
- **Particles**: three dots per slot, radius `0.5 + level·0.9`,
  scattered `±level·7` around the axis by a stable per-slot hash.
- Color cools with normalized age k (0 newest → 1 oldest):
  `rgba(199−57k, 200−60k, 255−15k)`, alpha `max(0.12, 1 − 0.88·k)`.
- **Head** (x 160): radius `2 + level·3.5`, unchanged by hover; indigo
  halo at 40 % alpha.
- **Live-words quiet line**: dull dots on the axis (4 pt pitch) that
  fill the zone at session start — the fill moves with the display
  clock — and grow from the head at 33 pt/s after 3 s without a new
  word; each recognized text update closes the gap at its new frame
  time on the next display frame, no pill relayout; a growing stretch
  carries its dots and the text left like a conveyor, and past the
  600 pt width cap the dots keep moving on the gap's travel
  (`PreviewTape`, `docs/ui.md`).
- Frame rate: the display link asks for 60 fps (30–60) — smooth for a
  33 pt/s scroll; ProMotion's 120 Hz would double the cost.
- Reduced motion: no scrolling or pulsing — the tail and the live-words tape snap to the slot
  grid and the model advances/draws at ~4 Hz; hover eases snap on.
- `reset()` on entering listening clears samples and slots.

## 4. Performance rules

- No per-sample relayout: 10 ms `LevelSample`s ingest into the waveform
  model only;
  button/label frames change only on a real state change (the panel's
  `renderSignature` gate).
- No shadow invalidation per frame: `invalidateShadow()` only when the
  frame rect actually changed.
- `animateFrame` only when the target rect differs from the last
  requested target.
- Display link stopped whenever the surface is hidden or not animating.

## 5. Checklist for any UI change

- [ ] New animated state? Add its row to §3 in the same commit.
- [ ] New timing? Update §2.
- [ ] New clickable? Pointing-hand cursor + hover affordance.
- [ ] Exit path freezes content (no empty/hint state during out-anim).
- [ ] No animation restarted by a data-only update.
- [ ] `prefers-reduced-motion` collapses travel/springs to crossfade.

<!-- on hover the timer and the recording head keep full alpha/radius; the tail/preview left edge eases to x 60 to clear the controls. -->
