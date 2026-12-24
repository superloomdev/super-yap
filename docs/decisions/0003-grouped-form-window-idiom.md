# 0003 — Window idiom: grouped forms + status bar

Date: 2026-10-24 · Status: accepted · Implemented by: `plan 002 (local)` WP4–WP7

## Context

v1.0's window used `GroupBox` cards on a plain background with a row of
status dots. The founder's review: flat, "boring", status reads as tags,
granted/needed states look alike. Apple's HIG and the community
HIG-extras (sindresorhus) prescribe `Form` + `.formStyle(.grouped)` +
`Section` for settings windows.

## Decision

- Every tab is a `Form` with `.formStyle(.grouped)` and
  `.toggleStyle(.switch)` — the System Settings idiom. Window 640×520
  minimum, resizable, native toolbar-style tabs.
- A **status bar** (28 pt, bottom, all tabs) carries the three readiness
  items — Microphone, Accessibility, model — green check / red cross /
  neutral downloading; each item is a button to the tab that fixes it.
- One shared **permission row** component for onboarding and the
  Permissions tab: granted = green check + green text + tiny tertiary
  link; needed/denied = colored badge + bordered action button.
- Hotkey is shown as **keycaps** joined by `+`, with an explicit
  Change → record → Save/Cancel flow (no third-party recorder view).
- About = hero + Privacy card + This Mac + How it works (the former
  "Fine print", values still from code constants).
- Mockup first: layout/state changes go to `design/mockup/` before Swift.

## Consequences

- No custom backgrounds, materials, or colors beyond system semantic
  colors and the brand color; accessibility text sizes scale via the
  grouped form.
- `KeyboardShortcuts.Recorder` is no longer used; the package stays for
  shortcut capture/registration only.
