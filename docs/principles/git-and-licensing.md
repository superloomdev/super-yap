# Git and licensing

## Git discipline

- **One remote.** Use only `origin` at `https://github.com/superloomdev/super-yap.git`.
- **Push on request.** Push only when SJ asks. Never force-push.
- **Conventional Commits:** `feat:`, `fix:`, `docs:`, `refactor:`,
  `test:`, `chore:`. One logical change per commit.
- **SemVer.** `version` is the source of truth; PATCH auto-bumps per
  release build. See `docs/release-process.md`.
- **Destructive commands are never run.** No force-push, no history
  rewrite, no `rm -rf` on directories the work did not create.

## Attribution

No AI attribution anywhere: no `Co-Authored-By`, no "Generated with",
no AI tool named as author or in commit messages. The human operator
is the sole author of every commit.

## Originality

- Do not copy code, assets, or substantial expression from other projects.
- Keep product comparisons out of the public source and documentation.
- Use the platform and dependency references in `docs/references.md`.
- Industry-standard patterns common to many applications are free to
  use.
- Dependency licenses live in `docs/legal.md`.
