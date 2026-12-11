# WordSprout — iOS app for TestFlight (via Codemagic)

A thin native iOS wrapper around the WordSprout children's phonics reading
app. The app lives in `WordSprout/www/` (`index.html` plus real asset files
under `www/assets/` — watercolor illustrations and pre-recorded audio)
and is shown full-screen in a `WKWebView`. This is the original
watercolor WordSprout version, not the simplified flat-icon rebuild.
The Xcode project references `www` as a folder, so every asset file
is copied into the app bundle preserving its path. All progress, stars and garden state
are stored on the device in the web page's `localStorage` — there is no
server, no ads and no third-party tracking.

## What's inside

| Path | What it is |
|---|---|
| `WordSprout/www/index.html` | The WordSprout app page (32 books, quizzes, stars, stickers, Report Card, My Garden). Fully offline; system rounded fonts, no network fonts. |
| `WordSprout/www/assets/` | 160 panel watercolor images (one per sentence page), 196 pre-recorded mp3 files (160 page read-aloud + 36 word sounds), watercolor header banner and My Garden / Stickers / Report Card artwork. |
| `WordSprout/*.swift` | Minimal native wrapper: `AppDelegate`, `SceneDelegate`, `ViewController` (WKWebView, auto-play audio allowed without an extra tap). |
| `WordSprout/Info.plist` | Bundle id `com.wordsprout.app`, version 1.0 (build 1), iPhone + iPad, portrait + landscape. |
| `WordSprout.xcodeproj/` | Hand-written Xcode project (iOS 15.0+, Swift 5, automatic signing). |
| `WordSprout/Assets.xcassets/` | App icon (yellow sprout + book, generated for this project) and launch background colour. |
| `codemagic.yaml` | Codemagic workflow: fetch signing files, build the .ipa, upload to TestFlight. |

**App contents (as built):** full English interface (no Chinese text);
watercolor WordSprout header banner (sprout growing from an open
storybook, books, smiling sun, watering can; "Little stories that help
you grow · Phonics Stage 1-4"); storybook watercolor My Garden /
Stickers / Report Card cards; 32 books, 8 per
Stage 1–4 (Stages 1–2: 4 pages, Stages 3–4: 6 pages), one sentence = one
picture, covers use one picture; pre-recorded British female read-aloud mp3 files plus in-book Auto Play
(Auto Play is inside each book only, never on shelf cards); Spell It! and Listen & Pick quizzes;
star rules (book: 1 finish / 2 most pages listened / 3 all pages; quiz:
1 complete / 2 mostly correct / 3 all correct); "How do stars work?"
behind a header button; shiny sticker every 20 stars to 200 (100/200
animated); Report Card; My Garden with 5 cartoon plants (Sunflower,
Rainbow Mushroom, Star Cactus, Moon Lotus, Bubble Coral, 7 growth stages,
visible change after watering, full bloom at stage 7); daily tasks +
watering; the watering message in **Garden Journal style** with a
lighter paper background (`#f8eed2`, leaf/flower doodles, stitched
edge, yellow washi tape, deep-green text); **Parents** area
behind a maths gate.

## 1. Push to GitHub

```bash
cd wordsprout-codemagic
git init
git add .
git commit -m "WordSprout iOS 1.0 for TestFlight"
git branch -M main
git remote add origin https://github.com/<your-username>/wordsprout-ios.git
git push -u origin main
```

## 2. Connect Codemagic

1. Log in to [Codemagic](https://codemagic.io) and add the
   `wordsprout-ios` repository.
2. Codemagic detects `codemagic.yaml` automatically — choose the
   **"WordSprout iOS TestFlight"** workflow.
3. Create the app record in **App Store Connect** first (it must exist
   before TestFlight upload): App name `WordSprout`, Bundle ID
   `com.wordsprout.app`, SKU `wordsprout-1`. Use the same bundle id if
   you change it here, update `codemagic.yaml` (`BUNDLE_ID`), the Xcode
   project (`PRODUCT_BUNDLE_IDENTIFIER`) and `Info.plist` together.

## 3. Set the signing secrets in Codemagic

In Codemagic: App settings → **Environment variables**. Add all four
(all marked *Secure*). **Never put real values in the repo.**

| Variable | Where to get it |
|---|---|
| `APP_STORE_CONNECT_ISSUER_ID` | App Store Connect → Users and Access → Integrations → App Store Connect API → Issuer ID |
| `APP_STORE_CONNECT_KEY_IDENTIFIER` | Same page → the Key ID of an API key with **Admin** or **App Manager** role |
| `APP_STORE_CONNECT_PRIVATE_KEY` | The `.p8` file downloaded **once** when that API key was created — paste the whole file contents |
| `CERTIFICATE_PRIVATE_KEY` | Any password you choose; Codemagic uses it to encrypt the distribution certificate it creates |

You need a paid **Apple Developer Program** account (US$99/year).
The first build creates the App ID, distribution certificate and
provisioning profile automatically (`fetch-signing-files --create`).

## 4. Build and TestFlight

1. Push to `main` (or press **Start new build** in Codemagic).
2. Codemagic builds the .ipa and uploads it to TestFlight. The .ipa is
   also kept under **Artifacts** (`build/ios/ipa/*.ipa`).
3. In App Store Connect → **TestFlight**, wait for processing, then add
   testers. The workflow publishes to the **Testers** beta group — if
   that group doesn't exist yet, remove the `beta_groups` block from
   `codemagic.yaml` for the first build, create the group, then restore it.
4. Testers install via the TestFlight app. Builds expire after 90 days.

## 5. Updating the app later

- **Content change** (books, wording, banner style): replace
  `WordSprout/www/index.html` and any changed files under
  `WordSprout/www/assets/`, commit and push —
  Codemagic builds on every push to `main`. The build number
  (`CFBundleVersion`) is set automatically from Codemagic's
  `BUILD_NUMBER` in `codemagic.yaml`, so repeat TestFlight uploads are
  not rejected as duplicates; only bump `MARKETING_VERSION` /
  `CFBundleShortVersionString` when you want a new version number
  (e.g. 1.0 → 1.1). The shared `WordSprout` scheme lives in
  `WordSprout.xcodeproj/xcshareddata/xcschemes/` — keep it committed,
  Codemagic's `--scheme WordSprout` build needs it on a fresh clone.
- **Icon / name / bundle id**: change the asset catalog / project
  settings, keeping bundle id consistent everywhere (see §2).

## Important: simulated purchases — not real IAP yet

The **HK$38 unlock-all** and **HK$8 Garden Boost** in this build are
**simulated preview unlocks** (a maths gate, no real charge, no Apple
in-app purchase). They are fine for family TestFlight testing, but before
any App Store release they **must** be replaced with real StoreKit
in-app purchases, with prices configured in App Store Connect.

## Children's-app rules to respect before App Store submission

- The app has no ads and no third-party tracking — keep it that way.
- Purchases must stay behind the **Parents** (parental) gate, and the
  app must not link out of the kids' area.
- You will need a **privacy policy** (the app collects no personal data;
  say so), the correct **age rating**, and the Kids Category age band
  (5 and under / 6–8 / 9–11) in App Store Connect.

## Known limitations of this package

- **Not built on a Mac here.** This package was assembled and checked on
  Linux (no Xcode here), so the .ipa itself has **not** been compiled in
  this workspace. The first Codemagic build is the real compile test —
  if it fails, the Codemagic log will point at the exact step.
- **Read-aloud:** pre-recorded British female mp3 files are bundled
  under `www/assets/audio/` (no speech synthesis, works offline) —
  still test Listen and Auto Play on a real device in TestFlight.
- **Fonts:** system rounded fonts only, so the app works fully offline.
- **No Apple credentials are included** in this package, by design.
  Codemagic needs the secrets in §3 or it cannot sign the .ipa.
