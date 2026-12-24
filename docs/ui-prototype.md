# Native UI Review

The native sample (`scripts/sample-ui.sh`, decision 0007) runs the real
app views with fixture data. It is the approval artifact. Use the native
capture commands for visual evidence. The web prototype is not part of
the source tree or release.

## Change process (every UI change, any size)

The native sample app (`scripts/sample-ui.sh`) is the approval
artifact — a browser mockup cannot render the system's Liquid Glass
(decision 0007). Order:

1. Wire the change into the sample and review it running — copy, icon,
   color, spacing, a new state, a menu item, all of it.
2. When approved: update `docs/copy.md`, `docs/ui.md`, and when a
   click's behavior changes, `docs/flows.md` (and `docs/ui-motion.md`
   for motion).
3. Recapture only changed native evidence, and record the review in
   `design/CHANGELOG.md`. Captured surfaces are never hand-drawn.
4. Only then wire the approved variant into the production app.
