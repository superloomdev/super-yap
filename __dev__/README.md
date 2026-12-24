# `__dev__/`

This folder holds machine-specific and secret development config: signing
identities, notary profiles, local tool paths, `.env` files, scratch notes.
Everything in it is gitignored except this README, so it is a safe place for
values that must never be committed. Build and release scripts read
`__dev__/*.env` if present and work fine when the folder is otherwise empty.
See `docs/dev-environment.md` for the full convention.

## Signing identity

`SY_SIGN_IDENTITY` defaults to `-` (ad-hoc). macOS may require fresh
permissions after an ad-hoc rebuild. Use the repair steps in the
[install guide](../docs/user-guide/install.md) if an old grant sticks.

For a Developer ID build, put the identities here in `release.env` —
full common names only, credentials stay in Keychain
(`docs/release-process.md`):

```sh
SY_SIGN_IDENTITY="Developer ID Application: … (TEAMID)"
SY_INSTALLER_IDENTITY="Developer ID Installer: … (TEAMID)"
SY_NOTARY_PROFILE="…"
```

Never a self-signed certificate. `scripts/dev-reset.sh --data` also removes
the app-data folder for a true first-run test.
