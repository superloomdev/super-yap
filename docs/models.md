# Model Management

> Mixed audience. How models are discovered, downloaded, verified, repaired,
> updated, and deleted.

## Storage

```
~/Library/Application Support/SuperYap/models/
└── parakeet/            # FluidAudio-managed CoreML bundles (parakeet-tdt-*)
```

The path is fixed by `Application Support/<bundle-id>/models`. No custom
location in v1.

## Model catalog

`ModelCatalog` (in `models/catalog/`) is the single source of truth for
what models exist, which are downloaded, which is active, and their
sizes/versions. Backed by the directory scan + a small manifest
(`models/manifest.json`) recording version + sha256 of the downloaded
artifact when the source provides one. For engine-managed installs the
scan asks the engine downloader's `isInstalled()` whether the directory
holds a complete, loadable model — a directory it calls incomplete scans
as `.notDownloaded` (no manifest entry) or `.corrupted` (entry present),
and cancelling a download removes the partial directory it leaves behind.

### What the Model section lists

One row — Parakeet v3, the single engine's single model
(`docs/decisions/0005`). No picker.

### Status enum

```swift
enum ModelStatus {
    case notDownloaded
    case downloading(progress: Double?)  // nil = transfer not measurable yet
    case preparing                 // install finishing or engine loading
    case downloaded                // verified AND prepared — ready to dictate
    case downloadFailed            // transfer/install error — Retry download
    case preparationFailed         // local engine load failed — Retry preparation
    case corrupted(reason: String)   // repair candidate
    case updating(progress: Double)
}
```

Two distinct phases share `.preparing`: the tail of an install
(`.finishing` events — verification, compile) and the runtime engine
load afterwards. Only the in-flight install is user-cancellable
(`canCancelDownload`); the engine load is short and gets no Cancel.

## Download

- Parakeet: FluidAudio downloads internally, but into **our** folder —
  `AsrModels.download(to:)` accepts a target directory, so the single copy
  lands at `models/parakeet/` and no second copy exists under
  `~/Library/Application Support/FluidAudio/Models/` (see below).
- Progress is typed, not a bare fraction: FluidAudio 0.17.7's
  `DownloadProgress.phase` maps to `ModelDownloadEvent` at the Parakeet
  seam — `.listing`/unknown totals → `.transferring(fraction: nil)`
  (indeterminate), `.downloading` → `.transferring(fraction:)` on the
  byte-weighted `0…0.5` range of the first required-set stream (capped at
  99 %), `.downloading(_, 0)`/`.compiling` → `.finishing` → `.preparing`.
  A positive determinate value is required before any percent shows;
  cached callbacks stay indeterminate and never jump to ready.
- Events travel one `AsyncStream` (buffered newest-1) into a single relay
  task per install that publishes on the main actor — never a task per
  callback. Transfer fractions are monotonic within one operation (a
  high-water mark); `.finishing` never regresses back on cache chatter.
- One active install per model, identified by an operation id: a second
  `download` call awaits the same task; relays/publishes reject any other
  id, so a cancelled attempt's late events cannot overwrite a retry.
- The engine's result is verified BEFORE the manifest write and any
  ready state — files are scanned and a failure publishes `.corrupted`
  and throws `verificationFailed`, never a silent success.
- Cancel marks the operation cancelled and cancels the task, but the
  attempt's files are removed only after the downloader returns,
  including if its writes finished — a retry waits out that cleanup
  instead of overlapping a dying transfer.
- A non-cancel failure publishes `.downloadFailed`; the row offers
  Retry download. A retry may reuse files the attempt already
  downloaded.

### Model files stay in Super Yap

Super Yap passes an explicit model directory to FluidAudio for download
and local preparation. Cancel, Repair, Re-download, and Delete affect
only the selected model under Super Yap's model directory. They never
touch FluidAudio's default cache, which other apps may use.

## Runtime preparation

`.downloaded` means more than files on disk: the composition root wires
`configurePreparation(prepare:invalidate:)` at launch, and every verified
install flows `.preparing` → `.downloaded` through the engine's local
load (`AsrModels.loadLocal(from:version:encoderPrecision:)` — no
network). A launch-verified install starts warming immediately, as does
each successful install/re-download/repair. One tracked job per model: a
stale completion can never mark a replacement ready, and
remove/replace/vanish invalidates the selector's cached engine.

- `.preparationFailed` is sticky — `refreshStatuses` never turns a
  recorded failure back to ready on mere file existence. The row offers
  Retry preparation (`retryPreparation` re-verifies, then warms again —
  no network) plus Re-download/Delete.
- The dictation press reads the same store state through
  `EngineSelector.readiness`: anything but `.downloaded` shows a named
  blocker ("Model is downloading" / "Preparing speech recognition" /
  repair/retry paths) and never starts audio. A ready press has the
  engine already loaded — the live stop path never pays a first-time
  load.

## Verify / Repair / Re-download / Update / Delete

- **Verify**: existence + size check + sha256 when known. The store's
  runtime "ready" is the preparation above, not a second load test.
- **Repair**: delete the corrupt artifact and re-download the same version.
  Surface as a "Repair" button when `status == .corrupted`.
- **Re-download**: user-triggered delete + download of the same version;
  removes the app's copy before starting a fresh transfer.
- **Update**: when `manifest.version < catalog.latest`, show an update badge;
  update = download new → verify → swap manifest entry → delete old.
- **Delete**: remove files + manifest entry. Refused while an install
  or prepare owns the directory
  (`operationInProgress` — the UI never offers it then). Selection falls
  back to the next downloaded model, else `notDownloaded`.

## Failure behavior

- Corrupt or partial model → app still launches; a press shows
  "Open Settings to repair the model" instead of a crash.
- Download error → `.downloadFailed` ("Download failed. Try again.",
  Retry download). Engine-load error → `.preparationFailed`
  ("Model couldn't prepare. Try again.", Retry preparation).
- No model downloaded at all → the neutral "No speech recognition model"
  row in Settings › Speech recognition model offers Download; the status
  bar shows "No model".

## Languages

Parakeet v3 transcribes 25 languages, detected automatically: English,
German, French, Spanish, Italian, Portuguese, Dutch, Polish, Russian,
Ukrainian, Czech, Slovak, Hungarian, Romanian, Bulgarian, Croatian,
Slovenian, Danish, Swedish, Finnish, Estonian, Latvian, Lithuanian,
Greek, Maltese. The model has no language parameter — it cannot be told,
restricted, or defaulted to a language — so there is no language setting
(`docs/decisions/0005`). Overview › Show More › Speech recognition lists them as a fact.

## Network engines (v2 hook)

The catalog shape already supports a `remote` entry: `status` would be
`.remote(endpoint:)` and "download" becomes "connect/test". The UI screens
(engine list, per-row actions, progress) are designed to host it — keep the
row layout generic enough that a remote row can show "connected / latency"
instead of "size / version".
