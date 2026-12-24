---
title: Troubleshooting
order: 12
summary: Quick answers when something looks off.
---

# Troubleshooting

**Which build am I running?**
Open Overview. The line under Super Yap shows the version and build number,
for example, `Version 1.0.7 (build 8)`. Include both when asking for help.

**Nothing pastes.**
Check the Accessibility row under Settings › Permissions, it must
be green. Without it the text is copied instead ("Copied · press ⌘V").
Also check Esc: a cancelled take is kept in History but never pasted.

**The text lands in the wrong app.**
The pill shows the icon of the app it will type into. Click into the
field you want first, then dictate.

**"Paste target changed. Copy the text from History."**
The app you switched to while Super Yap was finishing is not the one
that was frontmost when you stopped, so nothing was pasted. Your text
is safe: open History and copy it from there.

**"Couldn't send paste. Copy the text from History."**
The paste key could not be sent. Your text is safe in History — copy
it from there, and check the Accessibility row under Settings ›
Permissions before the next take.

**"No speech recognition model."**
Open Settings › Speech recognition model. Use Download, or Repair if
Super Yap says the files are damaged. A damaged download fixes itself
the same way. Removing or re-downloading the model does not remove
any files used by other apps.

**"Download failed. Try again."**
The transfer did not finish. Press Retry download on the model row.
A retry may reuse files already downloaded.

**"Model couldn't prepare. Try again."**
The files downloaded but the on-device load failed. Press Retry
preparation on the model row — it re-checks and reloads without
network. If it keeps failing, Re-download from the same row.

**A press says the model is still getting ready.**
"Model is downloading" or "Preparing speech recognition" means the
model is not usable yet — wait for the Settings row to turn Ready.
Nothing was recorded, so nothing is lost.

**A permission row stays amber.**
Use the row's "…" menu to open the matching System Settings pane
and allow Super Yap there; the row turns green by itself.


**I see a Recovered entry in History.**
The app quit mid-dictation and the take was still on disk. Super Yap
restored it at launch; retry it or delete it from History.

**"Secure input is on · press ⌘V."**
macOS reported Secure Input during the paste. The notice describes that
paste attempt, not the field currently in focus. Another app can keep it
active even when you move to a normal field. Super Yap put the
transcript on the clipboard without sending any keys. Press ⌘V in the
intended field yourself. If it keeps happening, finish or dismiss any
password prompts. Check
[Terminal › Secure Keyboard Entry](https://support.apple.com/guide/terminal/use-secure-keyboard-entry-trml109/mac)
if you enabled it intentionally. Normal automatic paste resumes on a
new take when macOS reports Secure Input is off.

**I do not see the pill.**
Check Settings › Recording indicator position, Hidden shows
nothing. The pill only exists while a dictation is happening.

**The Dock icon looks old.**
macOS caches app icons; log out and back in (or restart) after
updating.

**The app froze and it is not in the Force Quit window.**
Super Yap is a menu-bar app, so it does not appear there. Quit it from
its menu, or use Activity Monitor to force-quit "Super Yap".

**Still need help?**
Email [support@superloom.co](mailto:support@superloom.co).
