# Errors

Three categories, three disposals. A caller never guesses which one it got.

## The three categories

| Category | What it is | Disposal |
|---|---|---|
| Programmer error | A contract violation inside the codebase: bad arguments, missing config, impossible state | Caught by types first; `assert`/`assertionFailure` in debug builds |
| Operational error | An expected failure: permission denied, file missing, model not downloaded, transcription timed out | `throws` with the module's typed error, or `Result` |
| Unexpected exception | A defect surfacing at runtime on a path nobody predicted | Caught at the `DictationCoordinator` or UI boundary, logged, mapped to a user-facing state |

## Rules

- **Typed throws.** Each module owns one `enum <Module>Error` as its
  frozen catalog. Every case is reachable; dead cases are deleted.
- **The catalog is the contract.** Callers switch on cases, never on
  message text. A case added to a public enum is a contract change.
- **Fail loudly in debug, safely in release.** `assert` and
  `assertionFailure` document programmer errors that release builds
  survive. `fatalError`, `precondition`, `try!`, and forced unwraps are
  forbidden in production code · a crash is never an acceptable error
  path.
- **Never crash on permissions.** A missing permission is an
  operational error with a UI state and a deep link, not an exception.
- **Boundary translation.** An error crossing a module boundary is
  translated to the consuming layer's own error or state. A driver or
  SDK error never leaks its type or wording upward.
- **Logging.** Errors are logged with `os.Logger`, subsystem =
  bundle id, category = module. User data is always `privacy: .private`.
  Transcripts, audio, clipboard contents, and file paths are never
  logged.
