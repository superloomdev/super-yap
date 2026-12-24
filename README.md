<img src="docs/assets/super-yap-icon.png" alt="Super Yap app icon" width="96">

# Super Yap

Engineering principles adapted from superloom.dev.

Voice typing for macOS. Press a hotkey, talk, get text at your cursor.

Everything runs on your machine — no account, no license server, no network
calls during dictation. It does one thing and tries to do it well.

## What it does

- One global hotkey: press to start talking, press again to stop.
- A small floating indicator shows your audio level and the app that will
  receive the text. It sits at the top or bottom of your screen — your pick.
- Transcription is local: Parakeet v3 via Core ML on the Apple Neural
  Engine. Apple Silicon only (M1 or later), macOS 14 or later.
- Your clipboard is left alone — it saves what's there, pastes the transcript,
  and puts yours back.
- Keeps the last 10 things you said plus simple word counts. That's the whole
  history.

## Install

Download the .pkg from [GitHub Releases](https://github.com/superloomdev/super-yap/releases)
and double-click it. macOS Installer puts Super Yap in Applications.
The current preview is unsigned and not notarized. If macOS blocks it,
follow the [unsigned preview instructions](docs/user-guide/install.md#if-macos-blocks-the-unsigned-preview).

On first run it asks for two permissions and tells you why:

- **Microphone** — it has to hear you.
- **Accessibility** — this is how the global hotkey and the paste-at-cursor
  work.

## Build from source

```bash
git clone https://github.com/superloomdev/super-yap.git
cd super-yap
brew install xcodegen
./scripts/generate.sh
open SuperYap.xcodeproj
```

Or skip opening Xcode: `scripts/build.sh` produces
`build/debug/Super Yap.app` (a full Xcode install is still required).

`scripts/build-installer.sh` builds a Release app and an unsigned preview
`.pkg`. Use `--public` to build a signed, notarized package. See the
[release guide](docs/release-process.md) for signing requirements and
GitHub publishing steps.

Requires macOS 14+, Xcode 16+, and an Apple Silicon Mac (M1 or later).

## Status

The spec lives in `SPEC.md` and `docs/`. The [source is on GitHub](https://github.com/superloomdev/super-yap).

## Support

See the [troubleshooting guide](docs/user-guide/troubleshooting.md) or
email [support@superloom.co](mailto:support@superloom.co).

## Credits

Super Yap is an MIT-licensed app. The downloadable build is provided
by [Superloom](https://superloom.co). The speech model and
dependencies have their own licenses.

Speech recognition uses NVIDIA Parakeet TDT 0.6B v3 (CC BY 4.0),
converted to Core ML by FluidInference and downloaded from Hugging
Face. The app uses FluidAudio 0.17.7 (Apache-2.0) and
KeyboardShortcuts 1.10.0 (MIT). The full notices ship with the app and
are available under Overview › Show More.

## License

MIT. See [LICENSE](LICENSE).
