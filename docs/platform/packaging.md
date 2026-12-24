# Packaging

What `scripts/release.sh` produces today, and the house DMG style.

## The pipeline today

`scripts/release.sh` runs, in order:

1. `scripts/lint.sh` · swiftformat + swiftlint --strict.
2. `scripts/test.sh` · the full suite.
3. PATCH bump in `version` (skipped if the version has no tag yet).
4. `scripts/generate.sh` · XcodeGen project + version injection.
5. `xcodebuild` release build, arm64, to `build/derived`.
6. Copy the app to `build/release/Super Yap.app`; unregister from
   LaunchServices so it never becomes a Finder citizen.
7. Guard: `CFBundleShortVersionString` must equal `version`.
8. Sign: `SY_SIGN_IDENTITY` from `__dev__/release.env`, else ad-hoc
   with hardened runtime. `--entitlements` is mandatory on the re-sign
   or the audio entitlement is dropped and the mic prompt never shows.
9. DMG into `build/dist/` + `SHA256SUMS`.
10. Roll `CHANGELOG.md`, release commit, annotated tag. Never pushes.

## The house DMG style

- Window: fixed size, app icon on the left, `Applications` alias on the
  right, minimal chrome.
- Background: original indigo gradient artwork (house accent #5E5CE6),
  drawn for this project. Never a copied image.
- DMG contains only `Super Yap.app` + `Applications`; older DMGs are
  removed from `build/dist/` before shipping.
- Verification after every build: audio entitlement present, bundle id,
  ad-hoc/runtime flags, deep signature verify, arm64, nothing mounted.

## Signing roadmap

- **Now:** ad-hoc signature with hardened runtime for local and test
  builds.
- **Planned (not done):** Developer ID application certificate +
  notarization once the founder's Apple Developer account is set up.
  `SY_SIGN_IDENTITY` and `SY_NOTARY_PROFILE` env hooks in
  `__dev__/release.env` already switch the pipeline over; no script
  changes needed then.
