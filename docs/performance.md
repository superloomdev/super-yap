# Performance

> Mixed audience. How Super Yap's footprint is measured, the budgets it
> holds, and the latest results. The product promise: a small native
> utility that costs nothing while idle and little while dictating.

## Budgets

| State | CPU (one core) | Idle wakeups | Memory (physical footprint) |
|---|---|---|---|
| Idle, window closed (menu bar only) | 0 % | 0 / s | ≤ 200 MB with the model loaded |
| Window open, any tab, after its first second | ≤ 1 % | — | — |
| Dictating, pill visible | ≤ 10 % for drawing | — | — |
| Dictating, live preview decode | ≤ 15 % on continuous speech | — | ≤ +40 MB over loaded |
| Final transcribe | ≤ 0.05 × audio length | — | — |

Memory counts what Activity Monitor shows (`phys_footprint`). The
Parakeet weights on the Neural Engine are reported separately by
`footprint` as "neural" (reclaimable, not in the footprint).

## Tools

All built in; no sudo needed except `powermetrics`.

| Tool | Use |
|---|---|
| `top -l N -s 1 -d -pid P -stats cpu,idlew,power` | CPU %, idle wakeups, energy impact per second |
| `footprint P` | Physical footprint by category (Malloc, IOSurface, neural) |
| `vmmap --summary P` · `heap -s P` | Footprint total and peak; live objects by class |
| `sample P 4` | Where CPU time goes (top-of-stack summary) |
| `sudo powermetrics --samplers cpu_power,gpu_power,ane_power` | Package, GPU, ANE power (optional) |
| Instruments / `xctrace` (Time Profiler, Allocations) | Deep dives when `sample` is not enough |

Repo scripts:

- `tests/perf/bench.sh` — the engine benchmark. Builds the Release sample,
  synthesizes continuous and paused speech with `say`, and runs
  `-bench` (`sample/SampleBench.swift`): the REAL engine from the
  installed model folder, a live-preview session fed at real-time pace
  in 85 ms chunks, then the final transcribe. Reports load time,
  preview CPU %, decodes run/skipped, mean window, committed-word lag,
  preview-vs-final word error rate, the final text (`finalText`, to
  read what the engine made of a clip), and footprint at each step.
- `scripts/capture-ui.sh` capture mode (`-capture <scenario>`) runs the
  real pill alone, so `top`/`sample` measure the indicator in isolation.
- The sample's `-window <tab> [-closeAfter s]` measures a window tab
  open, then closed.

Always measure Release builds; Debug costs ~40 % more.

## Results · latest run (Apple Silicon, macOS 27)

**Idle (installed app, 20 min, window closed):** 0.0 % CPU, 0 idle
wakeups over 60 s, energy impact 0. Footprint 160 MB (model runtime +
UI that was opened once); peak 639 MB during model load.

**Pill (capture mode, Release):** Live words ~3 % (text runs are
pre-rendered layers that only move), Waveform 6–7 %, Particles 8–9 % of
one core (CoreGraphics drawing at 60 fps). Hidden: 0 %.

**Motion smoothness (frame trace):** record the pill with
`screencapture -v` (120 fps) during a pause and cross-correlate a row
band frame to frame. Ideal: a constant ~1.1 px per 60 Hz frame. Live
words quiet line: σ 0.38 px, 10 hitches in ~190 frames (was σ 0.75,
41 hitches before layer rendering); the Waveform tail, for reference:
σ 0.58, 21. Screen recording itself adds some jitter, so compare runs,
not absolutes. Past the quiet line's 600 pt width cap the trace is the
same as before it (median 1.10 px per frame, same σ), so the cap no
longer stops the motion.

**Window (sample, Release):** History / Practice 0 %, ~50 MB. Settings
with the three Style loops playing 3–5 %, ~65 MB. Closed: 0 % for every
tab.

**Overview mark (Release sample, 2026-12-05):** The continuous trial's
foreground process used 3.2–4.0% of one CPU core in three one-second
intervals, above the 1% window budget. The approved one-second pulse
replays on tab return without a timer. After settling, the sample
measured 0.0% CPU in a seven-second trace; the closed-window trace
averaged under 0.1%. These are process CPU readings, not system GPU or
power measurements.

**Engine (`tests/perf/bench.sh`, warm model):**

| Clip | Preview CPU | Decodes (skipped) | Mean window | Commit lag | Preview WER vs final | Final transcribe |
|---|---|---|---|---|---|---|
| 29 s continuous | 13 % | 56 (0) | 5.3 s | 0.8 s | 5 % (last words still gray) | 0.6 s |
| 24 s with 3 pauses | 9 % | 36 (10) | 5.7 s | — | 0 % | 0.1 s |
| 146 s continuous | 19–22 % | 285 | 5.7 s | 1.5 s | 2 % | 1.5 s |

0.08 s of CPU, about 0.3 % of a core while dictating; it loads only
when the setting is on. Probabilities on the paused clip: ~1.00 during
speech, decaying from ~0.4 to ~0.03 in each gap (threshold 0.5).

The decode CPU is model compute (BNNS: FluidAudio runs the audio
preprocessor CPU-only by design); app code is negligible.

## Fixes from this study

- A repeating symbol effect on an idle tab kept SwiftUI busy and held
  extra memory; the Overview mark now plays one short pulse on entry
  and then stops.
- A closed window kept its content running (loops, effects, a meter);
  closing now detaches the content.
- Preview loops release their players, not just pause, when hidden.
- The live preview skips re-decodes of silence when nothing is pending.
- The indicator's display link asks for 60 fps instead of 120 Hz.

## Considered and not adopted

- Left context 4 s → 2 s: −25 % preview CPU, same accuracy on the
  benchmark, but less context is what keeps a slid window from
  flipping language or topic on real speech. Kept at 4 s.
- Decode step 0.5 s → 0.75 s: −35 % CPU but words turn white ~0.6 s
  later. Rejected: responsiveness is the feature.
- `malloc_zone_pressure_relief` after a take: no measurable change.
- Moving Parakeet onto the GPU (`tests/perf/bench.sh` with a temporary
  compute-unit switch, second warm run, 29 s / 136 s clips):

  | Compute units | Final transcribe | Preview CPU | Memory after |
  |---|---|---|---|
  | Default (encoder on the Neural Engine) | 0.15 s / 1.75 s | 10 % / 19 % | ~60 MB |
  | Encoder on GPU | 0.55 s / 2.50 s | 15 % / 26 % | ~330 MB+ |
  | Decoder + joint on GPU | 0.78 s / 1.82 s | 19 % / 29 % | ~320 MB+ |
  | `.all` (Core ML chooses) | 0.60 s / 1.84 s | 11 % / 21 % | ~60 MB |

  Same text in every case. The GPU is slower here and costs several
  times the memory; `.all` adds ~0.45 s to every short take. The
  Neural Engine default (`.cpuAndNeuralEngine`, FluidAudio's default)
  stays. Availability: `.cpuAndNeuralEngine` exists from macOS 13
  (Apple's MLComputeUnits docs) and every Apple Silicon Mac has a
  Neural Engine, so every Mac this app supports (macOS 14+, arm64) runs
  it. Contributors: re-run this table before proposing a change. Activity Monitor's
  GPU column does not include the Neural Engine, so it reads 0 % while
  Parakeet runs.
