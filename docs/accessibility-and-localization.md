# Accessibility, localization, and right-to-left

> Mixed audience. The rules Super Yap's UI already follows, the seams
> that enforce them, and what keeps the app ready for new languages.
> Sources: Apple HIG "Accessibility"
> (developer.apple.com/design/human-interface-guidelines/accessibility),
> Apple "Discover String Catalogs" WWDC23
> (developer.apple.com/videos/play/wwdc2023/10155),
> `String.init(localized:)`
> (developer.apple.com/documentation/swift/string/init(localized:)),
> Apple "Supporting right-to-left languages" / `userInterfaceLayoutDirection`
> (developer.apple.com/documentation/uikit/supporting_right-to-left_languages
> and NSView.userInterfaceLayoutDirection).

## Accessibility rules

- **Every control has a VoiceOver label**, and a value or state where
  one exists: icon-only buttons carry `accessibilityLabel` + `.help`
  (`sources/ui/indicator/IndicatorPanel.swift` stop/cancel/settings,
  History copy buttons, the Language globe in onboarding). Decorative
  glyphs are hidden from the rotor.
- **State changes in the pill are announced** through the
  `AccessibilityAnnouncing` seam (`sources/ui/indicator/`): result and
  notice texts ("Pasted · n words", "Copied · press ⌘V", "Too short"),
  "Copied · press ⌘V. Open Settings" on missing permission. Listening and
  transcribing announce nothing — the user started it and knows.
- **Nothing is conveyed by colour alone**: every colour state has an
  icon or text — amber = needs attention + icon (missing permission
  row, "Turned off"), green = ready +
  `checkmark.circle.fill`, red = failure + `xmark`.
- **Reduce Motion, Reduce Transparency, Increase Contrast** are
  honored via the `ReduceMotion`/glass seams — the hero mark, style
  loops, marquee, all read them; the pill falls back
  to a frosted surface under Reduce Transparency.
- **Keyboard**: every action is reachable without the pointer (tabs,
  toggles, the shortcut recorder, Reset). Esc cancels a dictation or
  the in-flight paste when "Esc cancels dictation" is on, and is a
  no-op when it is off.
- **How to test**: ⌘F5 for VoiceOver — walk the window and the pill
  through a dictate/paste/error cycle; Accessibility Inspector for
  label/role checks and hit areas (44 pt minimum).

## Localization rules

- **Every user-facing string** is a SwiftUI literal (`Text`/`Button`/
  `Toggle`) or `String(localized:)` — `resources/Localizable.xcstrings`
  is the single table, synced on build.
- **Never concatenate sentence parts.** One localized format string
  per message ("Pasted · %@ words"); plural variants live in the
  catalog's variant rules, not in code branches.
- **No hard-coded text widths.** The pill's labels size from their text;
  Settings rows and pickers must tolerate ~30 % longer translations.
- **Dates and numbers** go through formatters, never manual digits.
- **Language names appear in their own language** (Français, Deutsch)
  via `Locale(identifier:)` — the Language picker in Settings ›
  General and the onboarding globe.
- **Languages are limited to Parakeet v3's 25** — the picker only
  offers bundled localizations the model understands
  (`AppLanguageService.parakeetLanguages`).
- **Adding a language**: add it to the catalog in Xcode, export XLIFF
  (`Product ▸ Export Localizations`), translate, re-import, then a
  native-speaker review before it ships.
- **Fallback**: `CFBundleDevelopmentRegion` is `en`, so a missing
  translation always resolves to English; the picker shows "System
  default (own-language name)" and explains the English fallback when
  the Mac's language is unsupported.
- **The picker** writes `AppleLanguages` in UserDefaults — the system
  reads it at launch (the documented exception to settings.json) — and
  offers a relaunch; the choice applies after restart.

## Right-to-left readiness

No RTL language is supported today — Parakeet v3 ships none. Keep the
code ready anyway:

- `leading`/`trailing` in SwiftUI, never left/right literals; SF
  Symbols auto-mirror; avoid hard-coded x offsets outside the pill.
- **The pill's RTL design**: in RTL the live-words marquee flows
  left→right with newest words at the left beside the head dot, the
  stop/cancel controls sit at the right cap, and the app-icon tile
  moves to the right — all driven by one layout-direction switch in
  `DockLayout` (mirroring the existing `cancelZone`/`stopZone`/
  `tailLeft`/`headX` math). When an RTL language ships: verify the
  marquee direction, hover zones, and the
  timer against a mirrored run.
