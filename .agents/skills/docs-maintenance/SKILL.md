---
name: docs-maintenance
description: How to update Super Yap docs/specs when behavior, dependencies, or platform APIs change. Use when a code change implies a doc change, when asked to refresh specs, or when picking up a spec task.
---

# Docs maintenance

Read `docs/principles/documentation.md` first — it defines the two writing styles
(human prose vs STE-lite) and the update loop. This skill is the checklist.

## When to run

- A dependency version changes → re-check its docs, update specs that cite it.
- An API surface we spec'd changes (FluidAudio, KeyboardShortcuts, whisper.cpp).
- A new macOS version changes a behavior we rely on (AppKit threading,
  permission flows, NSPanel quirks).
- An animation/timing or state handover changes → update `docs/ui-motion.md`
  (durations table + per-surface handover tables) in the same commit.
- A user-visible behavior, setting, limit, or label changes → update
  `docs/user-guide/` (end-user manual; the website is generated from it).
- User asks to refresh/audit the docs.

## Procedure

1. Open `docs/research.md`. Find the source that established the current text.
2. Re-fetch that source (context7 for library docs → official docs → repo
   README → web search, in that order).
3. Update the spec text. Keep the style rules: humans get prose, agents get
   STE-lite (short imperative sentences, tables, controlled vocabulary).
4. Add a dated entry to `docs/research.md` saying what changed and why.
5. If the change alters a requirement in `SPEC.md`, keep RFC-2119 words
   (must/should/may) precise.

## Do not

- Do not write doc text from memory about a third-party API — always verify.
- Do not copy code from other projects; this project is MIT and every dependency must be permissively licensed.
- Do not grow `AGENTS.md` past ~250 lines; move detail into `docs/`.
- Do not add docs for one-off answers. Docs cover recurring things only.

File shape and naming rules: `docs/platform/swift-code-shape.md`.
Settled micro-decisions: `docs/conventions.md`.
