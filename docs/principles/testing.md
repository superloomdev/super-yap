# Testing

## Doctrine

- **Swift Testing.** `@Test` functions, not XCTest. Sentence-style
  names that state the contract, one behavior per test.
- **Exact assertions.** An assertion pins the one value the contract
  requires. No ranges, no disjunctions. If the exact value is
  unknowable, the setup is nondeterministic and the setup gets fixed.
- **No sleeps.** Time comes from the injected `Clocking`; tests advance
  `TestClock`. A `Task.sleep` in a test or in production is a defect.
- **Never hits the OS.** Every system API sits behind the module's
  protocol. Tests inject fakes. A test that touches the filesystem,
  TCC, UserDefaults, or the network is rewritten.
- **Coverage by contract.** Every public function on its success path
  and every error case it can return. The module's error enum doubles
  as the coverage checklist.

## The four test doubles

Injected dependencies are faked with one of four named shapes:

| Double | Holds | Swift shape |
|---|---|---|
| Memory store | A storage contract, in-memory | `final class FakeX: XProtocol` with dict/array state |
| Stub adapter | An outbound-call recorder | Properties recording call count + last arguments |
| Engine stub | A native engine fake | Scripted responses per input |
| Emitter stub | A subscription surface | `FakeX` with a test-side `_emit`/listener hooks for observable streams |

## Suite layout

`tests/<layer>/<module>/<Name>Tests.swift` mirrors `sources/`.
`tests/support/` holds shared fakes and `TestClock`.
