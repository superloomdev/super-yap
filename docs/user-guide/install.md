---
title: Install
order: 2
summary: Install with macOS Installer and download the speech model once.
---

# Install

1. Download the .pkg and double-click it — macOS Installer puts
   Super Yap in Applications. The filename and Introduction show the
   app version and build number. Click Continue when you're ready to
   install. If you have a DMG instead, open it and drag Super Yap into
   Applications.
2. Launch Super Yap. On the first run it asks for two permissions
   (see [Permissions](permissions.md)) and downloads the speech model.
3. The model is about 480 MB, downloaded once and kept on this Mac.
   "Downloading…" shows progress on the first screen, then a short
   "Preparing…" while it loads. When the row says Ready, the model is
   warm — dictation has no extra load wait at stop time.

## If macOS blocks the unsigned preview

The preview installer is unsigned and not notarized. Only proceed if you
downloaded it from the [official GitHub release](https://github.com/superloomdev/super-yap/releases)
and verified it against the accompanying SHA-256 checksum.

1. Double-click the downloaded .pkg and dismiss the macOS warning.
2. Open **System Settings → Privacy & Security** and select **Open Anyway**.
3. Confirm the prompt, then follow Installer's instructions.

See [Apple's guide to opening downloaded software](https://support.apple.com/en-us/102445).

## Update an existing install

Double-click the new .pkg — Installer asks you to quit a running
Super Yap and replaces the app automatically. With a DMG instead,
quit Super Yap, drag the new copy to Applications, and choose
Replace. Open the copy in Applications, not the one in the DMG.
Replacing the app alone does not change its data.

On the first launch after upgrading, Super Yap asks once per version
whether to keep your data — a fresh install never sees it. Keep My
Data is the default and continues
with your history, counts, and settings — choose it for normal signed
upgrades. Clean Upgrade keeps the
downloaded speech model and word counts, removes recent transcripts,
saved recordings, settings, and shortcuts, and asks for Microphone and
Accessibility access again.

macOS normally keeps your grants when you update a Developer ID
version from the same team with the same app identity. The first
signed build after a local ad-hoc version may ask again. Clean Upgrade
also asks again because it clears your old grants.

If Accessibility already
looks on in System Settings but Super Yap still shows Not allowed, quit
Super Yap. In System Settings › Privacy & Security › Accessibility,
select the old Super Yap row and click the minus button. Open the new
copy from Applications and grant access again. If the row is missing,
use the plus button to add Super Yap from Applications.

## Where data lives

Super Yap keeps its settings, model, and history under
`~/Library/Application Support/SuperYap`.

## Uninstall

Drag the app to the Trash. To remove its data too, delete the
container folder above.
