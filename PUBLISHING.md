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
  **Sign in with Apple**, **Push Notifications**, **In-App Purchase**.
- Create App Store provisioning profile (suggested reference name
  `daily_light_bible_app_store`, as in codemagic.yaml) using the existing
  team distribution certificate (`cube_sprinkle_distribution` in Codemagic).

## 3. App Store Connect
- Create the app record (name per §1, bundle ID above, SKU e.g.
  `dailylightbible001`, primary language English).
- **Subscriptions:** create group "Daily Light Bible Pro" with:
  - `com.abdulrahman.dailylightbible.pro.monthly` — $6.99/month
  - `com.abdulrahman.dailylightbible.pro.yearly` — $39.99/year
  - Add a **3-day free-trial introductory offer** to both products
    (new subscribers). The app's paywall terms assume this configuration.
  - Localised display names/descriptions, review screenshot of the paywall.
- **Privacy labels:** Data Not Collected (current build: local storage,
  optional Sign in with Apple identifier, Apple-processed purchases).
  Revisit if/when cloud sync goes live. Privacy manifest is
  `DailyLightBible/PrivacyInfo.xcprivacy`.
- Host `docs/privacy-policy.md` and `docs/terms.md` at public URLs and
  enter them in ASC (privacy URL required; support URL required).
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
- [ ] Replace placeholder audio (SoundHelix samples + TTS narration) with
      licensed/original recordings; update `DailyLightBible/Content.swift`.
- [ ] Decide cloud sync: wire iCloud/CloudKit or Supabase provider behind
      `SyncProvider` in `DailyLightBible/Store.swift`, or remove sync from store description.
- [ ] Host privacy/terms URLs; update in-app copies if text changes.
- [ ] Test IAP in sandbox: purchase, trial, restore, manage, expiry.
- [ ] Test Sign in with Apple + guest flow; notifications morning/evening.
- [ ] Screenshots per STORE_LISTING.md; final icon check.
- [ ] Confirm store name vs in-app branding consistency (§1).
