# Publishing Daily Light Bible

Status: the app was rewritten natively in Swift/SwiftUI (iOS 17+) after the
React Native version hit RN 0.76/Xcode incompatibilities on Codemagic. The
private repo `lolfallahlol-arch/daily-light-bible` and Codemagic app
`daily-light-bible` already exist (created for the RN version) — the repo
contents must be replaced with this native project (delete RN files, upload
native files), then run one `ios-simulator-check` build. No App ID or App
Store Connect record exists yet.

## 1. Name (try in order; availability confirmed only in ASC)
1. **Daily Light Bible & Prayer** (primary; in-app brand Daily Light Bible)
2. **Heaven Bible: Prayer & Sleep**
3. **Jesus Lights Bible: Prayer**

If a fallback is used, rename in-app branding/display name to match before
submission (Apple metadata consistency). Bundle/product IDs stay as-is:
bundle `com.abdulrahman.dailylightbible`.

## 2. Apple Developer portal
- Register App ID `com.abdulrahman.dailylightbible` with capabilities:
  **Sign in with Apple**, **In-App Purchase**. (No Push Notifications —
  reminders are local only; push entitlement/background mode removed.)
- Create App Store provisioning profile (suggested reference name
  `daily_light_bible_app_store`, as in codemagic.yaml) using the existing
  team distribution certificate (`cube_sprinkle_distribution` in Codemagic).

## 3. App Store Connect
- Create the app record (name per §1, bundle ID above, SKU e.g.
  `dailylightbible001`, primary language English).
- **Subscriptions:** create group "Daily Light Bible Pro" with:
  - `com.abdulrahman.dailylightbible.pro.monthly` — $5.99/month
  - `com.abdulrahman.dailylightbible.pro.yearly` — $39.99/year
  - Add a **3-day free-trial introductory offer** to both products
    (new subscribers). The app's paywall terms assume this configuration.
  - Localised display names/descriptions, review screenshot of the paywall.
- **Support tip:** create `com.abdulrahman.dailylightbible.support.blessing`
  as a **consumable** in-app purchase, $9.99, display name
  "Bless the Developer". Repeatable, unlocks nothing; frame it as a tip for
  the developer, never as a charitable donation (App Store guideline 3.2.2).
  Note: monthly price changed to $5.99 — update the existing monthly
  subscription price in ASC to match before release.
- **Privacy labels:** Email Address, Name, User ID, Other User Content
  (synced journal/notes), Purchase History — all linked, App
  Functionality, no tracking. Guests collect nothing. Privacy manifest is
  `DailyLightBible/PrivacyInfo.xcprivacy`.
- Privacy/terms hosted at
  `deathcreationmachine.github.io/daily-light-bible/privacy.html` /
  `terms.html` (source: `docs/`); enter privacy + support URLs in ASC.
- **Backend:** deploy `backend/` (daily-light-api) before release —
  steps in backend/README.md. Google sign-in needs the OAuth consent
  screen published (or test users added) in Google Cloud.
- Age rating: likely 4+ (no objectionable content; religious content is
  not a rating driver by itself — answer the questionnaire honestly).
- Beta test info (description, feedback email, phone) before external
  TestFlight — internal testing needs none of this.

## 4. GitHub + Codemagic
- Repo `lolfallahlol-arch/daily-light-bible` (private) and Codemagic app
  `daily-light-bible` already exist and are connected; workflows in
  `codemagic.yaml` are manual-only to protect free minutes.
- Replace repo contents with this native project, then run
  `ios-simulator-check`.
- Env group `app_store` with `APPLE_ID` = numeric ASC app ID.
- Fetch signing identities (team cert + new profile) into Codemagic.
- After the simulator check passes and §2–3 are done, run
  `ios-testflight` (submits to internal group "Internal Manual" — create
  it in ASC first, or adjust `beta_groups`).

## 5. Before App Store submission (blockers)
- [x] Worship audio: historic public-domain hymn recordings via Internet
      Archive (verified live). Sessions/devotionals remain device TTS,
      labeled honestly. Audio Bible streams real human narration (WEB read
      by Winfred W. Henson, public domain via eBible.org; earlier WEB
      edition, so a few words may differ from on-screen text).
- [x] Accounts + cloud sync implemented (`backend/`); deploy it and test
      sign-in/sync/delete end-to-end before submission.
- [ ] Host privacy/terms at the github.io URLs above; verify they load.
- [ ] Test IAP in sandbox: purchase, trial, restore, manage, expiry, and
      the $9.99 Bless the Developer tip (repeatable, grants nothing).
- [ ] Test Apple/Google/email sign-in + guest flow, sync across devices,
      account deletion; notifications morning/evening.
- [ ] Screenshots per STORE_LISTING.md; final icon check.
- [ ] Confirm store name vs in-app branding consistency (§1).
