# Design notes — lessons from successful Bible/prayer apps

Clean-room patterns only: flows and product lessons from category leaders
(YouVersion, Hallow, Glorify, Abide, Pray.com). No copied copy, artwork,
branding, or pixel-for-pixel layouts. Daily Light Bible's look is its own:
editorial warm cream + deep blue, serif scripture, flat surfaces, no
gradients/glow/glass.

## Pattern → where Daily Light Bible implements it

1. **Daily flow, not a feature grid** (YouVersion "Daily Refresh", Glorify).
   Today tab is a guided sequence — Verse → Devotional → Prayer → Journal —
   with a 4-step progress rail and completion states (`TodayScreen.tsx`).
2. **Tap-a-verse action sheet** (YouVersion). Tapping any verse opens a
   sheet: 5 highlight colours, note, bookmark, copy, text share, verse-image
   share (`BibleScreens.tsx` Reader). Reader has A−/A+ text size, line
   spacing (Settings), light/dark/system.
3. **Forgiving offline streak** (YouVersion/Glorify lesson + complaint).
   Streak is computed from local activity dates only — fully offline — and
   a grace day repairs a single missed day once per rolling week
   (`AppStore.tsx` `applyGrace`). Visibility toggle in Settings (Hallow).
4. **Audio sessions with length choice** (Hallow 5/10/15, Abide 2/5/10/15).
   Every prayer/meditation/sleep session offers 5/10/15 minutes with guided
   steps, voice guidance, and a background-music toggle (`PrayScreens.tsx`).
   Sleep sessions add a sleep timer (Abide). *Deferred:* 2-minute option,
   nature/music mixer, offline audio downloads — needs licensed audio first.
5. **Journal prompt after every session** (Hallow). Finishing a session
   asks "what did you notice?" and saves straight into the prayer journal.
6. **Time-aware home** (Abide evening mode, Pray.com daily/nightly rhythm).
   After 8pm (or before 5am) the sleep card moves to the top of Today;
   mornings emphasise verse/devotional. Notifications have separate
   morning-verse and evening-prayer categories with independent toggles
   and times (`notifications.ts`, Settings).
7. **Browse by topic/feeling** (Pray.com). Pray tab filters by kind
   (prayer/meditation/sleep) and topic (anxiety, grief, gratitude, family,
   healing, forgiveness…).
8. **Generous free tier, locked items badged, contextual paywall** (Hallow).
   FREE/PRO badges (diamond) on every card; tapping a locked item explains
   and offers Pro in context — no nagging popups. Free includes a weekly
   rotating selection (`isSessionFree` in `content.ts`).
9. **Onboarding personalisation before paywall** (cross-cutting). Goals
   (up to 3 feelings/topics) → reminder time → soft paywall → optional
   Sign in with Apple/guest. Goals shape Today's suggested prayer.
10. **Paywall framing** (cross-cutting). Annual pre-selected with per-month
    framing ("about $3.33/month"), 3-day trial and renewal terms explicit,
    restore + manage links. No competitor names in-app; value stated plainly.
    ($39.99/yr undercuts the $69.99/yr premium end of the category.)
11. **Continue rails** (cross-cutting). Continue reading / active plan /
    continue listening cards on Today.
12. **Search across Scripture** (YouVersion). Whole-Bible offline verse
    search on the Bible tab. *Deferred:* unified search across
    prayers/courses/plans.
13. **Haptics on completion** (cross-cutting). Success haptic on daily-step,
    session, journal, and lesson completion; light impact on plan check-off.
14. **Inviting empty states** (cross-cutting). Bookmarks, journal, and
    search empty states explain the next action warmly.
15. **Verse images as shareable art** (YouVersion). Pro verse-image card
    (deep blue, cream serif, gold reference) captured via view-shot;
    free text share for everyone.

## Deferred (documented, not faked)

- Recorded music + offline downloads (placeholder music/TTS for sessions now;
  Audio Bible already uses real human narration, streamed).
- Background nature/music mixer; 2-minute session length.
- Unified cross-library search; seasonal series (Pray.com).
- Live cloud sync backend (queue + provider interface only).
- Widgets, Apple Watch, iPad-optimised layouts beyond `supportsTablet`.
