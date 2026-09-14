---
name: windtorrent-app-pages
description: Maintain WindTorrent's public introduction page, privacy policy, and app-ads.txt through the centralized MyPlayAppPages repository. Use when any of these public pages or their links need updating.
---

# WindTorrent App Pages

WindTorrent's public pages are maintained in the centralized repository, not in a replacement static-site directory in this app repository.

## Mandatory preflight before every page change

Before editing an introduction page, privacy policy, or `app-ads.txt`, check all of the following:

```bash
test -d /Volumes/Data/Code/GitHub/MyPlayAppPages
test -f /Volumes/Data/Code/GitHub/MyPlayAppPages/site.config.json
test -f /Volumes/Data/Code/GitHub/MyPlayAppPages/content/apps/windtorrent/intro.md
test -f /Volumes/Data/Code/GitHub/MyPlayAppPages/content/apps/windtorrent/privacy.md
test -f /Volumes/Data/Code/GitHub/MyPlayAppPages/content/apps/windtorrent/app.json
test -f /Volumes/Data/Code/GitHub/MyPlayAppPages/content/apps/windtorrent/app-ads.txt
```

If any check fails, terminate the operation and tell the user: `MyPlayAppPages 不存在或 WindTorrent 页面源文件不完整，已终止操作；请先恢复该工程。` Do not edit `firebase-hosting/public/` as a fallback and do not silently recreate the central project.

## Canonical values

- Product name: `WindTorrent`. The paid edition is `WindTorrent Pro`. Do not use `WindWalker` or `御风` in public page content.
- Free package: `com.hienao.windtorrent`.
- Pro package: `com.hienao.windtorrent.pro`.
- Free Google Play: `https://play.google.com/store/apps/details?id=com.hienao.windtorrent`.
- Pro Google Play: `https://play.google.com/store/apps/details?id=com.hienao.windtorrent.pro`.
- Introduction: `https://hienao-apps.pages.dev/windtorrent/`.
- Privacy: `https://hienao-apps.pages.dev/windtorrent/privacy/`.
- Per-app authorized sellers mirror: `https://hienao-apps.pages.dev/windtorrent/app-ads.txt`.
- AdMob authorized sellers discovery URL: `https://hienao-apps.pages.dev/app-ads.txt` (currently sourced from NFC Studio via `rootAppAdsSlug`; all apps on this hostname see the same root file).
- Site root: `https://hienao-apps.pages.dev`.
- Support: `shiwentao666@gmail.com`.

## Safe update workflow

1. Run the preflight checks above.
2. If privacy wording changes, inspect the current Flutter implementation, both Android flavor manifests, flavor-specific dependencies, analytics, advertising, licensing and storage behavior before changing claims. Both editions use Firebase Analytics; only Free contains advertising and UMP SDKs. Pro must be described as containing no advertising SDK and using Google Play application licensing. Do not equate "no advertising SDK" with "no analytics", and do not describe either edition as offering an in-app remove-ads purchase.
3. Hard rule: edit only `content/apps/windtorrent/intro.md`, `content/apps/windtorrent/privacy.md`, `content/apps/windtorrent/app.json` or its `app-ads.txt` in MyPlayAppPages. Never edit, commit, or treat generated HTML in `dist/` as source; change Markdown and rebuild instead. The legacy Firebase Hosting source has been removed and must not be recreated.
4. Run `npm run build` in MyPlayAppPages, review `/windtorrent/app-ads.txt`, and confirm the root `/app-ads.txt` matches the app selected by `rootAppAdsSlug`. WindTorrent seller changes do not change the root file unless WindTorrent is selected. Run `git diff --check` in both repositories.
5. Use `npm run deploy` from MyPlayAppPages for a production Cloudflare Pages release only after the requested release has been confirmed and the repository is on `main`.

The app's `AppConstants.privacyPolicyUrl`, tests and documentation must point to the canonical privacy URL above whenever the hosted page changes.
