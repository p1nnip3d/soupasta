# SouPasta: how we work

SouPasta is a recipe website (https://soupasta.onrender.com) with an iPhone app and an Apple Watch app.
The owner is not a programmer: explain things in Russian, simply, with the gist and no code details.

## Rules from the owner

- The project lives on the owner's Mac in this folder. It is a git repository (`p1nnip3d/soupasta`).
  Render deploys `main` to the public site automatically.
- Work on a branch, never on `main`: `local-dev` on the Mac; cloud sessions push to their own `claude/...` branch.
  Make and check every change locally first: the local server and the iOS/watch apps built in Xcode.
  Merge into `main` and push **only** when the owner says «выкладываем» / «выкати в паблик» (or clearly asks to publish).
- Never put `.env`, keys or passwords (OpenRouter and others) into git. The public site's OpenRouter key lives in Render's secrets.
- Every user has their own store session; each needs their own store account.
- The iOS app talks to the public server (`https://soupasta.onrender.com/`) so it works away from home. Keep it that way.
  Debug builds only have a switch in Profile → «Локальный сервер (Mac)» that points the app at `npm start` on the Mac,
  to try server changes before publishing. The Mac's name is in `ios/Config/Local.xcconfig` (not committed).
- Every change goes to both the website and the iOS app (and the watch app where it applies).
- After every iOS change: build, install and launch on the owner's iPhone (and the watch app on the watch if it changed).
- The web logo file stays as it is; only the iOS app icon was redrawn.
- Editing `ios/SouPasta.xcodeproj/project.pbxproj` is allowed when a feature needs it.
- Development and publishing steps for the owner: README, section «Разработка и публикация».

## Website

- Local server: `npm start` → http://127.0.0.1:4173. Restart it only after `server.mjs` changes.
  New static files must also be listed in the static file map at the top of `server.mjs`.
- Main files: `index.html` (page and most logic), `soupasta-settings.css` (styles that override older ones),
  `server.mjs` (API, store, AI), `cooking-mode.mjs`, `recipe-share.mjs`, `recipe-import.mjs`, `weekly-menu*.mjs`.
- Check every .mjs with `node --check` before publishing.
- Browser checks: Playwright scripts in `/tmp/soupasta-pw` on the Mac (`check.mjs`, `home.mjs`), run with
  `PLAYWRIGHT_BROWSERS_PATH=/tmp/soupasta-pw/browsers node check.mjs`. They mock the AI endpoints.
  If `/tmp` was cleared, recreate them.

## iOS, widget and watch

- Project: `ios/SouPasta.xcodeproj`. Targets: `SouPasta` (app), `SouPastaTimerWidget` (Live Activities:
  kitchen timers and the current cooking step), `SouPastaWatch` (watch app).
- Shared code: `ios/Shared` (app + widget), `ios/WatchShared` (app + watch).
- Free Apple developer account: no TestFlight; apps installed from the Mac stop opening after 7 days and need reinstalling.
- Set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` for all Xcode commands.
- Find the iPhone and watch ids with `xcrun devicectl list devices`.
- Simulator check: `xcodebuild -scheme SouPasta -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build -quiet`.
- Device build (builds the watch app too):
  `xcodebuild -scheme SouPasta -configuration Debug -destination 'id=<iPhone id>' -derivedDataPath /tmp/soupasta-device-build -allowProvisioningUpdates build -quiet`
- Install and launch on the iPhone:
  `xcrun devicectl device install app --device <iPhone id> /tmp/soupasta-device-build/Build/Products/Debug-iphoneos/SouPasta.app`
  `xcrun devicectl device process launch --device <iPhone id> --terminate-existing app.soupasta.ios`
- Install and launch on the watch (often needs 2–3 tries; the watch must be awake):
  `xcrun devicectl device install app --device <watch id> /tmp/soupasta-device-build/Build/Products/Debug-watchos/SouPastaWatch.app`
  `xcrun devicectl device process launch --device <watch id> --terminate-existing app.soupasta.ios.watchkitapp`
  If it fails, ask the owner to unlock the phone and raise the wrist, then retry.
- Watch and phone talk through WatchConnectivity (`ios/SouPasta/WatchSync.swift`, `ios/SouPastaWatch/WatchStore.swift`):
  recipe on screen, cooking step, timers, shopping list.

## Stores

- Yerevan City works through the `yerevan-city-mcp` package, one session per user (see `server.mjs`, `store-link.mjs`).
- Zovq (zovq.am, a Shopware shop) works without a package: `zovq-shop.mjs` (login with the site's email and password,
  search, cart, addresses) and `zovq-names.mjs` (Armenian → Russian product names). Requests choose the shop with
  `shop: "zovq"`; without it the server uses Yerevan City. The website and the iOS app both have the store switch.
- Linking a store login to a SouPasta account needs the `storeConnections/{shop}` rule from `firestore.rules`
  deployed with `firebase deploy --only firestore:rules`.
