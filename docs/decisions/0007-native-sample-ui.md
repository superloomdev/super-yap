# 0007 — the native sample app is the UI approval artifact

Status: accepted · 2026-10-25

> Current workflow: see [Native UI Review](../ui-prototype.md). The historical HTML mockup is retired.

## Decision

`SuperYapSample`, a separate debug-only app target
(`co.superloom.superyap.sample`), is the approval artifact for UI
changes. It compiles the real `sources/` (everything but `sources/app`)
against sample services and opens the real window, pill, and menu bar
with believable data. `design/mockup/` is updated *after* approval to
document the approved UI.

## Why

- A browser mockup cannot render the system's Liquid Glass (toolbar,
  `NSGlassEffectView`, `.glassProminent` buttons) — it can only
  approximate it. Approving pixels in HTML and shipping a different
  material in AppKit produced exactly the mismatches this package fixes.
- The sample exercises the real code paths (same views, same view
  models, same indicator pipeline) with no microphone, Accessibility,
  or model download, so every state — including hover, error, and
  `noPermission` — can be seen on demand.
- The HTML mockup stays useful as documentation of the approved look;
  it is no longer the pre-implementation gate.

## Process (supersedes mockup-first for visual changes)

1. Wire the change into the sample (`sample-ui.sh` builds + launches).
2. Review the running sample; iterate on it directly.
3. When approved: update `docs/copy.md`/`docs/ui.md`/`docs/ui-motion.md`
   and `design/mockup/` + `design/CHANGELOG.md`, then wire to
   production code if the sample ran a variant.
