# Permissions

> Mixed audience. The app must never crash on a missing permission — it shows
> state and a path to fix it.

## What we need and why

| Permission | API | Needed for | Without it |
|---|---|---|---|
| Microphone | `AVCaptureDevice.requestAccess(for: .audio)` | capturing speech | recording can't start |
| Accessibility | `AXIsProcessTrusted` to check; `AXIsProcessTrustedWithOptions` (prompt) to request: registers this binary's row + system alert; deep link as fallback | CGEventTap global hotkey **and** simulated Cmd+V paste | hotkey dead; transcript stays on clipboard instead of pasting |

We do **not** need Input Monitoring, Screen Recording, or Automation.

## One owner

`PermissionService` is the single instance holding mic/AX state — the
composition root builds it once and every surface (dictation coordinator,
text inserter, Settings › Permissions rows, onboarding, status bar)
receives that same
instance. Fix paths all route through `resolve(_:)`: microphone requests
first, then deep-links to System Settings on refusal; accessibility goes
straight to the deep link.

## Onboarding

At every launch, before the window's normal content, show a screen
titled "Set up Super Yap" when either permission is missing — not only
on first run. `hasCompletedOnboarding` is kept as a "has ever finished"
record, not a gate: the gate is the live permission state. "Skip for
now" hides onboarding for the current session only; it returns at the
next launch while anything is still missing. "Continue" (enabled once
both permissions are granted) ends it for good. Four
numbered step rows in one grouped section:

1. **Microphone** — a `PermissionRow` (icon, name, one-line *why*, state
   badge, fix button — "Allow…" triggers the system prompt).
2. **Accessibility** — same row component, "Open System Settings" deep
   link, plus the relaunch hint line while untrusted.
3. **Speech recognition model** — Download → progress → "Ready". The
   download keeps running after dismiss (the store owns the task).

Footer — a single row:

- Left: **Skip for now** (bordered button, always enabled) with a small ⓘ
  icon — session-only, onboarding returns at the next launch. The ⓘ opens
  a popover: "You can grant these later. The window will remind you and
  link to the right System Settings pane. Settings › Permissions also lists
  them."
- Right: **Continue** (prominent) — disabled until Microphone **and**
  Accessibility are both granted and the model is Ready.

Skipping closes onboarding for the session and lands on Settings —
the app is not ready to dictate yet, so the window opens on Settings
until the permissions and the model are ready (see Failure surfaces).
Settings › Permissions' amber-tinted rows take over reminding.

Deep links:

- Accessibility → `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`
- Microphone → `x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone`

## Runtime re-check

- Ad-hoc signed builds: TCC keys the row to the binary's code hash and
  never updates it, so after a rebuild the existing row can be switched
  on yet never match (tccd logs "Failed to match existing code
  requirement"). The fix button therefore resets the app's own row
  (`tccutil reset`) before prompting, so a fresh row is created for the
  running binary. A stable signing identity removes the churn entirely.
- `AXIsProcessTrusted()` returns a snapshot. Cache it, but re-check on
  window activation while the window is visible and just before each
  paste — permission can be revoked while the app runs. The window also
  polls `recheck()` once a second, but only while it is visible, a grant
  is still missing, and onboarding or the Settings tab is showing — a
  hidden or unrelated tab polls nothing, and the poll stops once the
  grants land.
- After the user grants AX in System Settings, macOS can take a
  quit-and-reopen for `AXIsProcessTrusted` to reflect it. The app makes
  **no attempt to detect** that pending state — merely opening Settings
  proves nothing, and guessing produced a false "quit and reopen" surface
  (plan 002, A2). Instead, every untrusted-Accessibility surface carries a
  static hint line: "Pressed Allow and switched it on? Give it a second. Still Needed? Press Allow again."
- Microphone: `AVCaptureDevice.authorizationStatus` re-checked at record
  start; `.denied`/`.restricted` → open-settings prompt, no crash, no
  recording attempt.

## Failure surfaces

- Indicator `copied` state (paste failed, clipboard set): "Copied · press
  ⌘V". `no_permission` state — Accessibility revoked between the
  preflight and the copy — reads "Copied · press ⌘V. Open Settings" with
  an "Open System Settings" button. `too_short`: "Too short · talk a bit
  longer". Paste errors surface their own lines: "Paste target changed.
  Copy the text from History." and "Couldn't send paste. Copy the text
  from History."
- The window: the start tab opens on **Settings** while anything is
  missing (decision 0008), and Settings › Permissions shows each missing
  permission as an amber-tinted `PermissionRow` ("Not allowed" / "Turned
  off" badge, the fix as a button: "Allow…" for Microphone, "Open System
  Settings" for Accessibility, plus the AX relaunch hint line). The row
  returns to green "Allowed" by itself on the next re-check. Overview's
  status line reads "Something needs your attention." with an Open
  Settings button.
- `PermissionService` exposes `microphone`/`accessibility` as observable
  values so UI updates live.
- Practice's mic meter never opens capture without a confirmed grant —
  it rechecks on appear and stays dark instead of prompting.
