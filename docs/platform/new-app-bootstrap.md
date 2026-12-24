# New app bootstrap

Starting a new native Mac app from this repo as the reference.

## What to copy

| Artifact | Source |
|---|---|
| Principles | `docs/principles/` (unchanged) |
| Platform layer | `docs/platform/` (unchanged) |
| Agent files | `AGENTS.md` (adapt commands + file map), `.agents/skills/` |
| Skills | `.agents/skills/` |
| Scripts | `scripts/` (adjust names) |
| Lint | `.swiftformat`, `.swiftlint.yml` |
| Project | `project.yml` pattern (XcodeGen) |
| House palette | `docs/platform/native-ui.md` |

## What to replace

- `SPEC.md`, product docs under `docs/` (architecture, ui, copy, flows,
  permissions, models, research, decisions, plans), `design/`,
  `README.md`, `CONTRIBUTING.md`.
- Module catalog in `docs/architecture.md`: one row per new module,
  each with protocol + fake + tests planned before code.
- Bundle id, signing identity, `version` (start `1.0.0`).

## Steps

1. `git init` locally. Ask the founder whether the project stays
   offline; add a remote only with explicit instruction.
2. Copy the "What to copy" set.
3. Write `SPEC.md` first: what the app does, non-negotiables, limits.
4. Write `docs/architecture.md` module catalog, then implement modules
   in contract order: protocol, production type, fake, tests, docs.
5. `docs/decisions/` starts at `0001`; plans live in `__dev__/plans/` at `001` (local only).
6. Keep the house style: native-first UI, house palette, sample-first
   UI approval, one permission owner, injected clock, no crashes on
   missing permissions.
