# 0004 — Stable signing identity; all app data in one folder

Date: 2026-10-24 · Status: accepted; **§1 superseded by decision 0005** (self-signed certificates rejected; dev builds use the free Apple Development identity, release stays ad-hoc until a Developer ID) · Implemented by: `plan 003 (local)` WP2, WP3, WP9

## Context

The first hands-on test of 1.1.0 found permissions "granted in System
Settings but Needed in the app", duplicate "Super Yap" entries in
Settings, and settings surviving an uninstall. Root causes: (1) every
build was ad-hoc signed, so macOS TCC treated each rebuild as a new app
and the stored grant no longer matched; (2) `hasCompletedOnboarding` and
other preferences live in `~/Library/Preferences/co.superloom.superyap.plist`
via `UserDefaults`, which trashing the app does not remove. macOS gives
an app no hook when it is dragged to the Trash, so "delete everything on
uninstall" cannot be automatic.

## Decision

1. **Every build is signed with a stable identity.** Developer ID when the
   founder has one (`SY_SIGN_IDENTITY`); otherwise a self-signed
   "Super Yap Dev" code-signing certificate created once by
   `scripts/dev-cert.sh` and used by `build.sh`, `test.sh`, `release.sh`.
   Ad-hoc (`-`) is no longer a default anywhere.
2. **The product is `Super Yap.app`** (`PRODUCT_NAME`), module
   `SuperYap`, bundle id `co.superloom.superyap`. One name everywhere:
   Finder, DMG, System Settings, Dock, About, menu.
3. **All app data lives under `~/Library/Application Support/SuperYap/`:**
   `settings.json` (replaces `UserDefaults` for our keys), `stats.json`,
   `models/`. `KeyboardShortcuts` keeps its own `UserDefaults` key; the
   settings file holds the serialized binding as today and re-applies it.
   Removing that one folder is a complete reset. About's "How it works"
   gets an **Uninstall** row stating this, with a **Remove All Data…**
   button (confirm → delete the folder → quit).
4. **Onboarding returns at every launch while a required permission is
   missing.** "Skip for now" hides it for the session only; "Continue"
   (both granted) ends it for good. A fresh data folder is a fresh start.
5. **Build products are never Finder/Spotlight citizens.** `build/` carries
   a `.metadata_never_index` marker and each script unregisters its
   product with `lsregister -u` after building; `scripts/dev-reset.sh`
   unregisters stale copies, resets TCC for the bundle id, and deletes
   `build/`.

## Consequences

- A permission granted once survives every rebuild; System Settings shows
  one "Super Yap" with the current icon.
- Users can fully uninstall with two drags (app + one folder); the app
  can reset itself from About.
- `SettingsService` gains a JSON file store behind the existing
  `KeyValueStoring` seam; existing `UserDefaults` values are migrated
  once on first launch and then ignored.
- No automatic cleanup on trash: that is a macOS limitation, documented in
  About and `docs/ui.md`.
