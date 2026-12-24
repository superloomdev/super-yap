---
name: conformance-audit
description: Read-only audit of Swift files against docs/platform/swift-code-shape.md — header, MARK order, spacing, comments, naming, banned names, forbidden constructs, accessibility labels, Logger privacy. Use for a conformance sweep or review.
---

# Conformance audit

Read `docs/platform/swift-code-shape.md` and `docs/conventions.md` first.
The skeletons are normative; compare element by element, never by recall.

## Steps

For each given Swift file:

1. Header: `//` / `//  FileName.swift` / `//  <Module> module: <sentence>.` / `//`.
2. MARK order: properties → init → public API → private helpers →
   protocol conformances in extensions.
3. One blank line between members and between logical steps.
4. Step comments on functions with I/O or more than ~10 lines.
5. `///` doc comments on public and non-trivial internal API.
6. Naming: verbs per the catalog; no noun-first action names; no
   `Manager`/`Helper`/`Utils` type names; no banned verbs.
7. Forbidden constructs: `try!`, `as!`, force unwrap, `fatalError`,
   `precondition`, `print` in production sources.
8. UI files: accessibility label on every control, help on icon-only
   buttons, decorative images hidden.
9. Logging: `os.Logger` only; user data `privacy: .private`; never log
   transcripts, audio, clipboard, or paths.

## Report

A findings table: `file:line | rule | fix`. List clean files too.
Two consecutive passes with zero findings = converged.
