# Daily Light Bible (native iOS)

A calm Christian Bible & prayer app, written natively in **Swift + SwiftUI**
(iOS 17+, iPhone + iPad). This replaces the earlier React Native version,
which hit React Native 0.76 / current-Xcode incompatibilities on Codemagic
(AsyncStorage deployment target, fmt consteval). Design, content, and the
bundled Bible text were carried over unchanged.

- Bundle ID: `com.abdulrahman.dailylightbible`
- Display name: Daily Light Bible
- Store-name priority: 1) Daily Light Bible & Prayer,
  2) Heaven Bible: Prayer & Sleep, 3) Jesus Lights Bible: Prayer
  (see PUBLISHING.md)

## Features

- **Today**: guided Verse → Devotional → Prayer → Journal flow, daily verse,
  time-aware evening sleep emphasis, continue rails, forgiving fully-offline
  streak with weekly grace-day repair and visibility toggle.
- **Bible**: complete public-domain World English Bible bundled offline
  (66 books / 1,189 chapters / 31,103 verses, `DailyLightBible/bible.json`),
  whole-Bible verse search, tap-a-verse actions (5 highlight colors, notes,
  bookmark, copy, share; Pro verse-image sharing via ImageRenderer), saved
  library, Pro human-voice Audio Bible (real narration, see below).
- **Pray**: 20 guided prayer/meditation/sleep sessions at 5/10/15 minutes
  with topic browsing, background-music toggle, sleep timer, post-session
  journal prompt; prayer journal with categories and answered toggle.
- **Library**: Bible-in-a-Year (365 days) + 5 reading plans, 3 worship
  playlists (historic public-domain hymn recordings), 4 short courses,
  32 devotionals (read or listen).
- **More**: optional account (Apple / Google / email) with cloud sync,
  or guest; appearance (light/dark/system),
  adjustable scripture text size/line spacing, morning/evening notification
  toggles and times, subscription management, privacy/terms, delete data.
- **Onboarding**: 5 steps (welcome → goals → reminder time → Pro info (no paywall sheet; value-first prompt after first devotional, 7-day cooldown) →
  optional sign-in), skippable; guest mode fully functional.

## Free vs Pro

Free: Bible, daily verse, daily devotional, core journal, rotating limited
sessions/playlists/sleep content, 1 reading plan, 50 notes / 50 highlights.

Pro ($5.99/month or $39.99/year, StoreKit 2, 3-day free trial via App Store
Connect introductory offer, restore purchases): full prayer/meditation/
sleep/course library, all reading plans, human-voice Audio Bible, all
worship playlists,
unlimited notes/highlights, verse image sharing. Product IDs:
`com.abdulrahman.dailylightbible.pro.monthly` / `.pro.yearly`.

**Bless the Developer**: a one-time $9.99 consumable tip
(`com.abdulrahman.dailylightbible.support.blessing`, repeatable, unlocks
nothing), shown in More and on the paywall. It is a tip for the developer,
not a charitable donation.
`DailyLightBible.storekit` is included for local testing; a dev-only Pro
toggle exists behind `#if DEBUG`.

## Honest limits (before App Store release)

- **Audio Bible is real human narration**: the Pro Audio Bible streams the
  public-domain World English Bible read by Winfred W. Henson (via
  eBible.org), one MP3 per chapter; if a stream fails it falls back to
  on-device text-to-speech. Streaming needs internet (offline download is
  future work), and the narration is an earlier WEB edition, so a few words
  may differ from the on-screen text.
- **Worship audio is real**: playlists stream historic public-domain hymn
  recordings (published before 1923) from the Internet Archive — vintage
  sound, honest artist/year labels in `DailyLightBible/Content.swift`.
  Devotionals and sessions use on-device text-to-speech, and the app says
  so when narration falls back to the device voice.
- **Accounts + cloud sync are real**: optional Apple / Google / email
  accounts with server-verified tokens and last-write-wins sync of the
  library document (`backend/`, Cloudflare Worker + D1 `daily-light-api`;
  see backend/README.md for deploy steps). Guests keep everything on
  device. **No ads anywhere, and no Remove Ads product.**
- **Email reset**: real code flow (backend + app) gated on Resend secrets (`RESEND_API_KEY`, `RESET_FROM_EMAIL`); until configured the app honestly says reset is unavailable. No email verification yet.
- **IAP needs App Store Connect**: subscription group, both products, the
  3-day introductory offer, and the $9.99 consumable support tip must be
  created (PUBLISHING.md); paywall falls back to $5.99/$39.99 display (tip
  $9.99) until StoreKit returns live prices.
- **Privacy/terms URLs** point at
  `deathcreationmachine.github.io/daily-light-bible/privacy.html` and
  `terms.html` (parent hosts `docs/` there).

## Build

Open `DailyLightBible.xcodeproj` in Xcode 15+, scheme `DailyLightBible`.
CI: `codemagic.yaml` (manual-only `ios-simulator-check` +
`ios-testflight`) and a manual GitHub Actions check. Structural checks:
`python3 scripts/check.py`.

See DESIGN_NOTES.md for the category-leader design patterns this app
follows, STORE_LISTING.md for store copy, PUBLISHING.md for the release
sequence.
