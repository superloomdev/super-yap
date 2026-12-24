# Tool configuration

Which files each agent family reads, and where skills live.

## Canonical files

| File | Role |
|---|---|
| `AGENTS.md` | Canonical standing rules. Read natively by most agents |
| `.agents/skills/<name>/SKILL.md` | Canonical skill location |
| `__dev__/` | Personal and machine config. Gitignored. Never committed |

No product-specific folders or shims (`CLAUDE.md`, `.claude/`, …):
founder decision 2026-11-02, AGENTS.md + `.agents/` only. No product names inside file
content: a skill says "the agent", never a vendor name.

## Tool support

Verified 2026-10-29 (sources in `docs/research.md`):

| Tool | Reads AGENTS.md | Reads .agents/skills |
|---|---|---|
| Codex CLI | Yes | Yes |
| Cursor | Yes | Yes |
| GitHub Copilot | Yes (nearest file wins) | Yes (fallback) |
| Windsurf / Devin Desktop | Yes | Yes (verified 2026-11-02: skills load from `.agents/skills/`) |
| Claude Code | Yes (no CLAUDE.md in this repo) | No (reads `.claude/skills/`; not provided) |
| Gemini CLI | With `context.fileName` setting | Yes |
| Cline / Roo / Kilo / OpenCode / Amp | Yes | Yes |

Anything not verified against vendor docs is marked accordingly in
`docs/research.md`.
