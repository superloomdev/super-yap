# 0001 — One model per architecture

Date: 2026-10-24 · Status: **superseded by decision 0005** (Intel support dropped; Parakeet v3 is the only engine) · Implemented by: `plan 002 (local)` WP9b

## Context

v1.0 offered two whisper.cpp models on Intel (`ggml-base` default,
`ggml-small` optional). The founder's first review found two rows
confusing ("anything that will not work, let's not do that") and asked
about faster-whisper, which is reported to be faster.

Verified: faster-whisper is a Python library on CTranslate2 ("requires
Python 3.9 or greater", github.com/SYSTRAN/faster-whisper). It cannot be
embedded in a native Swift app without shipping a Python runtime.
whisper.cpp runs the same Whisper weights natively and is what native Mac
dictation apps use on Intel.

## Decision

- Exactly **one** model per architecture, everywhere (catalog, Models tab,
  onboarding, status bar, How it works): Apple Silicon → Parakeet v3;
  Intel → whisper.cpp `ggml-small` (multilingual, 466 MB).
- `ggml-base` is removed from the catalog. faster-whisper is not an option.
- No model picker exists on either architecture.

## Consequences

- Intel transcription is slower than `base` would be, in exchange for
  accuracy; Intel is the secondary platform. Revisit only with measured
  complaints — the swap is a one-line catalog change.
- `ModelCatalog.all` has two entries; tests assert one row per arch.
