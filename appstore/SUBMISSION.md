# ScratchClip 1.0: App Store submission

App ID 6848113622 · `dev.aurasilos.JustClip` · iOS and macOS 1.0, both "Prepare for Submission"

| Path | What it is |
|---|---|
| `ios/metadata`, `mac/metadata` | Listing text, pushed separately because the two apps differ. Name, subtitle and privacy URL are shared, so they're only in `ios`. |
| `mac/screenshots` | Full Mac set, with a corrected second image. |
| `web/scratchclip` | Privacy and support pages, to host at aurasilos.dev. |

The iPhone, iPad and iPhone Duo screenshots are already uploaded. Their sources are in `Design/AppStore/Marketing`, next to this repository.

## Push

```sh
S=~/.claude/skills/app-store-connect/scripts; B=dev.aurasilos.JustClip
$S/asc.py metadata-push --app $B --platform IOS    --dir appstore/ios/metadata --dry-run
$S/asc.py metadata-push --app $B --platform MAC_OS --dir appstore/mac/metadata --dry-run
$S/asc.py screenshots-push --app $B --platform MAC_OS --dir appstore/mac/screenshots --replace --dry-run
```

Remove `--dry-run` to apply.

## Set in App Store Connect

- Category: Productivity. Secondary: Utilities.
- Copyright: `2026 Aura Calle Silos`
- Age rating: No or None to everything. Pages are private, so there's no user-generated content to declare, and links open in the browser, so there's no unrestricted web access.
- Price: €1.99, based on Spain, with Apple's automatic prices elsewhere.
- Countries: all 175, plus any Apple adds later.
- Export compliance: only exempt encryption, declared in the project.

## Fill in by hand

- App privacy: Data Not Collected. Pages sync through the user's private iCloud database, which the developer can't read. This matches the `PrivacyInfo.xcprivacy` files.
- Content rights: no third-party content.
- App Review contact: name, phone and email. No demo account needed.
- Paid Apps Agreement: must be active to sell a paid app.

## Notes for App Review

iPhone and iPad:

> No account or login is needed. The app opens on a blank page: type "# Title" or "- [ ] Task" to see the Markdown rendering. To draw, tap Aa and then Drawing on iPhone, or the pencil button in the toolbar on iPad. To test sharing, share a link or photo from Safari or Photos, choose ScratchClip, pick a page, then open the app. Sync uses the user's private iCloud database, so it needs a device signed in to iCloud. Everything else works without it.

Mac:

> No account or login is needed. Besides its main window, the app has a menu bar icon. Click it, or press Control-Option-J in any app, to open quick add: type some text, choose a page and press Return. The shortcut can be changed in Settings. "Open ScratchClip at login" is off by default. Drawings are made in the iPhone and iPad app and are shown, not edited, on the Mac. Sync uses the user's private iCloud database and needs a Mac signed in to iCloud.

## Before submitting

- [x] Host the two web pages. They're live, from `public/scratchclip/` in the `aurasilos.dev` repo.
- [x] In CloudKit Console, deploy the `iCloud.dev.aurasilos.JustClip` schema to Production. Without it, sync won't work in the App Store version.
- [x] Upload new builds for iOS and macOS. Build 2 is attached to version 1.0 on both platforms.
- [ ] Test sync between two devices with the TestFlight build.
- [ ] Submit both versions.
