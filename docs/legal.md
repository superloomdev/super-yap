# Legal & Licensing Notes

> Audience: humans + agents. Read this before copying anything from anywhere.

## Our license

MIT. Superloom hosts the source at
[superloomdev/super-yap](https://github.com/superloomdev/super-yap).
The root `LICENSE` file covers the repository; individual source files
do not need license headers.
The Superloom build credit identifies who provides the downloadable
build. It does not replace the MIT copyright notice or attribute the
upstream model and dependencies to Superloom.

## Originality rule (important)

Everything in this repository is original work written from `SPEC.md`,
`docs/`, and Apple or third-party platform documentation.

- **Never copy code, file structure, or substantial expression** from other
  projects, whatever their license: not a file, not a function, not an
  adapted block.
- Document platform behavior and implementation decisions, not comparisons to other products.
- UI inspiration at the concept level is fine (a floating pill, a waveform,
  expand/compact animation). Pixel-for-pixel reproduction is not.

## Name check — before public distribution

Before public distribution, confirm the Super Yap name and trademark
position. This check does not change the current app identity.

## Icons, symbols and colors

- In-app glyphs are **SF Symbols** rendered by the system
  (`Image(systemName:)` / `NSImage(systemSymbolName:)`). Apple's SF Symbols
  license permits use in apps on Apple platforms; symbols must NOT be
  exported as image assets, used in the app icon, or shipped in non-Apple
  contexts.
- Colors are macOS semantic system colors (`Color.accentColor`, `.red`,
  `.orange`, `.green`, label colors). Color values are not copyrightable; no
  third-party palette is used.
- The **app icon must be original artwork** (not derived from any other
  app's icon).

## Dependency license inventory

All dependencies must be MIT/Apache-2.0/BSD-compatible (permissive). No
GPL-family dependency is allowed in an MIT product without legal review.

| Dependency | License | Purpose | Verify before adding |
|---|---|---|---|
| FluidAudio (FluidInference) | Apache-2.0 | Parakeet transcription | pinned version in `project.yml` |
| sindresorhus/KeyboardShortcuts | MIT | global hotkey recorder + monitor | confirm at add-time |

Rules:

- Pin every dependency to a tagged version; no `main` branches.
- Record each dependency's license in this table when it is added.
- Ship the packaged license/copyright notices: `resources/NOTICE.txt`
  is bundled verbatim into `Contents/Resources/NOTICE.txt` and the
  release build fails if it is missing or differs from the source —
  required by Apache-2.0 for FluidAudio and MIT for
  KeyboardShortcuts. It also carries FluidAudio's own
  `ThirdPartyLicenses` upstream inventory verbatim, labelled as the
  packaged library's inventory (Super Yap uses only its Parakeet
  speech recognition, not every feature or model it lists).

## Models

The underlying model is NVIDIA's Parakeet TDT 0.6B v3; the file that
ships to the Mac is FluidInference's Core ML conversion (int8 encoder),
downloaded once from their Hugging Face repo
(`FluidInference/parakeet-tdt-0.6b-v3-coreml`). The model is not
vendored — Hugging Face only serves runtime acquisition; transcription
itself is fully offline after the install, and an explicit
Re-download/Repair is the only later use of the network.

The model is licensed CC BY 4.0: attribution is required when sharing
it, and commercial use is allowed. The MIT license covers the Super
Yap source only — not the model. Overview carries the attribution and
links; `NOTICE.txt` states the download provenance. Public hosting
terms do not guarantee continued access or future revisions, so verify
the source and license again before any release.
