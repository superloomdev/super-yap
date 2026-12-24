# Research Log

## 2026-12-24 · GitHub installer downloads

- [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)
  hosts the installer and checksum under the build's tag. The website
  links to the installer asset rather than hosting a second copy.
- [Apple's download safety guide](https://support.apple.com/en-us/102445)
  describes Open Anyway. Disclose signing and notarization status before
  users choose whether to open the unsigned preview.

## 2026-12-24 · Build numbers on installers

- The package filename, Introduction and capture folder use the app
  bundle's version and build number. The Overview label uses the same
  values. See [Apple's bundle version keys](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleversion).

## 2026-12-24 · Native-only release evidence

- Overview labels the build number. The sample and app render the same
  version string. Use native captures for review and the website handoff.

## 2026-12-24 · Website capture handoff

- The installer build exports a versioned capture set for the
  website. The sample only reads its own bundle version: Apple
  documents per-app appearance control in
  `choosing-a-specific-appearance-for-your-macos-app`, and
  [ffmpeg Streamcopy](https://ffmpeg.org/ffmpeg.html#Streamcopy)
  moves the recorded stream into .mp4 without re-encoding.
- The public source excludes comparison notes.

## 2026-12-23 · Superloom source hosting

- SJ approved `superloomdev/super-yap` as the only Git remote.
  The public repository starts from a clean source snapshot.
  The website lives in a separate repository.
- SJ confirmed `support@superloom.co` for public support and
  `Superloom, sj00` for the project's copyright notice.

## 2026-12-23 · Hotkey run-loop crash

- The installed 1.0.4 crash report locates the fault in the Swift
  executor check inside the main-run-loop hotkey callback. Use the
  synchronous main-thread bridge already used for AppKit menu callbacks.
  Keep common-mode scheduling so menu tracking still receives hotkeys.

## 2026-12-23 · Developer ID signing and notarization

- Apple documents the [Developer ID certificate setup](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/)
  — a certificate plus its private key in the keychain, created by the
  Account Holder. [TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)
  explains designated requirements: the same Developer ID team and
  bundle ID keep a stable requirement across upgrades, while an ad-hoc
  signature's requirement is the binary's own hash — the reason ad-hoc
  rebuilds look like a new app to macOS permissions. Apple's
  [notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)
  covers `notarytool` Keychain profiles: credentials live in Keychain,
  not in scripts or the repo. Signing, the code requirement, and
  notarization are three different things; Xcode account login alone
  sets up none of them for CLI builds.
- Apple's [notarization troubleshooting guide](https://developer.apple.com/documentation/security/resolving-common-notarization-issues)
  requires removing the debugger entitlement. Installer builds disable
  Xcode's base entitlement injection and keep the explicit microphone
  entitlement.

## 2026-12-23 · Parakeet privacy and download copy

- The [Parakeet Core ML model card](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml)
  confirms transcription works offline after download. The sample
  separates the download note from Parakeet's privacy note.

## 2026-12-23 · Model license in credits

- [CC BY 4.0, section 3(a)](https://creativecommons.org/licenses/by/4.0/legalcode.en#s3a)
  accepts the license text, URI, or hyperlink when sharing the model.
  The sample shows a plain license label. The bundled notices retain
  the license URL and model attribution.

## 2026-12-23 · Silero VAD and dictation

- The [Silero Team](https://github.com/snakers4/silero-vad) publishes
  MIT-licensed voice activity detection;
  [FluidInference provides the Core ML conversion](https://huggingface.co/FluidInference/silero-vad-coreml).
  The parked auto-stop prototype used the converted v6.2.1 graph on
  256 ms blocks alongside Parakeet's committed-word growth. The output
  is a speech probability, not words or the identity of the speaker.
  The upstream
  [quality metrics](https://github.com/snakers4/silero-vad/wiki/Quality-Metrics)
  measure detection, not transcription or rejection of a TV's dialogue.
- [Silero's English speech-to-text models](https://github.com/snakers4/silero-models/blob/master/models.yml)
  are separate from VAD. The community STT models have
  [noncommercial terms](https://github.com/snakers4/silero-models/wiki/Licensing-and-Tiers);
  VAD's MIT license does not carry over. Neither feature is enabled in
  Super Yap.

## 2026-12-23 · Dictation languages and options for Hindi

- NVIDIA's [Parakeet v3 model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3)
  lists 25 European languages, not Hindi. Its
  [code-switching discussion](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3/discussions/1)
  says the model is not fully tuned for switching languages within an
  utterance. The app supplies no language hint and keeps only the
  transcript text. FluidAudio's
  [script filter](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Documentation/ASR/TokenLanguageFilter.md)
  is not a language selector: it cannot distinguish languages that
  share a script or add languages to the model.
- NVIDIA's [Nemotron 3.5 ASR Streaming 0.6B](https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b)
  lists Hindi and English. Its
  [training discussion](https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b/discussions/2)
  confirms code-switched samples. FluidAudio's
  [published Core ML artifacts](https://huggingface.co/FluidInference/Nemotron-3.5-ASR-Streaming-Multilingual-0.6b-CoreML)
  and the pinned SDK's manager make this a candidate, not a shipped
  model. Verify the exact artifact's license, macOS 14 compatibility,
  and real Hinglish accuracy and latency before adoption.
  [Whisper large-v3 in Core ML](https://huggingface.co/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-large-v3)
  is another candidate for comparison. Separate monolingual support
  does not establish in-sentence code-switching accuracy or speaker
  diarization.

## 2026-12-22 · Website distribution and clipboard ownership

- Apple [Packaging Mac software for distribution](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)
  and [Customizing the notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow):
  sign the app and installer with their respective Developer ID identities.
  Notarize and staple the outer `.pkg`. The local `productbuild` man page
  confirms `--resources` and `--timestamp` for flat product packages.
- Apple [Distribution XML Reference](https://developer.apple.com/library/archive/documentation/DeveloperTools/Reference/DistributionDefinitionRef/Chapters/Distribution_XML_Ref.html):
  `welcome` supplies a static Introduction resource. `title` sets the
  native Installer title. Neither requires installation scripts.
- Apple [TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements),
  [Account Holder transfer](https://developer.apple.com/help/account/access/transfer-the-account-holder-role/),
  and [Program renewal](https://developer.apple.com/help/account/membership/renewal/):
  the default Developer ID requirement includes the bundle and Team
  IDs. An organization can transfer the Account Holder role within the
  same team. Lapsed membership restricts future distribution work.
- Apple [Developer ID certificates](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/)
  and [G2 certificate guidance](https://developer.apple.com/help/account/certificates/replace-developer-id-certificates):
  a trusted signing timestamp supports existing releases beyond normal
  certificate expiry. Revocation affects new installs. The old Developer
  ID signing authority expires February 1, 2027; use current G2 identities.
- Apple [App Sandbox guidance](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox):
  the Mac App Store requires App Sandbox. Apple's documented restrictions
  include assistive Accessibility APIs, so keep the current cross-app
  dictation design on the direct-distribution route.
- Apple [NSPasteboard.changeCount](https://developer.apple.com/documentation/appkit/nspasteboard/changecount):
  the count changes when ownership changes. Check it after reading a
  snapshot, before posting the paste shortcut, and before restoring.
  The checks reduce races; they do not make posting and target-side
  clipboard reads atomic.

## 2026-12-22 · Secure Input is a live system flag

- Apple [Secure Keyboard Entry in Terminal](https://support.apple.com/guide/terminal/use-secure-keyboard-entry-trml109/mac)
  and [TN2150](https://leopard-adc.pepas.com/technotes/tn2007/tn2150.html)
  (mirror of Apple's archived technote; no claim about synthetic
  events beyond app policy): the enabling app is responsible for
  releasing it and it can persist after focus changes, so the live
  `IsSecureEventInputEnabled()` flag may reflect another process
  holding it. We read the flag, we never toggle it.

## 2026-12-22 · Installer Introduction wording

- Apple [HIG · Writing](https://developer.apple.com/design/human-interface-guidelines/writing)
  plus the Distribution XML Reference already linked in the
  2026-12-22 entry above: the Introduction names the action
  ("Install"), explains the product in plain language, and carries
  no external links — Continue is the only forward action. Copyright
  stays out of the installer text — copyright and distribution are
  separate facts.

## 2026-12-07 · Standalone installer packaging

- **Local `man pkgbuild` / `man productbuild`**: a component package
  upgrades in place — the component plist (`BundleOverwriteAction`
  `upgrade`, non-relocatable, version-checked, strict identifier)
  controls the atomic replacement at the fixed install location, and
  the product requirements (`os`, `arch`, `home`) gate the install.
- **Apple [packaging guide](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)**:
  a `.pkg` opens directly in Installer, no mounted image involved.
- **[TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)**:
  a consistent Developer ID identity keeps TCC grants across updates;
  ad-hoc `cdhash` signatures change per build and need a re-grant.
- Whether Installer offers Move to Trash is a macOS decision, not
  package metadata — not guaranteed.
- **Apple [Distribution XML Reference](https://developer.apple.com/library/archive/documentation/DeveloperTools/Reference/DistributionDefinitionRef/Chapters/Distribution_XML_Ref.html)**:
  `must-close` names the app by its bundle ID inside the component's
  `pkg-ref` — the quit requirement is Distribution metadata honored by
  Installer, not package scripts; its runtime prompt is untested here.

## 2026-12-05 · Overview animation and Accessibility after replacement

- **Apple [Core Animation guide](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreAnimation_guide/CreatingBasicAnimations/CreatingBasicAnimations.html)**:
  explicit animations leave the layer's model values unchanged — a
  finite keyframe settles back at the resting size with no reset pass.
- **Apple [NSWindow occlusionState](https://developer.apple.com/documentation/appkit/nswindow/occlusionstate-swift.property)**:
  reports occlusion separately from visibility, so the hero gate must
  check both.
- **Apple [Accessibility guide](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac)**
  (grant under Privacy & Security) and local `man tccutil` (a reset
  with a bundle ID affects only that bundle and service): the
  installed 1.0.1 designated requirement is a `cdhash`, so replacing
  the app only needs the user to re-grant access.

## 2026-12-03 — AppKit menu delegate isolation and FluidAudio targetDir

Two documented facts behind the menu-callback and model-cleanup fixes:

- **Installed AppKit SDK `Headers/NSMenu.h`**: `menuNeedsUpdate:`,
  `menuWillOpen:`, and `menuDidClose:` are annotated
  `NS_SWIFT_UI_ACTOR`. The crash report shows the update on the main
  thread, before the delegate body. Keep the update synchronous on the
  main thread.
- **FluidAudio 0.17.7 `AsrModels.swift`**: `AsrModels.download(to:…)`
  accepts an explicit target directory — it passes that directory's
  parent to `ModelHub` and downloads the vocabulary into the target
  itself, and `loadLocal(from:…)` loads from the directory it is
  given. A call with an explicit directory never touches the shared
  `defaultCacheDirectory`, so deleting our install only removes our
  copy.

## 2026-10-29 — D11 glass policy

`GlassPolicy.resolve(isGlassAvailable:reduceTransparency:forceFallback:)`
is the single material decision (D11): `NSGlassEffectView`/`.glassEffect`
only when the SDK has it, Reduce Transparency is off, and no forced
fallback. `NSGlassEffectView` does not visibly substitute a material
under Reduce Transparency, so the app applies the fallback itself.
Reduce Transparency and Increase Contrast rendering are
**NEEDS-SMOKE** — verify on the installed app in the WP11 founder gate.

> Agent-facing. Sources consulted while writing the specs, with what each one
> confirmed. When updating docs, re-fetch the source first — do not trust
> memory or this file alone.

## 2026-10-23 — initial spec

### FluidAudio / Parakeet — docs.fluidinference.com + repo README (fetched)

- SPM: `https://github.com/FluidInference/FluidAudio.git`.
- API: `AsrModels.downloadAndLoad(version:)` → `AsrManager(config:)` →
  `initialize(models:)` → `transcribe(samples, source:)` / file URL /
  `AVAudioPCMBuffer`. Audio must be 16 kHz mono Float32; use
  `AudioConverter().resampleAudioFile` — never hand-parse WAV bytes.
- Versions: `.v3` (25 langs, ~480 MB, default), `.ultra` (recommended where
  supported — better WER at same speed), `.redux` (~220 MB, macOS 15+),
  `.v2` (English-only), `.phonon2` (English, macOS 15+). **Decision
  (2026-10-30): pinned to `.v3`** — stable, multilingual, macOS 14
  compatible. Other variants are research notes only; revisit only if `.v3`
  is removed upstream.
- Apple Silicon only (ANE/CoreML). Not available on Intel → whisper.cpp is
  the Intel engine.

### Swift project structure

- XcodeGen (`project.yml`) → generated `.xcodeproj`, gitignored — standard
  answer to project-file merge conflicts.
- Swift 6 strict concurrency, `@MainActor` UI, Swift Testing, SwiftFormat +
  SwiftLint, `scripts/` for build/test/lint/release.
- Thin app shell + testable core; docs/ + ADRs for decisions.

## Re-verify list (check these before building)

- [ ] FluidAudio latest release + recommended Parakeet version
  (`Documentation/Models.md`, release notes)
- [ ] KeyboardShortcuts API surface at pinned version
- [ ] XcodeGen current options for `project.yml` (settings syntax drifts)
- [ ] `AXIsProcessTrusted` restart-required behavior on macOS 26/27

## 2026-10-23 — spec reconciled after M4/M7 implementation

- `docs/architecture.md`: `DictationCoordinator` now holds
  `any EngineSelecting` (not a single `TranscriptionEngine`) and resolves
  the engine per dictation, so Models-tab changes apply without restart.
- `docs/release-process.md`: clarified `release.sh` bumps PATCH only when
  the current version is already tagged; an untagged seed (1.0.0) ships
  as-is.

## 2026-10-24 — v1.1 UI redesign references + feasibility probes

Design references (all read today; now folded into `docs/ui.md`):

- Apple HIG Settings: use grouped forms, sections, and the settings glyph.
- Apple "Creating your app icon using Icon Composer" + WWDC25 session 220:
  Liquid Glass icon language — layered, specular top highlight, rounder
  grid, no 3D bevel. Deployment target is 14.0, so we ship a PNG asset
  catalog drawn in that style; an Icon Composer file can come later.
- The DMG uses a 600×400 Finder window and original CoreGraphics artwork.
- Share permission rows across setup and Settings. Refresh after activation.
- Show keycaps for the active shortcut. Escape cancels shortcut recording.

Feasibility probes (this Mac, Xcode 27.1):

- XcodeGen expands `${VAR}` from its environment at generate time;
  `$(VAR)` is passed through to Xcode and resolves empty → plist keys
  dropped. Verified by regenerating and grepping `project.pbxproj`.
- `sysctlbyname("machdep.cpu.brand_string")` → "Apple M4 Max";
  `hw.model` → "Mac16,5" (identifier, not marketing name — not shown);
  `ProcessInfo.physicalMemory` → 36 GB; `operatingSystemVersionString`
  → "Version 27.0.1 (Build 26A434)".
- KeyboardShortcuts 1.10.0: `Shortcut.init?(event:)`, `setShortcut(_:for:)`,
  `reset(_:)`, `Shortcut.description`, `.modifiers`, `.key` are public;
  `keyEquivalent` is internal → key glyph derived from `description` minus
  the modifiers prefix.
- Finder AppleScript DMG layout works (incl. `background picture`) when
  the image is mounted under `/Volumes/<unique>`; fails with -1728 for a
  mountpoint elsewhere. Finder automation is permitted for the agent shell.
- Founder approved mockup v2.1 (icon A Indigo #4F46E5) 2026-10-24; docs reorganized into __dev__/plans/ + docs/decisions/.

- 2026-10-24: faster-whisper evaluated for the Intel engine — it is
  Python + CTranslate2, so it would drag a Python runtime into this
  native Swift app; rejected. Intel stays on whisper.cpp via
  SwiftWhisper (`ggml-small` only).

## 2026-10-24 — plan 003 root causes, verified on this Mac

- **TCC binds grants to the code requirement, and ad-hoc signatures have
  an unstable one.** `codesign -dv /Applications/Super Yap.app` on the
  1.1.0 build showed `Signature=adhoc`. An ad-hoc identity's designated
  requirement resolves to the binary's cdhash, so every rebuild is a new
  app to TCC: the stored Microphone/Accessibility grants stop matching
  and System Settings keeps accumulating per-hash entries. Fix: sign
  every build with a stable identity (Developer ID or Apple Development —
  a stable name gives a stable requirement).
- **`lsregister -u <path>` unregisters an app from LaunchServices.**
  Binary: `/System/Library/Frameworks/CoreServices.framework/Frameworks/
  LaunchServices.framework/Support/lsregister`. Used to scrub `build/`
  products so `mdfind "kMDItemCFBundleIdentifier == 'co.superloom.superyap'"`
  stops listing stale copies. Verified: five copies were registered at the
  1.1.0 review (`/Applications`, `build/debug`, `build/release`, two under
  `build/derived`).
- **`build/.metadata_never_index`** keeps Spotlight out of the build
  folder; `generate.sh` writes it so a fresh `build/` is never indexed.
- **FluidAudio 0.17.7 model cache** (verified in
  `build/derived/SourcePackages/checkouts/FluidAudio`):
  `AsrModels.defaultCacheDirectory(for: .v3)` =
  `~/Library/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v3`
  (`MLModelConfigurationUtils.defaultModelsDirectory(for:)` +
  `Repo.parakeetV3.folderName`). `AsrModels.download(to:)` and
  `downloadAndLoad(to:)` accept a target directory, so downloads can land
  directly in our `models/parakeet/` — one copy, no silent cache reuse.
- **macOS 26 `TabView`** renders toolbar-style tabs as a Liquid Glass
  segmented control with text only (observed in the running 1.1.0). Per
  `docs/ui-prototype.md` "native wins"; whether `Tab(_:systemImage:)`
  surfaces icons in that control is verified once in plan 003 WP7.

## 2026-10-24 — decision 0005 facts

- **Parakeet TDT 0.6B v3 model card**
  (huggingface.co/nvidia/parakeet-tdt-0.6b-v3): 25 European languages with
  automatic language detection; there is no language prompt — the model
  cannot be told, restricted, or defaulted to a language. The 25:
  English, German, French, Spanish, Italian, Portuguese, Dutch, Polish,
  Russian, Ukrainian, Czech, Slovak, Hungarian, Romanian, Bulgarian,
  Croatian, Slovenian, Danish, Swedish, Finnish, Estonian, Latvian,
  Lithuanian, Greek, Maltese.
- **FluidAudio 0.17.7 checkout**
  (`build/derived/SourcePackages/checkouts/FluidAudio`):
  `AsrModels.defaultConfiguration()` uses `.cpuAndNeuralEngine` — Parakeet
  runs on the Apple Neural Engine via Core ML. Other local engines
  checked for Hindi coverage: Nemotron Multilingual (~40 languages incl.
  Hindi) is local-path-only — no HuggingFace repo, needs a Linux + CUDA
  conversion — not shippable today; Cohere Transcribe covers 14
  languages, no Hindi; SenseVoiceSmall claims "50+" but is strongest on
  zh/yue/en/ja/ko with no documented Hindi path.
- **Self-signed code-signing certificates** need `security
  add-trusted-cert` (a user trust-settings prompt on the login keychain)
  before `codesign` accepts them, and under Gatekeeper they give users
  nothing over ad-hoc — rejected (decision 0005 §1). The free Apple
  Development identity is issued by Apple, so it needs no trust change.
- **Memory footprint**: `task_info(TASK_VM_INFO).phys_footprint` is the
  figure Activity Monitor shows as "Memory"; used for About's "Super
  Yap memory" row.

## 2026-10-25 — AppKit menu + toolbar facts

- `NSToolbar` never materializes items from `insertItem(withItemIdentifier:)`
  alone: without an `NSToolbarDelegate` answering
  `toolbar(_:itemForItemIdentifier:willBeInsertedIntoToolbar:)` (plus
  `defaultItemIdentifiers`), custom items do not appear — only the
  synthesized flexible spaces render.
- Application key equivalents route through `NSApp.mainMenu`: a window
  with no Edit menu never receives ⌘V — `paste:` is a menu-item action,
  not a first-responder default. An app needs a real main menu (app /
  Edit / Window) for copy-paste to reach its own text fields.

## 2026-10-25 — Toolbar, recorder, glass, and engine-memory facts

- **Settings-style tab bars**: four separate `NSToolbarItem`s with
  `toolbarSelectableItemIdentifiers` = all ids +
  `window.toolbarStyle = .preference` give the System Settings look
  (selected item tinted, no sliding segmented strip). An
  `NSToolbarItemGroup(.selectOne)` renders a segmented control with a
  sliding glass highlight on macOS 26 — wrong idiom for settings tabs.
- **KeyboardShortcuts recorder pauses globally**: `RecorderCocoa`'s
  field sets `KeyboardShortcuts.isPaused = true` on
  `becomeFirstResponder` and false on end-editing; `isPaused` gates
  every `onKeyDown`/`onKeyUp` handler. Verified in
  `RecorderCocoa.swift` + `KeyboardShortcuts.swift` — pressing the
  active binding while recording cannot fire it. Its validator requires
  a non-Shift modifier or a bare F-key; Esc ends editing, Delete
  clears. `Recorder` persists through `KeyboardShortcuts.setShortcut`
  (the same `UserDefaults` key the service reads) and reports via
  `onChange`, so a service-level copy only needs `onChange`.
- **`NSGlassEffectView`** is the macOS 26 SDK's system glass container
  (corner radius, `contentView`, `tintColor`). Deployment target 14.0:
  every use needs `if #available(macOS 26, *)` and a drawn fallback.
- **Core ML and memory**: the Parakeet model's Core ML weights are
  memory-mapped from disk, and inference runs in the Neural Engine's
  separate system process — so the app's `phys_footprint` does not
  include the model. Unverified: no Apple doc found that states this
  directly; consistent with `task_info` footprint numbers observed on
  device. Treat as plausible, not proven.


## 2026-10-27 · Liquid Glass + accessibility verification

Sources checked for `docs/platform/native-ui.md`:

- `NSGlassEffectView` — AppKit class, available macOS 26.0+. Properties:
  `contentView`, `cornerRadius`, `tintColor`, `style` (regular/clear).
  Source: developer.apple.com AppKit reference (mirrored).
- `NSGlassEffectContainerView` — AppKit class, available macOS 26.0+.
  Merges descendant glass views within `spacing` into one sampling pass.
  Same source.
- `NSWorkspace` accessibility display options —
  `accessibilityDisplayShouldReduceTransparency`,
  `accessibilityDisplayShouldIncreaseContrast`,
  `accessibilityDisplayShouldDifferentiateWithoutColor`,
  `accessibilityDisplayShouldReduceMotion`, plus
  `isVoiceOverEnabled` (KVO-observable) and
  `NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification`.
  Source: AppKit API diffs + NSWorkspace documentation.
- **Unverified**: whether macOS exposes a Dynamic Type / system Bold
  Text path for AppKit text styles. No confirmed API found; left
  marked unverified in `docs/platform/native-ui.md`.


## 2026-10-29 · Agent tool support

Checked which agents read `AGENTS.md` and `.agents/skills/` for
`docs/ai/tool-config.md`:

- `AGENTS.md` read natively: Codex CLI, Cursor, GitHub Copilot,
  Windsurf/Devin Desktop, Cline, Roo Code, Kilo Code, OpenCode, Amp,
  Kiro, Jules. Claude Code reads it only when no `CLAUDE.md` exists;
  `@AGENTS.md` import covers it. Gemini CLI reads `GEMINI.md` unless
  `context.fileName` includes `AGENTS.md`.
  Sources: getaicodingagent.com config matrix; buildgist.com guide;
  agent-skill-creator cross-platform guide (github.com/FrancyJGLisboa).
- `.agents/skills/`: shared by ~20 agents including Codex, Cursor,
  Gemini CLI, GitHub Copilot, OpenCode, Cline, Roo Code, Kilo Code.
  Claude Code reads `.claude/skills/` instead; the repo provides no
  shim (founder 2026-11-02). Devin Desktop loads skills from
  `.agents/skills/` (verified 2026-11-02 in a Devin session).
  Source: cookiesforai.app skills-path guide; vercel-labs skills CLI
  supported-agents list.

**Unverified**: Windsurf `.agents/skills` fallback; Devin Desktop's
exact skills path (its docs reference `.devin/` conventions that may
predate the `.agents/` standard).

## WAV header layout (kept takes, crash-safe writer)

Canonical PCM WAV: RIFF chunk ("RIFF", riffSize = 36 + dataBytes at
offset 4, "WAVE"), "fmt " chunk size 16 (PCM 1, mono, 16000 Hz,
byteRate 32000, blockAlign 2, 16-bit), "data" chunk (dataBytes at
offset 40). All integers little-endian. Source: McGill Wave File
Specification (mmsp.ece.mcgill.ca/Documents/AudioFormats/WAVE/WAVE.html)
and wav.repair/articles/wav-header-byte-by-byte — verified 2026-11-06.

## Liquid Glass needs the key window

`glassEffect` / `NSGlassEffectView` renders its full material (lens,
rim, `.clear`) only in the key window; in a borderless non-key
floating panel it renders the flat inactive form, and `.clear` looks
like `.regular`. Making the panel key (`canBecomeKey`) restores the
material but the panel then takes keyboard input (nonactivating
panels receive keys without activating the app), so the indicator
keeps the inactive glass. No public API toggles a window's active
appearance; `.environment(\.controlActiveState, .key)` affects
controls, not the glass. Verified on macOS 27.0.1, Xcode 27.2,
2026-11-08.

## 2026-11-24 — FluidAudio 0.17.7 pinned APIs for the first-run fix

Read directly from the checkout at
`build/derived/SourcePackages/checkouts/FluidAudio` (pin unchanged):

- **`AsrModels.loadLocal(from:version:encoderPrecision:)`** — public;
  loads an already-downloaded v3 variant from a repository directory
  without touching `ModelHub`. This is the engine's runtime
  "prepare": the store calls it after install and at launch for a
  verified install, so a press never pays a first-time load.
- **`AsrModels.download(to:version:encoderPrecision:progressHandler:)`** — the
  `progressHandler` receives `DownloadProgress`, whose `phase` is
  `.listing`, `.downloading(completedFiles, totalFiles)` or
  `.compiling`, and whose `fractionCompleted` is byte-weighted over
  the file set *of that stream* — not a whole-install fraction.
  Super Yap maps phases to `ModelDownloadEvent`
  (`.transferring(fraction:)` / `.finishing`) at the
  `ParakeetModelDownload` seam; the first actual required-set
  transfer occupies `0…0.5` of that fraction, so UI progress caps at
  99 % and stays indeterminate for cached/unknown-total callbacks.
- **`ModelHub`** drives the transfer and reports per operation;
  there is no overall-byte API — the store never invents byte counts
  (catalog "About NNN MB" is a pre-download estimate only).

### 2026-11-24 — WP3 attribution/NOTICE grounding (verified in pinned checkouts)

- Model provenance for UI and NOTICE: upstream card
  `huggingface.co/nvidia/parakeet-tdt-0.6b-v3`, runtime file from
  `huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml` (int8
  encoder), license CC BY 4.0
  (`creativecommons.org/licenses/by/4.0/`). The download API in the
  pinned 0.17.7 checkout is
  `AsrModels.download(to:version:encoderPrecision:progressHandler:)`
  (no `repo:` argument); local prepare is
  `AsrModels.loadLocal(from:version:encoderPrecision:)`.
- `FluidAudio/LICENSE` is Apache-2.0; no root NOTICE file exists.
  `FluidAudio/ThirdPartyLicenses/` carries the upstream inventory
  verbatim: `fastcluster-LICENSE.md`, `NemoTextProcessing-LICENSE.md`,
  `JapaneseG2P-LICENSE.md`, `KokoroAneSpanishFrenchG2P-LICENSE.md`,
  `vbx-LICENSE.md`, and `KokoroANE-v3/` (`NOTICE`,
  `conversion-LICENSE`, `mattmireles-LICENSE`). The package links
  `FastClusterWrapper` and `MachTaskSelfWrapper`; the resource bundle
  includes LuxTTS lexicon/aux data — the NOTICE labels all of this as
  the packaged library's inventory, not features Super Yap uses.
- `KeyboardShortcuts/license` is MIT (sindresorhus, tag 1.10.0).
