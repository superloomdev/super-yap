# Testing

> Mixed audience. What to run before a change lands, the real-app smoke
> checklist, and the short list of lessons this kind of app keeps
> teaching, each with the guard that keeps it from coming back.

## Before a change lands

| Step | Command | Required when |
|---|---|---|
| Lint | `scripts/lint.sh` | always (SwiftFormat + SwiftLint `--strict`, zero violations) |
| Unit tests | `scripts/test.sh` | always (Swift Testing, no OS access, `TestClock` for time) |
| Sample review | `scripts/sample-ui.sh` | any visible change (decision 0007) |
| Captures | `scripts/capture-ui.sh` | any visible change: regenerate, then look at the images |
| Engine benchmark | `tests/perf/bench.sh` | changes to the engine, preview, or audio path |
| Footprint check | the routine in `docs/performance.md` | changes to UI lifecycle, animation, or the engine |
| Real-app smoke | the checklist below | before a release; real speech, real hardware |

Unit tests prove contracts, not hardware behavior. Anything that needs a
microphone, the Neural Engine, Accessibility, or a real menu stays
"needs smoke" until a person runs it.

## Real-app smoke checklist

1. Fresh launch with everything ready opens on Overview; with anything
   missing, on Settings. A tab you pick stays across reopen.
2. Hotkey starts and stops dictation, also while the menu bar menu is
   open (first press included). The menu opens and tracks normally,
   including after sleep-wake.
3. Live words: gray words turn white about 1–2 s behind speech, white
   words never turn gray again, a space separates the two tones.
4. Long pause (4 s or more): the dotted line returns and moves the
   words left smoothly. Speaking again freezes it between phrases.
5. Stay quiet for 30 s: the dotted line keeps moving the whole time.
6. Dictate for more than 30 s: words keep turning white the whole way.
7. Stop: the paste lands quickly, "Pasted" follows the insert.
8. Hover the pill: × over the app icon, ■ in the left cap, timer and
   dot stay, text clears in step with the buttons.
9. Close the window: Activity Monitor shows Super Yap near 0 % CPU.
10. Model row: cancel a download mid-transfer. Choose Download again
    and wait for Ready.

## Lessons and their guards

Not a bug log. A lesson belongs here only when all three hold:

1. **Typical of the domain**: live speech recognition, global input and
   Accessibility, menu-bar utilities, native macOS UI lifecycle, or a
   small local-only footprint. Someone building a similar app would hit
   it too.
2. **Likely to recur**: an ordinary change elsewhere could bring it back.
3. **Guardable**: a test or a named check can catch it.

Leave out one-off mistakes, copy and spacing tweaks, product decisions,
and anything tied to a person, a machine, a date, or a measurement.
Write each lesson generically.

| Lesson | Guard |
|---|---|
| Live transcripts: anchor finalized words to audio time, never to text prefixes. Recognizers re-punctuate and re-case earlier words, so prefix matching un-commits text. | `RollingTranscriptTests`: committed text only grows; re-punctuated words never un-commit or duplicate |
| Stay inside the model's maximum input. Slide a bounded window with some left context, and finalize words before they leave it. | `RollingTranscriptTests`: long-take force-commit |
| Never make audio capture wait on inference. Feeding only appends; one decode runs at a time on its own task. | Design rule in `ParakeetPreview`; `tests/perf/bench.sh` commit lag and CPU |
| Very short audio decodes to nothing. Wait for a minimum window before trusting a hypothesis. | `RollingTranscriptTests`: first window and empty-hypothesis cases |
| Do not re-run inference on silence when nothing is waiting to settle. | `tests/perf/bench.sh`: skipped decodes on the paused clip |
| Global hotkeys: an event tap fails silently without Accessibility, so install it again once trust arrives. Work dispatched to the main queue waits during menu tracking; use run-loop common modes. Check the main thread at synchronous run-loop boundaries without querying the executor. | `HotkeyServiceTests` tap cases; smoke step 2 |
| A programmatic window open is not a user choice. Re-read permissions and model state before deciding what to show. | `MainWindowViewModelTests` start-tab cases |
| A closed window keeps its SwiftUI views alive and gets no `onDisappear`. Stop or detach the content on close. | `MainWindowControllerTests`: closing detaches the content; smoke step 8 |
| Nothing animates forever on an idle screen. Repeating effects, loops, and meters are finite or tied to visibility, and release their resources when hidden. | Footprint routine in `docs/performance.md` |
| Things that move together share one clock and one easing. Two clocks, or a target versus an eased value, read as stutter. | `layoutPreview` follows `waveformView.hoverProgress`; the tape advances only on display frames; smoke steps 4 and 7 |
| Continuous motion moves pre-rendered layers; it never redraws text each frame. Redrawn text snaps to whole pixels and steps unevenly. | `PreviewTapeView` renders runs once and moves layers; frame-motion trace (`docs/performance.md`) |
| Resources compile; they are not copied. Removing a build entry from the project definition can leave its attributes behind and turn a folder of asset catalogs into a plain copy, so the app ships without its icons. | `scripts/release.sh`: the built bundle must contain `Assets.car` and name its app icon |
| Revisions are not new speech. Decide "new words arrived" from a high-water mark, not from a count that can dip and recover. | `PreviewTapeTests`: a dropped and restored word does not freeze the line |
| Anything that bounds a growing value for drawing (a width cap, a ring) must not also bound the motion built on it. Keep the uncapped travel and derive the drawn phase from it, or the motion stops when the cap is hit. | `PreviewTapeTests`: a long quiet caps the width but the travel and dot phase keep moving; smoke step 5 |
| A finished `AsyncStream` never delivers again. Every capture fake and sample builds a fresh stream per session, like the real service. | `FakeAudioCapture` and the sample capture rebuild the stream on start; sample: a second Listening shows words |
| Shared mutable state can change hands while your write is in flight. Snapshot the ownership marker after writing and restore only if it is still yours; restoring over somebody else's write destroys it. | `TextInserterTests`: a foreign write during the settle keeps its clipboard |
| A captured target is not proof of delivery. Verify identity at the moment of posting and refuse rather than act on a moved target — the same label on a different instance is not the target. | `TextInserterTests`: same bundle, different process refuses |
| A user stop keeps a short tail of audio; people press stop on their last syllable. Cancels and automatic stops end at once. | `DictationCoordinatorStopTests`: post-roll on stop, none on cancel or safety stop |
| Glass surfaces flush with the window edge lose their rim to clipping. Keep a small inset. | `IndicatorPanelTests`: `bandRect` inset |
| A status never outlives the action it reports. | `DictationCoordinatorTests`: minimum working dwell |
| Only actionable status is interactive. Ready items are plain text. | `StatusBarViewModelTests`: only items that need attention are clickable |
| Renamed or reshaped settings and data files read the old form, migrate, and drop it on save. | `SettingsTests` and `StatsStoreTests` old cases |
| Design references drift when drawn by hand. Capture them from the app. Icon caches are keyed by bundle id and version, so check icons on a fresh bundle id. | `scripts/capture-ui.sh` |

## UI consistency checklist

Run before UI changes ship (real-app smoke):

- Filled checks: `checkmark.circle.fill` for every positive status.
- Row icons share `.foregroundStyle(.secondary)`.
- "…" `Menu` on rows that carry an action (permission granted rows,
  model rows).
- `.pointingHand()` on everything clickable — buttons, toggles, menus,
  links, cards.
- Every switch carries a caption line under its title.
- Green is the ready state (status badge, shortcut keycaps).

- **VoiceOver + language**: ⌘F5 — walk Overview and the pill through a
  dictate/paste cycle; Settings › Language pick a non-English option,
  relaunch, confirm labels translate and nothing overflows.
