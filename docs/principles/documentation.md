# Documentation Guide · how these docs are written and maintained

> Audience: humans + agents. This file defines the rules for every document in
> this repository, including itself.

## Two audiences, two styles

This repo writes for two readers. Pick the style by audience, not by habit.

### Human-facing docs

Files: `README.md`, `CONTRIBUTING.md`, user-facing sections of `docs/`.

Style rules:

- Write like a competent person explaining a thing to another person.
- Short paragraphs. Concrete examples over abstractions.
- No AI-sounding phrasing. Banned words/patterns: *delve, leverage (as a verb),
  seamless, robust, moreover, furthermore, "in today's…", "it's worth noting",
  "game-changer", "supercharge"*, emoji-heavy section headers, and the
  habit of tripling adjectives ("fast, reliable, and intuitive").
- Do not announce what a section will do ("In this section we will…"). Just do it.
- Humor is allowed sparingly. Marketing voice is not.
- Commands and file paths get code formatting. Everything else stays plain.

### Agent-facing docs

Files: `AGENTS.md`, `.agents/skills/**`, machine-oriented tables in specs.

Style rules · **STE-lite**, inspired by ASD-STE100 (the controlled English used
in aircraft maintenance manuals). We do not adopt full STE; we borrow its
useful parts:

- One instruction per sentence. Keep sentences under ~20 words.
- Prefer tables, checklists, and imperative commands over prose.
- Use a controlled vocabulary: say *use, start, stop, check, run, remove,
  create* · not synonyms like *utilize, kick off, spin up, deal with*.
- No ambiguity: "the app" not "it" when "it" could mean two things.
- No decorative words. If deleting a word loses no meaning, delete it.
- Keep `AGENTS.md` under ~250 lines. It is read on every agent session;
  every line costs tokens on every run. Detail lives in `docs/`, linked.

### Spec docs (mixed audience)

Files: `docs/*.md` other than this guide.

- Start with the human-readable summary (a few sentences).
- Then normative requirements as tables and bullet lists (STE-lite style).
- Use **must / must not / should / may** with RFC-2119 semantics:
  - **must** = required for correctness. Not negotiable.
  - **should** = required unless there is a documented reason not to.
  - **may** = optional, judgment call.

## How a doc change happens

When code behavior changes, docs change in the same commit. Steps:

1. Update the spec/`AGENTS.md` entry that describes the behavior.
2. If the change came from a new library version or API surface, first verify
   against current documentation · never write spec text from memory.
   Prefer context7 → official docs → source repo README, in that order.
   Web search is the fallback, not the default.
3. Record what was verified in `docs/research.md` (source + date + what it
   confirmed). That file is the audit trail; future updates repeat it.

### UI changes: native sample → review → docs → production

Anything the user can see changes in this order, every time, even for a
one-word label:

1. **Native sample** — wire the change into `scripts/sample-ui.sh` first
   (decision 0007).
2. **Review** — the founder reviews the running sample.
3. **Approved docs/flows and affected screenshots** — update
   `docs/copy.md`, `docs/ui.md`, `docs/flows.md` (+ `docs/ui-motion.md`),
   recapture only what changed, add a dated `design/CHANGELOG.md` entry.
4. **Production** — only then wire the approved variant into the app.

A production UI change that skipped the sample review is a defect.

### Plans and decisions

- Specs are **current-state**. A spec never says "new", "redesign", or
  "was" · when a decision changes, the spec text changes.
- A **plan** is one iteration of work toward the spec. Plans live in
  `__dev__/plans/NNN-*.md`, numbered in the order opened, never renamed. A
  new iteration gets the next number. `__dev__/plans/README.md` indexes
  status.
- A product or engineering decision that must not be re-litigated gets a
  record in `docs/decisions/NNNN-*.md` (Context → Decision →
  Consequences, under 40 lines). Superseding = a new record that names
  the old one; the old file stays.

## How to update these docs (the loop)

When any doc needs a refresh · new dependency, changed API, new macOS version,
revised decision:

1. Check `docs/research.md` for the source that established the current text.
2. Re-fetch that source (it may have changed).
3. If the source disagrees with the doc, update the doc and note it in
   `research.md`.
4. Do not add a doc for a one-off answer. Docs are for things that recur.

## File map

| File | Audience | Purpose |
|---|---|---|
| `README.md` | humans | what it is, install, screenshots |
| `CONTRIBUTING.md` | humans | setup, workflow, PR rules |
| `AGENTS.md` | agents | build/test commands, hard rules, file map |
| `SPEC.md` | mixed | product + engineering requirements |
| `docs/architecture.md` | mixed | module structure, data flow |
| `docs/ui.md` | mixed | screens, recording indicator, animations |
| `docs/ui-prototype.md` | mixed | Native sample and approval workflow |
| `docs/models.md` | mixed | model download/repair/update/delete |
| `docs/permissions.md` | mixed | permission model and onboarding |
| `docs/dev-environment.md` | mixed | toolchain, `__dev__/` convention, env vars |
| `docs/release-process.md` | mixed | versioning, changelog, scripts, publishing |
| `docs/legal.md` | mixed | license, originality, deps |
| `__dev__/plans/` | mixed | numbered iteration plans, never renamed; README indexes status |
| `docs/decisions/` | mixed | decision records (Context → Decision → Consequences) |
| `docs/research.md` | agents | sources + verification log |
| `docs/principles/documentation.md` | mixed | this file |
