# 0002 — Brand: "Super Yap", five-bar mark, one glyph family

Date: 2026-10-24 · Status: accepted · Implemented by: `plan 002 (local)` WP8

## Context

The product needed its public name and a mark that reads at menu-bar
size. Constraints: common words a speech engine spells reliably when
users dictate about the app, no live trademark conflict in the category,
and a name that fits the Superloom family.

## Decision

- Public name **"Super Yap"** (two words): `PRODUCT_NAME`,
  `CFBundleDisplayName`, `Super Yap.app`, window titles, all copy.
  Identifiers use the closed form `SuperYap` (project, targets, Swift
  module, app-support folder) and the bundle id `co.superloom.superyap`.
- "Yap" is exactly what the user does; "Super" is the Superloom family
  prefix. Both are common words engines spell reliably. Spelled Yap,
  never Yapp. Checked App Store, GitHub and domains for collisions;
  Yap Inc.'s YAP marks are cancelled.
- The mark: **five uneven waveform bars trailing into two dots** —
  voice turning into the dotted quiet line the pill draws between
  phrases (founder pick "C3", 2026-11-03, from 16 variants). The rhythm
  is our own; SF Symbols may not be used in app icons.
- App icon: `resources/AppIcon.icon`, an Icon Composer (Liquid Glass)
  package on the indigo automatic gradient; `actool` emits the macOS
  14–25 `AppIcon.icns` fallback from the same file. Bars are solid with
  specular and a neutral shadow. Tried and dropped: a frosted capsule
  behind the bars (read as an odd pill), seven symmetric bars (read as
  a dumbbell).
- Menu bar icon: the same bar glyph as a template image; the recording
  state animates it (~8 fps, static under Reduce Motion). No `mic`
  symbol in the brand.

## Consequences

- Scripts quote every `.app` path. DMG file names are `super-yap-*`.
- `scripts/make-icon.swift` draws only the menu-bar glyph family; the
  app icon is authored in the `.icon` package.
