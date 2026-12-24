---
title: Privacy and performance
order: 10
summary: Everything stays on this Mac, and it stays light.
---

# Privacy and performance

## Privacy

- Audio and transcripts never leave your Mac.
- There is no account, no server, no analytics, no telemetry.
- The speech model downloads when you choose Download — the FluidInference
  Core ML conversion of NVIDIA Parakeet TDT 0.6B v3, served by Hugging
  Face — and runs on the Apple Neural Engine. That install, or an
  explicit Re-download or Repair you choose in Settings, is the only
  thing that ever uses the network. Dictation itself is fully offline.

## Footprint

Idle with the window closed, Super Yap uses no CPU and under
200 MB of memory with the model loaded. While dictating with the
live preview running it stays a light background load (well under
a fifth of one core). Opening the window costs almost nothing; the
three style previews are the only visible work.

With "Keep recordings until transcribed" on, each take is stored as a
16 kHz mono WAV under the app's `recordings/` folder until the text
lands, then deleted. Nothing ever leaves the Mac.
