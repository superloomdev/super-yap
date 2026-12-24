# Edge cases · dictation micro-boundaries

> Owner spec for the coordinator + indicator state machine. Checked on
> every state-machine change.

| Situation | Behavior |
|---|---|
| Hotkey during result/notice dwell (pasted, copied, too short, error, no permission) | Dismiss + begin a new dictation — the press is never dropped |
| Hotkey during Transcribing | Ignored — the in-flight transcription always completes, audio is never discarded |
| Esc while recording or transcribing | Cancels immediately, nothing pasted (when the setting is off, Esc is a no-op in every state); Esc during a result notice → dismisses |
| Double press inside `begin()` preflight | Serialized by `beginInFlight` — no overlapping sessions |
| Recording > 2 min | Engine gets one shot at the whole take; on failure the audio splits at the quietest block near each ~2 min cut and surviving segments join |
| Menu open while hotkey fires | Escape tap cancels menu tracking and replays the press; a 400 ms-held duplicate press is dropped (no start-then-stop bounce) |
| ≥ 2 s recording, 0 samples | "No audio was captured" error (distinct from a too-short press) |
| Paste fails | "Copied · press ⌘V"; clipboard keeps the transcript. AX missing → one-line notice, whole dock opens Settings › Permissions |
| Reduce Motion | No orb morph, no springs — crossfade only |
| Reduce Transparency | Frosted fallback on every glass surface |
| VoiceOver | Announces the result label ("Pasted"), never transcript text |
| Model transfer in flight | Onboarding Continue disabled until it lands |
| Hover over × / ■ | the button tints its slot + native tooltip; hover never pauses the exit countdown |
| Live preview setting | Dock is 280 from the start (216 off); never resizes mid-session |
| Placement changed mid-session | Re-frames the live pill via the render signature |
| Mic meter (Practice) | Dedicated capture instance — never fights the dictation tap |
| Entrance morph | Mask-only animation; ingest unaffected, speech lands in the tail regardless |

| Stop (hotkey/■) | keeps capturing 250 ms (post-roll) so the last word lands; a second stop during post-roll is ignored. Cancel (Esc/×), auto-stop, safety stop and system sleep stop at once |
| Mac sleeps mid-take | workspace willSleep → same finish as auto-stop: capture ends, the take transcribes and pastes |
| Secure input (password field, Terminal Secure Keyboard Entry) | Read macOS Secure Input before attempting a paste and again immediately before posting. While it is on, copy the transcript without posting keys to an otherwise verified target. No delayed paste. Check again on the next take. |

| Transcribe takes too long | the final transcribe races a limit (at least 60 s, or twice the take's length) — a timeout cancels it as a failure; with recordings on, the take stays on disk and History shows "Transcribe failed · saved" |
| Kept recording | takes stream to `<app support>/recordings/<id>/` while recording and are deleted when the transcript lands; a failed take is retryable from History via `transcribeKept` |

| Crash mid-take | the take's WAV stays in `recordings/`; at the next launch Super Yap restores it as a Recovered entry in History |
