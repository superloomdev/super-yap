# Agent operation

How an agent works on this repository across sessions and model tiers.

## Session start

At the first message of a session, or when the founder says "start",
reply with at most 6 short lines. The exact block lives at the top of
`AGENTS.md`. Nothing else until the founder speaks.

If the person seems new to the repo, add one line: "Everything this
project needs is in the repo. Tell me the feature and I will build it
the house way." Then short, plain sentences; minimum text; tags over
paragraphs.

## Model vocabulary

| Mode | Meaning |
|---|---|
| **High** | High-tier model alone: plans, standards, reviews, hard design |
| **Low** | Low-tier model alone: executes plan steps exactly as written. Stops at founder decisions and `>>> SWITCH <<<` markers. Never improvises design; logs judgment calls to `__dev__/notes/questions.md` |
| **Fusion** | High-tier lead + low-tier sidekick in one session. Lead plans, decides, reviews diffs, talks to the founder. Sidekick implements and verifies. Briefs are self-contained because the sidekick's context is smaller |

Plan steps carry `[HIGH]` / `[LOW]` tags. A `>>> SWITCH <<<` line means
stop; the founder swaps tiers and says "continue".

## Cheap scan guide

- Read `AGENTS.md` first, then this section, then the current plan row.
- `git ls-files` for structure; never list `build/`, `*.xcodeproj`,
  `__dev__/tools`.
- `CHANGELOG.md`: top 40 lines only.
- `docs/research.md` and `docs/decisions/` only on demand.
- Before editing a module: read its folder and its tests.
- Generate new files from the skeletons in
  `docs/platform/swift-code-shape.md`, never from a sibling.

## Plans

Plans live under `__dev__/plans/`, numbered `NNN-name.md`, never
renamed — local only, never committed. `__dev__/plans/README.md` names the current plan. Plans
are deliberate: an open-source repo keeps its working history visible
instead of losing it in untracked files.

## Autonomy

- **Pre-authorized:** edits inside the plan's scope, lint and test
  loops, local commits on the working branch when the plan says so.
- **Explicit owner request only:** add the approved `origin` or push to it.
  See [Git and licensing](../principles/git-and-licensing.md).
- **Never authorized:** other remotes, force-push, history rewrite,
  `rm -rf` outside `build/`, signing identity changes, release publishing.

## Pitfalls

Journal a new failure mode in `docs/dev-environment.md` (Known
pitfalls) **before** fixing it: symptom, cause, lesson.
