# Principles

Universal engineering rules for this repository and for future projects
built in the same house style. Language-free. The Swift + macOS layer
lives in `docs/platform/`. Agent operation lives in `docs/ai/` (planned;
today `AGENTS.md` plus `.agents/skills/` cover that role).

Engineering principles adapted from superloom.dev.

Each document follows the same shape: the rule first, the reason second,
an example only when the text alone is not enough.

| Document | Covers |
|---|---|
| [engineering-philosophy.md](engineering-philosophy.md) | The convictions every other rule serves |
| [module-design.md](module-design.md) | What a module is, and what ships with it |
| [errors.md](errors.md) | Error categories and their Swift disposals |
| [testing.md](testing.md) | Test doctrine, doubles, and assertion rules |
| [documentation.md](documentation.md) | How every document in this repo is written |
| [git-and-licensing.md](git-and-licensing.md) | Git discipline, attribution, originality, licenses |

## Placement: where knowledge goes

Every piece of knowledge has one canonical home. Do not duplicate it.

| Kind of knowledge | Canonical home |
|---|---|
| Universal engineering rule | `docs/principles/` |
| Swift + macOS implementation rule | `docs/platform/` |
| Agent operation rule or procedure | `AGENTS.md`, `.agents/skills/` |
| Product requirement | `SPEC.md` |
| Module structure and data flow | `docs/architecture.md` |
| UI, copy, flows, motion, permissions, models | the matching `docs/*.md` |
| A settled micro-decision | `docs/conventions.md` |
| A decision that must not be re-litigated | `docs/decisions/` |
| One iteration of work | `__dev__/plans/` |
| A verified external fact or source | `docs/research.md` |
| A failure that was diagnosed and fixed | `docs/dev-environment.md` (pitfalls) |
| Platform and dependency references | `docs/references.md` |
| Dependency licenses | `docs/legal.md` |
| Machine-local config, secrets, scratch | `__dev__/` (untracked) |

If a fact belongs in two places, put it in the canonical home and link
from the other.
