# Engineering philosophy

The convictions every other rule in this repository serves. Each rule
exists so that the codebase reads like one careful person wrote it.

## Consistency is the product

One way per question: one way to structure a module, one way to inject
dependencies, one way to report errors, one way to lay out a file.

Reason: every variant forces a reader, human or agent, to re-learn.
Two answers to one question is a defect as severe as a broken test.

## Before inventing, search

When a module needs a name, a return shape, a pattern, or a convention,
check `docs/conventions.md` and the existing modules first. Adopt the
settled answer.

When the settled answer is wrong, change it everywhere at once and
record the new answer in `docs/conventions.md`. Never ship a second
answer beside the first.

## Reserved vocabulary

Do not reuse a widely-standardized term for a different concept.
A reader who knows the standard meaning will misread ours; a reader
who learns ours first will misread the standard.

Example: `scope` means an OAuth permission set. An isolation boundary
is a `tenant` or a `domain`, never a `scope`.

## Wrap every external API

System frameworks, third-party packages, and OS services are reached
through one owned protocol per capability. Call sites never touch the
external API directly.

Reason: one seam to mock, one seam to swap, one place that knows the
vendor's names. A test never hits the OS.

## Smallest implementation

If the spec does not ask for it, it does not exist: no setting, no
dependency, no abstraction. Note the question in `__dev__/plans/` or the
matching spec and continue.

Reason: code that does not exist cannot drift, break, or mislead.

## Structure is written for review

Every file is organized so a reader or an agent can scan it, orient in
seconds, and spot what is wrong: fixed section order, MARK groups,
step comments on long functions, doc comments on public API.

Reason: structure is a review surface, not decoration.
