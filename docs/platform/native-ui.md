# Native UI

The house style for this app and future Mac apps built from this repo:
use what the system draws before drawing it ourselves.

## Native first

- Reach for SwiftUI and AppKit system controls before any custom view:
  `Form` + `LabeledContent`, `Picker`, `Toggle`, `KeyboardShortcuts`
  recorder, `NSTabViewController` toolbar tabs, `NSPanel`.
- Semantic colors and system text styles. Never hard-code a text point
  size where a style exists: `.body`, `.callout`, `.caption`, `.title2`.
  Colors: `.primary`, `.secondary`, `Color(nsColor: .labelColor)`,
  `.controlAccentColor`.
- SF Symbols for every glyph that has one.
- Sentence case in UI copy. No em dashes in user-visible strings; use a
  period, comma, colon, or ` · `.
- UI changes are sample-first: build the change in the sample app,
  review it running, then port to production. See `docs/ui-prototype.md`.

## Liquid Glass

Liquid Glass is the macOS 26 material. Rules:

- **One owned factory.** Callers never write `if #available`. The UI
  layer owns one function that returns glass on 26+ and a solid or
  `NSVisualEffectView` fallback below it.
- `NSVisualEffectView` is not Liquid Glass. On 26+, system glass is
  `NSGlassEffectView` (content, cornerRadius, tintColor, style).
- Group neighboring glass in one `NSGlassEffectContainerView`
  (spacing) so the system merges sampling passes.
- The offscreen snapshot harness cannot render glass; snapshots verify
  layout and text, not the material.
- Honor Reduce Transparency: when the user sets it, every surface
  draws the frosted fallback (D11). AppKit reads it from
  `NSWorkspace.accessibilityDisplayShouldReduceTransparency` inside
  `GlassSurfaceFactory`; SwiftUI reads `@Environment(\.accessibilityReduceTransparency)`.
  `GlassPolicy.resolve` is the single decision for both.
- `NSGlassEffectView` does not visibly substitute a material under
  Reduce Transparency — the app applies the fallback itself (D11).

## Accessibility (mandatory)

Every visible control ships with:

- An accessibility label (and a help/tooltip for buttons whose meaning
  is not in the label).
- Decorative images marked hidden.
- `AccessibilityNotification`/VoiceOver announcement for state changes
  the user must hear (example: the pill result "Pasted").
- Full keyboard navigation and a sensible focus order.
- Respect for Reduce Motion (`accessibilityReduceMotion`),
  Reduce Transparency, Increase Contrast, and Differentiate Without
  Color (`accessibilityDisplayShouldIncreaseContrast`,
  `accessibilityDisplayShouldDifferentiateWithoutColor` on
  `NSWorkspace`; never let color be the only carrier of state).
- VoiceOver status: `NSWorkspace.isVoiceOverEnabled`, observable via
  KVO or the workspace notification center.
- Testing: run VoiceOver and Accessibility Inspector on changed screens.

### Audit 2026-10 (Plan 004 WP8)

| Screen | Labels + help | Decorative hidden | Announce | No color-only state | Reduce Motion |
|---|---|---|---|---|---|
| Overview | text-labeled controls | hero squircle hidden ✓ | — | status text + color | mark static ✓ |
| Settings | text-labeled controls | model `cpu` + permission icons hidden ✓ | — | row text + tint | — |
| History | copy `accessibilityLabel` + `help` ✓ | — | — | — | — |
| Onboarding | step rows labeled; meter labeled ✓ | permission icons hidden ✓ | — | hint text + tint | — |
| Menu bar | status item `Super Yap` label ✓ | — | — | icon state + title text | — |
| Indicator | stop/cancel `accessibilityLabel` + `toolTip` ✓ | non-element views | `announceContentIfNeeded` per result/notice label ✓ | glyph + text | `shouldReduceMotion` seam → waveform + dots ✓ |

## Main thread

All AppKit and window work on `@MainActor`. SwiftUI views are main-
actor by default. Background work hands results back on the main actor.

## House palette and type

| Use | Value |
|---|---|
| Accent | indigo `#5E5CE6` |
| Glyph / timer accent | `#8B88EC` |
| Neon core (strips, glows) | `#C7C8FF` |
| Success | `#30D158` |
| Error | `#FF453A` |

Fonts: the system font via text styles; timers and counters use
`.monospacedDigit()` in SwiftUI or `NSFont.monospacedDigitSystemFont`
in AppKit. App icons and "frontmost app" placeholders use generic
drawn assets; never a real third-party app's icon.

## Unverified platform facts

Do not assert these until verified in `docs/research.md`:

- Whether macOS exposes a Dynamic Type / system Bold Text path for
  AppKit text styles. The accessibility text-size APIs on iOS do not
  have a confirmed AppKit equivalent here. Marked **unverified**
  verify against developer.apple.com before relying on it.
