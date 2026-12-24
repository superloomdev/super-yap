# 0005 — Apple Silicon only; signing without a Developer ID; engine facts in About

> Scope note: the "signing without a Developer ID" part was written for
> the ad-hoc-only phase. The developer build workflow, including
> Developer ID signing and notarization, now lives in
> [docs/release-process.md](../release-process.md). The rest of this
> record stays as written.

Date: 2026-10-24 · Status: accepted · Supersedes: decision 0001 (Intel
engine), decision 0004 §1 (signing identity) · Implemented by:
plan 003 (local) (revised WP2, new WP7a/WP7b)

## Context

Executing plan 003 WP2 surfaced two facts the founder had not been shown
before deciding:

1. A **self-signed** code-signing certificate is only usable after it is
   marked trusted in the login keychain's trust settings. That is a
   root-trust change on the developer's Mac (user domain, not system), and
   it gives *users* nothing: Gatekeeper treats self-signed exactly like
   ad-hoc ("unidentified developer", approve once in Privacy & Security).
   The founder declined the trust prompt and asked for a cleaner answer.
2. Two macOS systems were being conflated. **Gatekeeper** ("who made this
   app") is only satisfied by a paid Developer ID + notarization.
   **TCC** (Microphone / Accessibility grants) keys a grant to the app's
   code-signing requirement; an ad-hoc requirement is the binary's own
   hash, so every *rebuild* is a new app to TCC. End users never rebuild;
   only the developer does.

The founder also decided to drop Intel support entirely, and asked for
engine terminology, language facts, and live memory/disk usage in About.
Research (verified in the FluidAudio 0.17.7 checkout and the NVIDIA model
card, see `docs/research.md` 2026-10-24) established:

- Parakeet TDT 0.6B **v3** transcribes **25 European languages** with
  automatic language detection. There is **no language parameter**: the
  model cannot be told, restricted, or defaulted to a language. Hindi is
  not among the 25.
- The only FluidAudio models with Hindi are not shippable today: Nemotron
  Multilingual is local-path-only (needs a Linux + CUDA conversion, no
  HuggingFace repo); SenseVoiceSmall's "50+" claim is strongest on
  zh/yue/en/ja/ko and is not a documented Hindi path.
- Parakeet v3 runs as Core ML models that FluidAudio pins to
  `.cpuAndNeuralEngine` — i.e. on the **Apple Neural Engine** via Core ML.
- An app's own memory footprint is readable with
  `task_info(TASK_VM_INFO).phys_footprint` (the number Activity Monitor
  shows as "Memory"); on-disk size by enumerating the app-data folder.

## Decision

1. **Signing: ad-hoc everywhere, for now.** The founder's Apple
   Developer account ("Rocket Media Technologies Private Limited") shows
   *Certificates, Identifiers & Profiles* unavailable in Xcode, so no
   certificate of any kind can be issued today; sorting that out is
   **parked** (plan index "Parked", local). Until then:
   - Every build (dev and release) is **ad-hoc** (`CODE_SIGN_IDENTITY`
     `-`). Users approve the app once in Privacy & Security. Nothing is
     installed on a user's machine.
   - **Every new binary is a new app to TCC.** The accepted workflow for
     the founder and for users: delete the old app (which drops its stale
     permission rows, or run `scripts/dev-reset.sh` to reset TCC for the
     bundle id), install the new one, grant Microphone and Accessibility
     again. The README states this plainly.
   - `SY_SIGN_IDENTITY` stays as the one switch: unset or `-` = ad-hoc;
     when a Developer ID (or any Apple-issued identity) exists later, set
     it in `__dev__/release.env` and `release.sh` signs and notarizes
     (`SY_NOTARY_PROFILE`). No code change.
   - No self-signed certificates anywhere. `scripts/dev-cert.sh` is not
     created. Decision 0004 §1 ("ad-hoc never") is replaced by this
     section; 0004 §2–§5 stand.
2. **Apple Silicon only.** Minimum macOS 14, `ARCHS = arm64`, one DMG
   (`super-yap-X.Y.Z-arm64.dmg`). whisper.cpp / SwiftWhisper, the
   `engine-whisper` module, `ggml-small` catalog entry, every Intel branch
   in `engine-selector`, the Rosetta boot check, and all "universal"
   wording are removed — no dead code, no "Parakeet requires Apple
   Silicon" note. `EngineSelector` keeps its protocol (v2 remote-engine
   hook) but has one answer. Running on an Intel Mac is prevented by
   `LSArchitecturePriority`/arm64-only binary; no runtime message is
   needed.
3. **Engine terminology (user-facing).** Model: "Parakeet v3" (full name
   "NVIDIA parakeet-tdt-0.6b-v3" only in the Fine print / research).
   Runtime: "Core ML on the Apple Neural Engine". Requirement: "Apple
   Silicon (M1 or later), macOS 14 or later".
4. **Languages: facts, not a setting.** About › How it works (the fine
   print) shows "Languages · 25, detected automatically: English, German,
   French, …" (the exact list from the model card, English first then by
   speaker count). There
   is no default-language or allowed-languages setting because the model
   has none; adding one would be a fake control. Hindi (or any non-listed
   language) requires a different model and is a separate product decision
   for a later plan; this record does not add one.
5. **Live resource rows in About › This Mac.** "Super Yap memory"
   (phys footprint, formatted `1.2 GB while the model is loaded` /
   `180 MB, model not loaded`, refreshed every 2 s while About is visible)
   and "Super Yap on disk" (size of `~/Library/Application
   Support/SuperYap`). "Architecture" row and "Language · Automatic" row
   are removed; "Engine" moves into its own section (Model, Runs on,
   Requires). The Models tab footer states what powers the engine
   ("Parakeet v3 runs on this Mac's Neural Engine through Apple's Core
   ML. Nothing to configure."), not a platform restriction; the
   requirement is stated once, in About › Engine.
6. **Mockup v2.3** (`design/CHANGELOG.md`) is the acceptance target for
   §2–§5.

## Consequences

- `docs/legal.md` drops the whisper.cpp / SwiftWhisper licenses;
  `project.yml` drops the SwiftWhisper package; `scripts/release.sh`
  builds `ARCHS=arm64` only; `docs/dev-environment.md` drops Rosetta.
- `SystemInfoBackend` gains `appMemoryFootprint()`; `app-data` gains
  `sizeOnDisk()`.
- The permission-stability problem (plan 003 A1) is *accepted*, not
  solved: every new build needs a fresh Microphone + Accessibility grant.
  What plan 003 does fix is the confusion around it: one product name,
  `dev-reset.sh` to clear stale TCC rows and LaunchServices duplicates,
  no build products registered with Finder/Spotlight, and the onboarding
  screen returning whenever a grant is missing so the re-grant is guided.
  Documented in the README's install notes; removed when a Developer ID
  lands.
- Gatekeeper "unidentified developer" is an accepted product caveat until
  a Developer ID exists.
