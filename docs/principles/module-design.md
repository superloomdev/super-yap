# Module design

What a module is in this codebase, and what ships with it.

## The contract

A module owns one capability and lives in one folder under
`sources/<layer>/<module>/`. The folder contains nothing unrelated.

The contract is fixed:

1. **One responsibility.** The name states the capability.
2. **A protocol surface.** The module's public API is a Swift protocol
   plus value types. Nothing else is public.
3. **Injected dependencies.** Collaborators arrive as protocols through
   `init`. A module never constructs, locates, or imports a sibling.
4. **Plain-data configuration.** Configuration values are data
   (`struct` fields, UserDefaults keys), validated at load. Modules
   never read the environment or call system APIs for config.
5. **Self-contained tests.** The module's suite runs with
   `scripts/test.sh` and never hits the OS.

## Ship together, always

A module change ships five things in one commit:

| Artifact | File |
|---|---|
| Protocol + production type | `sources/<layer>/<module>/` |
| Fake | `tests/support/Fake<Name>.swift` |
| Test suite | `tests/<layer>/<module>/<Name>Tests.swift` |
| Doc comments | `///` on the protocol and public members |
| Docs | the matching `docs/*.md` row in the same commit |

A module without its fake and suite is unfinished.

## The composition root

`sources/app/` is the single composition root. It constructs every
concrete type and injects it by protocol. One file tells the whole
wiring story.

A module never duplicates this role: no factory methods that reach
across modules, no shared singletons, no second container.

## Ports and adapters

The general unit never imports the specific one. A protocol (the port)
is owned by the consumer that needs it; the concrete type (the adapter)
implements it for one backend. This is how the engine protocol, the
audio-capture protocol, and the permission protocol already work.

## Errors

Each module owns one `enum <Module>Error` as its error catalog. See
[errors.md](errors.md).
