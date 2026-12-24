---
title: Dictating
order: 4
summary: Press Option+Space, speak, press again, the text lands at your cursor.
---

# Dictating

## The loop

1. Press the shortcut (**⌥ Space** by default; change it in Settings
   › Dictation). The recording pill appears with a start sound.
2. Speak. Live words stream across the pill as you talk.
3. Press the shortcut again, or the pill's stop button. Recording
   keeps listening for a split second so your last word lands, then
   "Transcribing…" runs briefly, the text is pasted at your cursor,
   and the pill flashes the result.

The start sound plays only after the microphone is live, never
before it can hear you. The stop sound plays on a normal stop.

## Esc and the × button

Stop without pasting: press Esc (while recording or transcribing)
or the pill's × button. The dictation is still transcribed and kept
in History and your word count, it is never pasted and your
clipboard is untouched. Turn Esc off in Settings › General
("Esc cancels dictation").

## Details

- **Return after pasting**: optionally sends Return right after the
  text lands (handy in chat apps). Off by default.
- **Clipboard**: starting a recording doesn't use the clipboard.
  After a paste, Super Yap restores what was on your clipboard before
  the paste, unless you've copied something new in the meantime.
  Turn on "Keep text on clipboard after pasting" to leave the dictated
  text there instead.
- **Length**: takes under half a second report "Too short" and paste
  nothing. A single session can run 60 minutes at most, then it
  stops and pastes.
- **Couldn't paste**: if the clipboard or paste target changes before
  Super Yap can send the paste, copy the transcript from History.
  If Accessibility access was lost during the take, the transcript
  goes to the clipboard instead.

If your Mac sleeps mid-dictation the take stops and pastes as if you
had pressed stop. If macOS reports Secure Input active when the paste
should happen, Super Yap cannot send the keys: it puts the text on the
clipboard and shows "Secure input is on · press ⌘V" — paste it
yourself (see [Troubleshooting](troubleshooting.md)).

By default each recording is kept on this Mac until it is transcribed,
so a crash or a failed transcribe never loses a take. Files live under
the app's Application Support folder in `recordings/` and are deleted
when the text lands. Off-load it in Settings · Keep recordings until
transcribed if you do not want audio kept. A transcription that fails
shows "Transcribe failed · saved" and the take stays in History for
retry.
