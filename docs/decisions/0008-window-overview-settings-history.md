# 0008 · Window: Overview · Settings · History

Date: 2026-10-27 · Status: accepted · Implemented by: `plan 004 (local)` WP2 · Amends 0003 (tab set; About content)

## Context

Home mixed settings, banners, and stats. Permissions lived on a separate
tab that duplicated Home's banners. About held app facts plus Uninstall.
The founder wants the window to open on a calm page when the app works,
and on the place to fix things when it does not.

## Decision

- Three tabs, in order: **Overview** (`waveform.circle`) · **Settings**
  (`gearshape`) · **History** (`clock.arrow.circlepath`). The words
  "Home", "Permissions tab", and "About tab" leave the UI.
- **Start tab, no memory:** when the window opens without an explicit
  target (launch, Dock reopen, after onboarding), it shows Overview if
  Microphone is granted, Accessibility is trusted, and the model is
  installed; otherwise Settings. An explicit target (menu Settings,
  status bar item, Open Settings button) always wins.
- **Overview** = the former About: a live animated mark (SF Symbol
  `waveform`, variable-color, static under Reduce Motion), name,
  version, links; one status line ("Great, everything is working." /
  getting ready / needs attention + Open Settings); the Privacy card;
  then **Show More** reveals Speech recognition, This Mac, Storage
  (Uninstall, Remove All Data…), Limits. Collapsed every time.
- **Settings** = one screen: Speech recognition model (green when
  installed) → Permissions (missing rows amber-tinted, granted green) →
  Dictation → General → **Reset to Default Settings…**. No banners, no
  stats.
- **Reset** restores shortcut, recording indicator, waveform, sound,
  clipboard, and Open at login (off). Model, permissions, history, and
  onboarding record are untouched. Confirmation first.
- History is unchanged and owns the stats.

## Consequences

- Home banners and the Permissions tab are deleted; `PermissionRow`
  stays, used by onboarding and Settings.
- The Limits box lives on Overview behind Show More.
- Docs that name tabs (`SPEC.md`, `AGENTS.md`, `docs/ui.md`,
  `docs/copy.md`, `docs/flows.md`, `docs/permissions.md`,
  `docs/models.md`) follow this record.

## Amendment (2026-10-29, founder)

A fourth tab **Practice** was added after the 2.4.1 real-app review:
a live mic-level meter plus a multi-line editor to dictate into,
replacing the onboarding try-it row. Tab order is now Overview ·
Settings · History · Practice.
