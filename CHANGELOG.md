# Changelog

## [Unreleased]
### Added

- Optionally start with default settings while keeping Parakeet and word counts after an upgrade.

### Changed

- Store word counts separately from transcript history.
- Group model credits in Overview and show where Parakeet processes your audio.
- Label the build number explicitly in Overview.
- Show the version and build number in the installer filename and Introduction.

### Fixed

- Avoid a crash while handling keyboard events for the global shortcut.
- Point the Overview GitHub link to Superloom's source repository.

### Removed

## [1.0.2] - 2026-12-05
### Fixed

- Replay the Overview icon's brief pulse when returning to the tab.

## [1.0.1] - 2026-12-03
### Added

- Start dictation from an optional Floating Mic Button.

### Changed

- Show model download progress separately from on-device preparation.

### Fixed

- Prevent a Swift runtime crash when opening the menu bar menu.
- Prepare the speech model before the first take.
- Keep transcripts in History when the paste target changes.
- Keep model cleanup inside Super Yap's own model folder.

### Removed

## [1.0.0] - 2026-11-12
### Added

- Hotkey → record → Parakeet v3 on-device → paste at the cursor.
- Recording pill in three styles (Live words · Waveform · Particles)
  on system Liquid Glass with a frosted fallback below macOS 26.
- One window: Overview · Settings · History · Practice.
- Recordings kept on disk until transcribed; History shows them.
- Stats: last utterances plus today / 7 days / all-time word counts.
