---
name: module-implementation
description: Implement one SuperYap module end-to-end: protocol, production type, fake, tests, docs. Use when starting any module from docs/architecture.md's catalog or any milestone in plan 001 (local).
---

# Module implementation

Every capability in this repo is a module: one folder, one protocol, one
production type, one fake, one test suite — shipped together in one change.
`docs/architecture.md` "Module rules" is the contract; plan 001 (local)
has the milestone order and the definition-of-done checklist.

## Recipe

1. **Locate the module.** Find its row in `docs/architecture.md` "Module
   catalog" and its milestone in plan 001 (local). Do not start a
   module outside the current milestone.
2. **Read the specs.** `SPEC.md` for requirements, `docs/architecture.md`
   module rules, `docs/ui.md` if the module touches UI or timings, plus the
   module's own doc (e.g. `docs/permissions.md` for `permissions/`).
3. **Write the protocol + types file** at
   `sources/<layer>/<module>/<Name>.swift`: the public protocol, value
   types, and error/enum surfaces. No implementation yet.
4. **Write the fake** at `tests/support/Fake<Name>.swift`: recorded-call
   style — every method appends its arguments to a `calls` array and
   returns a queued result. See the skeleton below.
5. **Write the tests first** for pure-logic modules
   (`tests/<layer>/<module>/<Name>Tests.swift`, Swift Testing `@Suite` /
   `@Test` with sentence-style names, one behavior per test). For system
   wrappers, tests run against the fake + `TestClock`.
6. **Write the production type** (`<Name>Service.swift` or the name from
   the catalog row): wraps the system API, depends on protocols only.
7. **Doc comments** (`///`) on every public/internal type, method, and
   non-obvious property.
8. **Verify:** `scripts/lint.sh` then `scripts/test.sh` — both green, zero
   warnings under Swift 6 strict concurrency.
9. **Tick the checklist** in plan 001 (local) "Definition of done —
   per module". All boxes or the module is not done.
10. **CHANGELOG:** add a line under `[Unreleased]` if user-visible.
11. **Commit:** Conventional Commits (`feat(core/hotkey): …`).

## Shape (skeleton)

```swift
// sources/core/level-meter/LevelMeter.swift — protocol + types
/// Turns raw audio samples into a 0…1 meter value.
public protocol LevelMetering {
    func rms(_ samples: [Float]) -> Double
}

// sources/core/level-meter/LevelMeterService.swift — production
public struct LevelMeter: LevelMetering { /* real math, no system APIs */ }

// tests/support/FakeLevelMeter.swift — recorded-call fake
final class FakeLevelMeter: LevelMetering {
    var calls: [[Float]] = []
    var results: [Double] = [0.5]
    func rms(_ s: [Float]) -> Double { calls.append(s); return results.removeFirst() }
}

// tests/core/level-meter/LevelMeterTests.swift
@Suite struct LevelMeterTests {
    @Test("silence yields zero") func silence() {
        #expect(LevelMeter().rms([0, 0, 0]) == 0)
    }
}
```

## Do not

- Do not construct sibling modules or reach for singletons — inject
  protocols through `init`.
- Do not call `Task.sleep`, `Date()`, or `DispatchQueue` in production
  logic — use the injected clock.
- Do not `import SwiftUI`/`AppKit` outside `ui/` and the AppKit-bound
  modules (`frontmost-app`, `text-inserter`, `indicator`).
- Do not add a setting or a dependency when the spec is silent — write the
  question to `__dev__/notes/questions.md` and pick the smallest option.

Generate new files from the skeletons in `docs/platform/swift-code-shape.md`, never from a sibling.
Check `docs/conventions.md` before inventing a name or shape.
