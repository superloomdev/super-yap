# Versioning, Changelog, Builds & Publishing

> Mixed audience. These are fixed decisions. Agents follow them exactly.

## Version number: `MAJOR.MINOR.PATCH`

One source of truth: the file `version` at the repo root, containing only the
version string (e.g. `1.0.0`). Nothing else stores the version — `project.yml`
reads it into `MARKETING_VERSION` at generate time, and the About screen reads
`CFBundleShortVersionString` at runtime.

| Part | When it changes | Who changes it | Resets |
|---|---|---|---|
| **MAJOR** | Major feature changes, or anything breaking: settings/stats file format changes without migration, dropped macOS version, dropped architecture, removed engine, changed hotkey semantics | human decision, `scripts/bump.sh major` | MINOR→0, PATCH→0 |
| **MINOR** | New user-visible feature or capability, backward-compatible (new engine, new menu item, new setting) | human decision, `scripts/bump.sh minor` | PATCH→0 |
| **PATCH** | **Every release build.** `scripts/release.sh` increments it automatically. Bug fixes, refactors, docs, dependency bumps all land here | automatic | — |

Rules:

- Versions start at `1.0.0`. The first release build is `1.0.0` —
  `release.sh` only bumps PATCH when the current `version` already has a
  release tag, so an untagged seed version ships as-is. There is no 0.x
  phase.
- Debug builds (`scripts/build.sh`) never touch `version`.
- Build number (`CFBundleVersion`) = 7 + the number of commits reachable
  from `HEAD`. Use a full checkout for release builds. The first commit
  generates build 8, above the previously distributed build 7.
- `release.sh` creates an annotated `vMAJOR.MINOR.PATCH` tag for a DMG
  release. Public .pkg releases use `vX.Y.Z-build-N` on the build's
  source commit. Push tags only when SJ explicitly asks.

## Changelog

`CHANGELOG.md` at repo root, Keep-a-Changelog format:

```markdown
# Changelog

## [Unreleased]
### Added
- …
### Changed
### Fixed
### Removed

## [1.0.0] - 2026-10-30
### Added
- Initial dictation loop …
```

Rules:

- Every user-visible change adds a line under `[Unreleased]` **in the same
  commit** as the code change. No separate "update changelog" commits.
- Lines are written for users, not developers: "Indicator does not appears
  on the wrong screen" — not "fix NSScreen lookup in IndicatorPanel".
- Internal refactors, test-only changes, and CI changes do not get changelog
  lines.
- `release.sh` renames `[Unreleased]` to `[X.Y.Z] - YYYY-MM-DD` and inserts a
  fresh empty `[Unreleased]` block above it. The release commit is
  `chore(release): vX.Y.Z`.

## Commits

Conventional Commits. Types in use: `feat`, `fix`, `docs`, `refactor`, `test`,
`chore`, `build`. Scope optional (`feat(indicator): …`). Breaking changes add `!`
(`feat!: …`) and a `BREAKING CHANGE:` footer — those are the MAJOR signals.

## Build output

Everything build-related goes under `build/` (gitignored). Nothing is written
anywhere else.

```
build/
├── debug/        Super Yap.app          ← scripts/build.sh
├── release/      Super Yap.app          ← scripts/release.sh (arm64)
├── dist/         super-yap-X.Y.Z-arm64.dmg  (app + Applications alias)
│                 SHA256SUMS
├── derived/      Xcode DerivedData (kept here, not ~/Library)
└── .metadata_never_index                  ← keeps build products out of Spotlight
```

The product is **`Super Yap.app`** (`PRODUCT_NAME: "Super Yap"`,
module stays `SuperYap`, bundle id `co.superloom.superyap`). Build
products are unregistered from LaunchServices after each build so they
never appear in Finder/Spotlight/System Settings (pitfall P13).

### Standalone installer

`scripts/build-installer.sh` builds a Release app under
`build/installer-derived/Build/Products/Release/` and hands it to
`scripts/package-pkg.sh`, which also accepts any prebuilt Release app
(`scripts/package-pkg.sh '/path/to/Super Yap.app'`). The packager
verifies the built app (bundle ID, version, arm64, minimum OS,
signature, entitlements, NOTICE, and distribution link metadata). The default output
is an unsigned preview at
`build/dist/super-yap-X.Y.Z-build-N-arm64-installer-preview.pkg`; the signed
mode writes `super-yap-X.Y.Z-build-N-arm64.pkg`, each with a `.sha256` sidecar.
The script refuses to overwrite existing artifacts. Set `SY_BUILD_DIR`
to place all build output elsewhere.

A `.pkg` opens directly in macOS Installer — no image to mount or eject.
Installer requires Super Yap to quit if it is running, then replaces
the app bundle in /Applications. No manual uninstall is needed. The
package ships no install scripts. The optional cleanup is offered
inside the app on first launch after an upgrade.

The master in `build/dist` is never the copy handed to Installer — test
on an isolated Mac or VM with a disposable copy. macOS decides whether
it offers Move to Trash; the package synthesizes no origin metadata.

The `.pkg` recipe is separate from `scripts/release.sh`, which only
produces the drag-to-Applications DMG and the annotated tag. Neither
script calls the other.

For a new installer preview, advance PATCH in `version` before
running `scripts/build-installer.sh`. A preview does not create a tag.

The Installer Introduction tells people where the app goes, how to
begin, and what Super Yap does. Continue is the only forward action.
Both names and the Introduction label use the version and build from
the packaged app. Keep the exact package and checksum filenames when
updating the website download link.
The About preview reads its build-credit link from
`resources/DistributionLinks.plist`. That link does not control
copyright, the Apple Developer Team ID, signing certificates, or the
bundle ID.

### Website capture handoff

`scripts/build-installer.sh` (preview and `--public`) also exports the
website capture set to `build/dist/super-yap-X.Y.Z-build-N-captures/`:

- `window-overview.png`, `window-overview-expanded.png`,
  `window-settings.png`, `window-settings-indicator.png`,
  `window-history.png`, `window-practice.png`, `window-onboarding.png`
- `loop-live-words.mp4`, `loop-waveform.mp4`, `loop-particles.mp4`

The captures come from the native sample's fixture data only; no user
data, no real audio. The sample's bundle version and build are compared
against the installer's app through their Info.plists before capture
starts; the Overview window shows that version (other app views do not
show it, by design). Clips are recorded at original size and stream-copied
into .mp4, with no scaling or re-encoding. The versioned set is not copied
into the installer package. A capture failure stops the build before the
package step. An existing captures directory is never replaced; for a
second run of the same version and build use another `SY_BUILD_DIR`.

Repeatable order for a handoff: commit the source for the candidate
version/build, run `scripts/lint.sh` and `scripts/test.sh`, then
`scripts/build-installer.sh` (or `--public`). Inspect all ten captures
(visible Overview version and labeled build number, neutral sample data,
stable names, nothing else on screen) plus the .pkg and its checksum.
Send the captures folder to the website team after review. Publish the
installer separately using the GitHub Release steps below.

Captures need an unlocked macOS GUI session on the primary display with
Screen Recording granted to the runner, and the same macOS, scale,
appearance, and locale for consistent output. Do not change global
settings for them; stop on a missing capture. Raw screen recordings are
not expected to be bitwise identical between builds.

Recovery: if the capture set is missing but the exact build exists, run:

```bash
scripts/capture-ui.sh \
  --release-output build/dist/super-yap-X.Y.Z-build-N-captures \
  --match-app '/path/to/verified/Super Yap.app'
```

The version/build check must match; `--match-app` never installs the app.

### Publish the installer on GitHub

After capture review and SJ's approval, publish every public installer
build on [Super Yap GitHub Releases](https://github.com/superloomdev/super-yap/releases).
The website links directly to the release asset; it does not host the .pkg.

1. Check the installer checksum and the payload's version and build.
   Record the commit used to build the installer.
2. Create a draft release. Tag that exact commit as `vX.Y.Z-build-N`.
   Title the release `Super Yap X.Y.Z (build N)`.
3. Attach the verified .pkg and its .sha256 sidecar. Keep both filenames
   and their contents exactly as built. Do not attach the captures.
4. Write a few plain lines on what changed. For an unsigned preview,
   state that it is unsigned and not notarized. Tell users to open the
   .pkg, then go to System Settings → Privacy & Security → Open Anyway
   if macOS blocks it. Link to the [install guide](user-guide/install.md#if-macos-blocks-the-unsigned-preview).
5. Verify the draft's target commit and both assets, then publish it.
6. Verify the public download and checksum. Give SJ the direct asset
   download URL and the matching captures folder for the website.

## Scripts (contract)

| Script | Does | Must not |
|---|---|---|
| `scripts/generate.sh` | `xcodegen generate` with version + `SY_SIGN_IDENTITY` (default `-`) injected; writes `build/.metadata_never_index` | — |
| `scripts/build.sh` | signed debug build for current arch → `build/debug/`; `lsregister -u` the product | bump version |
| `scripts/test.sh` | run all Swift Testing suites; exit non-zero on failure | skip tests |
| `scripts/lint.sh` | `swiftformat --lint` + `swiftlint --strict` + em-dash-in-string check; `--fix` flag applies formatting | — |
| `scripts/bump.sh major\|minor` | edit `version`, commit `chore: bump version to X.Y.0` | run a build |
| `scripts/release.sh` | lint → test → bump PATCH → arm64 release build → sign with `SY_SIGN_IDENTITY` (ad-hoc when unset) → drag-to-Applications DMG + SHA256SUMS → changelog roll → release commit → annotated tag | push to any remote |
| `scripts/package-pkg.sh` | verify built app → unsigned preview or signed, notarized `--public` `.pkg` + checksum under `build/dist` | overwrite existing artifacts, install, or publish |
| `scripts/build-installer.sh [--public]` | Release build → unsigned ad-hoc or Developer ID-signed/packaged/notarized `.pkg` | bump version, commit, tag, install, or publish |
| `scripts/clean.sh` | delete `build/` | — |
| `scripts/dev-reset.sh` | `lsregister -u` stale app copies, `tccutil reset` Microphone + Accessibility, delete `build/`; `--data` also deletes the app-data folder and old defaults | touch `/Applications` |

All scripts: `#!/usr/bin/env bash`, `set -euo pipefail`, run from any cwd
(they `cd` to repo root), print what they do, no colors required.

## Signing & notarization

### Unsigned ad-hoc build

```bash
scripts/lint.sh
scripts/test.sh
scripts/build-installer.sh
```

No Apple account or sign-in is required for signing: the app is
ad-hoc signed and the .pkg is unsigned and not notarized. Publish it only
when SJ approves it as an unsigned preview.
A full Xcode install plus XcodeGen is required (`docs/dev-environment.md`).
Old copies may need fresh Microphone/Accessibility grants.

### Developer ID build for website distribution

Prerequisites, all outside the repo:

- An active Apple Developer Program membership under the intended
  team. Sign in on the developer portal (or Xcode Settings → Accounts
  with the team account for certificate setup). Creating local
  Developer ID certificates requires the Account Holder role.
- A **Developer ID Application** and a **Developer ID Installer**
  certificate, each with its private key, in an unlocked keychain.
  Import an authorized identity from another Mac if needed — a `.cer`
  file alone carries no private key. No Apple Development certificate
  and no Mac App Store upload.
- Check what the keychain holds:

  ```bash
  security find-identity -v -p codesigning   # app identities
  security find-identity -v                  # installer identities
  ```

- One interactive setup stores the notary credentials in Keychain —
  an app-specific password, not the account password:

  ```bash
  xcrun notarytool store-credentials "super-yap-notary" \
    --apple-id "YOUR_APPLE_ACCOUNT" --team-id "YOUR_TEAM_ID"
  ```

- An Xcode login alone installs neither identities nor the notary
  profile; after setup the CLI reads everything from Keychain. Users
  of the app need no Apple account.
- `__dev__/release.env` holds only placeholders — names, never
  secrets or files:

  ```bash
  SY_SIGN_IDENTITY='Developer ID Application: YOUR TEAM (YOURTEAMID)'
  SY_INSTALLER_IDENTITY='Developer ID Installer: YOUR TEAM (YOURTEAMID)'
  SY_NOTARY_PROFILE='super-yap-notary'
  ```

`scripts/build-installer.sh --public` then compiles a timestamped,
hardened-runtime Release app via Xcode and the packager signs the
`.pkg`, submits it to Apple's notary service, requires `Accepted`,
staples and validates the ticket, and checks Gatekeeper. Nothing is
installed or published.

### Permission continuity

- Moving from an ad-hoc copy to a Developer ID build may prompt for
  Microphone and Accessibility once.
- Keeping the same Developer ID team, bundle ID, and the default
  designated requirement lets macOS retain grants on normal upgrades —
  choose **Keep My Data**. There is no guarantee when the user or an
  admin revoked or reset the grants.
- **Clean Upgrade** explicitly clears those grants even on a signed
  build — that is by design, not a fault. Never run `dev-reset.sh` to
  chase continuity.
- An Account Holder change inside the same team keeps the Team ID and
  requirement. A new Team ID — including an MIT fork — changes the
  signing requirement; expect fresh grants. Fork authors sign with
  their own team and use unique app and installer IDs (coordinate
  `project.yml`, the package script, and any app-specific cleanup
  references), retain the MIT notice and the model/dependency
  attributions; no inherited grants and no Superloom credentials.
- `codesign --display -r - '/path/to/Super Yap.app'` on the old and
  new copies is an optional comparison; a real fresh-install and
  upgrade smoke on an isolated Mac or VM is the check that counts.
- Keep membership and certificates current for future releases. Expiry
  is not a remote kill switch for installed copies. Revocation is
  different and can block fresh installs. Keep trusted timestamps and
  smoke-test an old download before relying on it after expiry or
  before publication.

## Publishing

- Get updates from the website at `https://super-yap.superloom.co`. The
  website links to the exact GitHub Release asset. There is no auto-updater.
- Before a regular signed release, test a fresh download and an upgrade
  on an isolated Mac or VM. Release scripts do not upload or push.
- The website update is separate and manual.

## Branching

- `main` is always buildable. Work happens on short-lived branches
  (`feat/…`, `fix/…`), merged by squash or fast-forward. No long-lived dev
  branch — the project is too small for it.
- Push branches or tags only when SJ asks and only to `origin`
  (`superloomdev/super-yap`). Never force-push. SJ controls repository
  visibility.
