# Porting the Android app to iPhone

The iPhone app shares Android's features, authored content and business rules while feeling
native to iOS. Keep Orbitara's fonts, colour tokens and engravings; use native navigation,
swipe-back, sheets, controls, alerts, haptics, Dynamic Type and VoiceOver. A platform-appropriate
layout or interaction may differ from Android when it makes the iPhone experience better.
Android's current active Compose code and the shared Kotlin core are references for behavior
and content, not a requirement to reproduce Android chrome or every layout.

This file is the acceptance checklist. Existing checked boxes record earlier acceptance; do not
tick additional boxes from compilation alone. Emulator interaction is cancelled by the owner.
Code work uses generic iOS builds and relevant host checks; the owner will verify visual,
interaction, accessibility, store and device behavior manually. No recurring checks are scheduled.

## How each screen is ported

1. Read the active Compose screen and the shared rules/content it uses; distinguish active flows
   from unused legacy components and preserve concurrent work in both repositories.
2. Build the SwiftUI experience under `Orbitara/<Area>/`, using `Theme/` tokens and native iOS
   conventions. Favor clear hierarchy, readable type and accessible controls.
3. Keep authored copy and business rules aligned. Borrow the better idea from either platform,
   adapting layout and interaction to iOS instead of mechanically copying Android.
4. Pure domain logic belongs in the shared Kotlin core with parity coverage, not a second Swift
   implementation. Native presentation and platform services stay in Swift.
5. Run a generic iOS build and appropriate host checks. Document platform differences and the
   owner's remaining manual checks. Do not boot, install, launch, control or reset an emulator.

## Foundation

- [x] Xcode project, fonts, logo, app icon, colour tokens (light and dark)
- [x] Shared Kotlin core linked (`OrbitaraCore`): planetary engine, Moon, kundali layout, chart types
- [x] Full palette from `theme/Color.kt` (both palettes) and the app's own day/night switch
- [x] Type scale from `theme/Type.kt`
- [x] Today primitives from `ui/home/today/TodayDesign.kt` (card, eyebrow, hairline, pills); skeleton lines still to do
- [ ] Motion from `theme/Motion.kt`, press feedback from `theme/PressIndication.kt`
- [x] Engraved sky (`ui/components/sky/`): star field, constellation lines, engravings, and
      SkyRotation (own sign on an account's first open, then a fresh plate each launch)
- [x] Root flow from `Navigation.kt`: onboarding until a profile exists, then the main app
- [x] Tab bar from `ui/main/` (Home, Ask, Journal, Explore, Profile)

## Onboarding (`ui/onboarding/`, in order)

- [x] Welcome: live sky wheel, "Astrology that shows its work.", slide to begin, day/night switch
- [x] Name, birthday and which describes you (`BirthDetailsScreen`)
- [x] Birth time (`BirthTimeScreen`)
- [x] Birth place (`BirthPlaceScreen`; place search)
- [x] Focus (`CosmicFocusScreen`)
- [x] Sky assembly (`CosmicProfileBuildingScreen`) and the Big Three (`BigThreeRevealView`)
- [x] Sign up (`ui/auth/SignupScreen`): email, Sign in with Apple, Google; links the anonymous session
- [ ] Premium offer (`ui/premium/PremiumScreen`)
- [x] Life rating (`SelfRatingScreen`)
- [x] Notifications ask (`NotificationsAskScreen`)
- [ ] Check which of these are still reachable: BigThreeReveal, ChartReveal, TeaserReading, Passion,
      PastLives, History, OrbitaraStoryAndComparison, CinematicLaunch
- [x] Login (`ui/auth/LoginScreen`): restores the profile from the cloud backup, forgot password

## Home (`ui/home/`)

- [x] Today page (`TodayHomeScreen`; `HomeScreen.kt` is the unused legacy one): header with greeting,
      date and day/night switch, sign plate backdrop, pull to refresh
- [ ] Today: streak mark, Sun/Rising read-for switch, compact bar on scroll, share moment,
      tense-sky line, Your person, add-widget link, On record
- [x] Horoscope card: headline, paragraphs, practical picks, today at a glance, why, one
      thing to do, mood, colour, number (newer pick rows/explanations/export code added;
      manual acceptance remains, including driver sheets)
- [x] Moon card (MoonPhase.kt) and Moon in the real world; rise and set for the birth place
- [x] Daily question card ("Ask the astrologer"), from the shared question bank
- [ ] Moon history sheet ("Last 7 nights"). The daily horoscope
      is 12 a day, one per sign, generated once and cached on the backend
      (`backend/functions/dailyHoroscope.js`, Firestore `dailyHoroscopes`). The iPhone fetches the
      same one from `GET /horoscope/daily` as Android (`BackendApiClient`), never generates per
      reader, and uses the shared Moon reading when the published reading is unavailable.
- [ ] On record, Moon history sheet, offer sheet and rotation, add-widget link
- [ ] Insight banner, mystery blessing card, announcement card

## Ask (`ui/ask/`)

- [x] Ask: topics, daily openers, the question library, POST /ask with the same body as
      Android, follow-ups, "what this reading draws on", notice cards with Android's titles
- [ ] Ask: AskVisuals (living sky, orbit while writing), composer ideas and voice, deep reading
      pill, question meter, your-person prompt, Ask language, purchases from notices;
      private in-app answer reporting (active Android AnswerReportSheet/AnswerReports)

## Journal (`ui/journal/`)

- [x] Journal: starters, entries (date, mood, question, words, Talk it through), the writing page
      with the day's question and mood words, edit and delete; protected account-bound local files;
      finished entries export Android's JSON and restore from the cloud backup
- [ ] Journal: saving readings from Ask into the journal ("ask:" entries display already);
      resumable drafts and dedicated entry reader (code added; manual acceptance remains);
      per-entry synchronization/outbox (code added; live cloud/device acceptance remains)

## Explore (`ui/explore/`)

- [x] Explore: date, Tonight (orbit ring turned to the horizon, the two leading planets, the Moon
      line, what is up now, Mercury's direction and next station, the Moon's house for you, the next
      sky event), the big three (pages from SignReadings), tools (Birth chart, Intimacy, Tarot,
      Numerology, Journal), the twelve signs and sign pages, today's three long reads
- [x] Pushed pages: the sky now (almanac table), each planet, coming up in the sky, each event,
      every long read with Keep reading, a searchable index of long reads, the birth chart
- [x] Tarot (card of the day, the three-card spread for Pro, the paragraph that reads them
      together, Read it against my chart) and Numerology (personal year and day)
- [ ] Explore: Year ahead, Compatibility, Palm reading, Orba, Sound; the feature info sheet; the
      retrograde guide on event pages; remote feature flags

## Profile (`ui/profile/`)

- [x] Profile: header, Big Three (fills a question into Ask), birth chart wheel, account,
      library, chart details, notifications, dark mode, help, rate, terms, log out, delete account
- [ ] Profile: Pro and membership card, invite, compatibility, Your 2027, your person, streaks,
      Ask language, avatar picker, edit name and missing birth details, streak roadmap,
      notification settings sheet, chart print studio
- [ ] Admin panel (admins only)

## Chart (`ui/natal/`)

- [x] Birth chart page: the wheel, the big three, every placement with its house (tap to ask)
- [ ] Chart: big three intro on first open, planet and house sheets, chart story reader, report PDF

## Partner and compatibility (`ui/partner/`, `ui/compatibility/`)

- [ ] Set partner, your person, partner change paywall, compatibility result and matcher

## Tarot (`ui/tarot/`)

- [x] Tarot screen and reading (card faces drawn natively; see Explore)

## Orba (`ui/void_/`)

- [ ] Void screen and experience, audio

## Premium (`ui/premium/`)

- [x] Pro paywall (Premium/PaywallView)
- [ ] Paywalls: natal chart unlock, compatibility report, year forecast, partner change
- [ ] Buy credits, welcome and celebration screens, purchase feedback

## Data and services (Swift side)

One backend for both apps: nothing iPhone-only on the server.

- Firebase: the same project (`astrocat-22bb8`), with the iPhone added as a second app. Same users,
  Firestore, cached daily horoscopes, App Check.
- Backend: the same functions and URL as Android's `BACKEND_URL`, called with the same Firebase ID
  token and App Check token. The URL and keys go in an uncommitted `Config/Secrets.xcconfig`, as
  Android keeps them in `local.properties`.
- RevenueCat: the same project, with App Store products added beside the Play ones under the same
  entitlements (`pro`, `natal_chart`). Log in with the Firebase UID exactly as `BillingManager`
  does, so a purchase on either phone unlocks both once signed in.

- [x] Profile storage (`UserManager`), onboarding draft
- [x] Backend client (`BackendApiClient`): Firebase ID token, x-client-id, time zone; one retry
      on 401. App Check (App Attest) waits for the developer account; the server is in monitor mode
- [x] Sign in with Apple and Google (`AuthManager`), cloud backup (`CloudBackupManager`; the profile
      fields only, same documents, merged so Android's streak and journal stay), account deletion
      with Apple token revocation
- [x] Pro subscription via RevenueCat (same project and `pro` entitlement; logged in with the Firebase
      uid): a native purchase sheet with live prices, Restore, Apple's subscription terms; offered
      from Ask notices, three-card Tarot, Intimacy and Profile; Manage opens Apple's own sheet
- [ ] Credit packs, natal chart unlock, compatibility report, 2027 forecast, partner change
- [ ] Analytics and Crashlytics, remote config, streaks, tarot history, chart cache
- [x] Notifications: morning reading (with that day's real headline) and night reflection (that day's
      journal question), planned seven days ahead on the phone; settings page in Profile
- [x] Push via Firebase Cloud Messaging and APNs: token in users/{uid}.fcmToken as Android writes it,
      foreground banners, a tapped question opens Ask (works on a device once the APNs key is in Firebase)
- [ ] Android's DailyLoop planning
- [x] Widgets in WidgetKit: Today (small, medium, Lock Screen) and Moon tonight (small, Lock Screen, StandBy)
- [ ] Palm scan camera, sharing cards, review prompt, deep links, referral

## Shared core, still to move (`shared/` in the Android repo)

- [x] Ask question bank and the day's recommended questions (70,272 cases checked)
- [x] Long reads (readables), sign readings, the twelve signs, sky events to 2028, tarot deck and
      readings, numerology (all with parity tests)
- [ ] Interpretations, aspect snippets, pre-generated content, retrograde guide
- [x] Tarot data and readings database, tarot synthesis
- [ ] Compatibility engines and poetry, report builders (natal, year 2027, compatibility)
- [x] Local natal chart and the Western view (`LocalNatalChart`, `westernView`), 750 charts checked
- [ ] Numerology, Vimshottari dasha, Western charts, transits 2027 (shared
      Vimshottari calculation now used by the iPhone Vedic chart and Ask)

## Differences from Android

- Text uses the same variable fonts and axis values. Cormorant now uses the bundled real
  variable italic; its glyph outlines and weight axis were verified in the November font pass.
- The tab bar is Orbitara's quiet full-width bar: five icon/name positions on the page's paper,
  a fine hairline and a slim gold ribbon above the selected tab. Icons follow Android's own set:
  house, message bubble, book, compass and person. Content-focused pages hide the bar and use
  native Back navigation; each retained tab reports its own navigation state.
- The birthday is chosen on the native date wheel instead of three dropdowns; Continue stays off
  until the wheel has been moved (or a saved draft brings the date back), then the same read-back
  card confirms it.
- Day/night follows the same clock (parchment 7:00 to 18:59) and the same switch override.
- Every question page uses the same layout (OnboardingQuestion: optional gold label, 38pt serif
  question, one line under it); Android's older time and place pages use a smaller title.
- Birth time uses Android's astronomical dial (hour and minute orbits, Sun or Moon riding the
  hand), with the native time wheel one tap away as the standard picker.
- Birth place is searched with Apple Maps (no key; returns coordinates and time zone, stored on the
  profile as `timeZoneId`) and a picked place is confirmed on a small map. Popular cities are the
  same lists.
- Sign-up and log in use the onboarding look (serif title, one card, native fields with password
  autofill) instead of Android's dark glass panel, and add Sign in with Apple above Google.
- Ask opens on the topic of the reader's focus; Android opens with no topic chosen.
- Explore uses a native large title and pushes its deeper pages (sky table, planets, events, long
  reads, the chart, Tarot) instead of Android's bottom sheets; signs and the big three are sheets
  with detents. The sky now shows the bodies the phone computes (Sun to Saturn and the nodes).
- Tarot follows Android: the landing under Draco with two spreads between hairlines, and a
  reading screen where cards are drawn face down and turned with a tap (Android's sigils).
- Navigation bar titles use the serif; profile notifications open a native settings page.
- Profile is an iOS Settings-style grouped list (its own serif title under the status bar, SF
  Symbol rows, log out and delete at the end). Journal has Android's daily page (date, themes, one
  question, Another question) above iOS entry rows with swipe to edit or delete. Ask has a native
  inline bar (questions left, the question library, day and night) and a Messages-style composer.
- The launch screen is the same deep-space colour as Android's splash (#0A0A12), not white.
- The chart step plays Android's reveal film (globe, day count from J2000, sidereal turn, horizon,
  zodiac ring) with every number from the birth moment, then Android's Big Three chapters.
- The notifications step is only shown while iOS has not asked yet (iOS shows its prompt once).
- Life rating uses a tick ruler with a haptic at each whole number in place of the magnetic
  ruler; same eleven rungs, word for word.

The current direction is native iOS quality with shared content and rules. Neither platform’s
layout automatically overrides the other; deliberate platform differences are welcome.

## Apple features (App of the Day)

Built in Apple's own technologies, not only ported, because editorial featuring is the goal.

- [x] Sign in with Apple beside Google and email, held to the same log in / sign up rules
- [x] WidgetKit: Home Screen, Lock Screen and StandBy widgets (today's reading, the Moon)
- [ ] Live Activity and Dynamic Island for the Moon and big transits (local implementation
      in place; device acceptance and remote delivery remain)
- [x] App Intents: Siri, Shortcuts and Spotlight (Today, Ask Orbitara, Moon tonight)
- [ ] Full Dynamic Type and VoiceOver pass on every screen
- [ ] In-app events on the App Store (eclipses, retrogrades, new and full Moons)
- [x] App Check: App Attest in release, the debug provider in debug; X-Firebase-AppCheck on every call
      and a single-use token on /ask, as Android sends
- [x] StoreKit purchases through RevenueCat, push via APNs
- [ ] Fast cold launch, no crashes, a minimal privacy label

## Needs the account owner

- [x] Firebase: add the iOS app (bundle ID `com.orbitara.astrology`), download `GoogleService-Info.plist`
- [x] Google Sign-In iOS client ID (comes in `GoogleService-Info.plist`); no place-search key
      needed (Apple Maps)
- [ ] Firebase console: turn on Apple under Authentication > Sign-in method
- [ ] Apple Developer membership; then Sign in with Apple on a device, App Attest, push
      notifications, in-app purchases
- [ ] RevenueCat: iOS app and App Store products matching the Play ones

## Continuation verification — 22 October 2026

See [the continuation report](docs/qa/ios-continuation-2026-10-22.md) for the implemented Ask/Journal, language, Home, profile editing, onboarding offer and streak changes. The final simulator build and Ask/streak automated checks pass. New UI checklist entries remain open because simulator startup/installation stalled; visual and interaction checks are still required.

## Code continuation — 23 October 2026

Added Orba, Sound with the original audio, Moon history, safe app links, Reduce Motion handling and the question-pack purchase flow. Build and automated checks pass. Emulator work was stopped at the owner’s request; UI and purchase verification will be manual. See [the current progress and manual-check report](docs/qa/ios-progress-2026-10-23.md). The broad acceptance boxes above remain open until those checks are completed.

## Code continuation — 24 October 2026

Added the independent compatibility-report flow, shared Android report calculations/content, a native reader and paginated PDF export, saved reports, report purchase and partner-change purchase. The existing server owns unlocks and delivery. Code/build checks are recorded in [the report continuation notes](docs/qa/ios-reports-2026-10-24.md); UI and store sandbox acceptance remain manual. Emulator work remains cancelled.

Added natal and 2027 reports next: shared Android builders and interpretation libraries, background calculations, native readers and PDF exports, saved editions, non-consumable purchases and restore. See [the personal report continuation](docs/qa/ios-personal-reports-2026-10-24.md) for code verification and owner manual checks. Report acceptance boxes remain open until those checks are done.

Added native palm capture/photo selection, explicit metered upload, shared response validation/access policy, the palm reader with annotations and temporary protected sessions, plus shared retrograde guides on event pages. See [palm and retrograde verification](docs/qa/ios-palm-and-guides-2026-10-24.md). Emulator work remains cancelled; device/UI acceptance is manual.

Added Home's compact scrolling title and Ask's ideas/voice composer, explicit transcript review, Your person prompt and reduced-motion orbit loader. Ask retries now enforce the original account through token lookup and discard stale answers. Build/offline verification and manual checks are in [Home and Ask continuation](docs/qa/ios-home-ask-2026-10-24.md). Voice drafts wait for Send on iOS; Android's automatic voice-send countdown is deliberately omitted. Acceptance boxes remain open for manual UI/device comparison.

Added the shared Control Center config parser, per-account cached remote feature switches, dismissible Home announcements, supported tool links, paused feature/maintenance screens, and the shared real-sky tension line. [Configuration continuation](docs/qa/ios-home-config-2026-10-24.md) records verification and platform limits. The current server version gate is Android-specific and is not applied to iOS. Offer rotation/invites and Home's real reading timeline remain to do; the unused legacy insight/mystery components are not part of active Android Home.

Replaced Home's Journal placeholder with the actual dated reading timeline and native reader. Records use Android's shared merge policy, protected per-account local storage and exact Home words. Added the general read-only `/horoscope/published` route and updated both clients so missed-day retrieval never generates a missing reading; the backend change has not been deployed. [Timeline continuation](docs/qa/ios-reading-timeline-2026-10-24.md) records tests and manual checks. Offer rotation/invites remain unfinished; emulator work remains cancelled.

## Code continuation — 25 October 2026

Added native friend/partner/story invites, registered codes, sign-in/deep-link capture, server-confirmed redemption and per-account retries, card/code sharing, optional App Store and existing Android install links, plus Home's shared offer rotation/fatigue rules. Added backend recovery for interrupted referral grants and qualified answer replays/palm readings; these server changes are not deployed. [Invite and offer verification](docs/qa/ios-invites-and-offers-2026-10-25.md) records 61 shared tests, native/backend checks, builds and manual limits. High-point share prompts and the remaining sharing surfaces are still to do; emulator work remains cancelled.

Added Android's 14 curated portraits with shared catalog/selection rules, a native adaptive picker, stable device-local selections on Profile/Today and a Pro membership entry. Fixed deletion's original-account cleanup and Apple revocation ordering, with an explicit backend Auth-deletion receipt so iOS skips a duplicate identity delete; this response change is not deployed. [Profile continuation](docs/qa/ios-profile-2026-10-25.md) records automated checks and manual acceptance. Chart print/story surfaces and admin-only tools remain unfinished. Emulator work remains cancelled.

Added the birth-chart introduction, native planet/house readers, close-angle article introductions, full free chart story, chapter navigation/progress and links to the existing natal report/PDF flow. Shared rules now keep houses/rising out of incomplete-input charts and omit an unconfirmed Moon; the fallback basis is labelled. Synced the current extended planet/house articles and surfaced source links/reflection prompts. [Chart reader continuation](docs/qa/ios-chart-explorer-2026-10-25.md) records parity, lifecycle and manual acceptance checks. Print/share studios, wallpaper/review policy and remaining platform/release work are unfinished. Emulator work remains cancelled.

Added the native chart print studio, paid natal-card export and free Big Three wallpaper. Poster PDFs have the selected true-size vector cover plus the complete A4 natal reading; cards support day/night, Story/Post and an optional name. Added explicit Quick Look, Files, share and add-only Photos handoffs, per-account/revocation checks, separate natal ownership (Pro alone is insufficient), legacy birth-clock parity and matching poster/report reference facts. [Chart studio verification](docs/qa/ios-chart-studio-2026-10-25.md) records 74 shared tests, native PDF/lifecycle checks, rendered mock proofs and the passing generic iOS build. High-point sharing/review policy, other sharing surfaces and remaining platform/release work remain unfinished. Acceptance boxes stay open for manual UI/store checks; emulator work remains cancelled.

Added real completed-reading counts/acknowledgements, the second-reading invite with Home's shared fatigue limits, and quiet native StoreKit review opportunities for Big Three completion, saved tasks and server-confirmed streak rewards. Profile's explicit Rate action uses a configured real App Store review link. Fixed Mark done to write the actual journal receipt, reject old-day/account actions and remain retryable on failure. Ask/Today text sharing records fatigue only when its composer appears. [Engagement verification](docs/qa/ios-engagement-2026-10-25.md) records 77 shared tests, native model/receipt checks and build/manual limits. Streak/reading/compatibility/Tarot/journal image-card studios, the separate personalized practice and remaining data/platform/release work are unfinished. Emulator work remains cancelled.

## Code continuation — 26 October 2026

Added native image studios for streaks, Ask/Today readings, today's day card, compatibility, daily Tarot and journal excerpts. Shared content/privacy rules reuse Android's actual text/excerpt algorithms and existing Tarot/compatibility engines; the native renderer uses the approved fonts, engravings, real sky and logo. Studios support Story/Post, day/night, optional names, edited words/captions, and explicit PNG sharing, Files and Photos. [Share card verification](docs/qa/ios-share-cards-2026-10-26.md) records 81 shared tests, 36 rendered cases, lifecycle/crop/privacy checks, selected proofs, chart regression and generic iOS builds. Personalized practice, remaining data/platform/release work and manual acceptance remain. Emulator work remains cancelled.

Added Android's separate personalized daily practice below the reading's task: complete authored/weighted pools, deterministic per-account/date selection, fourteen-date repeat rest and stable local history. Reading/practice completions have independent journal receipts, retry on save failure and retain review limits. [Daily practice verification](docs/qa/ios-daily-practice-2026-10-26.md) records 84 shared tests, 2,160 source-parity cases, native persistence/account checks and manual limits. Tarot history, caching and remaining platform/release work are still unfinished. Emulator work remains cancelled.

Corrected Tarot's daily-card storage and account/day lifecycle, frozen spread questions, Pro/revocation gating and UID cleanup. Closed the shared cached-Pro account-switch window and pinned account-state/purchase-sync requests to the original UID. [Tarot session verification](docs/qa/ios-tarot-session-2026-10-26.md) records 86 shared tests, compiled Android shuffle/restore checks, native account/session tests, regression checks and the generic iOS build. The current Android Tarot source has no separate history reader; that older checklist item remains open for final scope/acceptance audit. Chart caching and the remaining platform/release work remain unfinished. Emulator work remains cancelled.

Added an account-specific memory/disk cache for the free natal explorer and chart summaries. Identity covers the full native calculation/story input and a bundled shared-engine/content revision; background workers share concurrent requests, reject incompatible/placeholder snapshots and cannot publish across profile/account cleanup. Home waits for a selected Rising chart before loading that reading. Paid report/poster calculation bases and access checks stay separate. [Chart cache verification](docs/qa/ios-chart-cache-2026-10-26.md) records 89 shared tests, native storage/invalidation/race checks, chart/PDF regressions and the generic iOS build. Remaining platform/release work and manual acceptance are unfinished. Emulator work remains cancelled.

Added core Analytics/Crashlytics wiring, typed fields, account-specific bounded Control Center event queues, Profile usage/diagnostic controls and an opt-in archive symbol phase. Startup/authentication, the saved birth profile, Ask, Today, chart/compatibility/Tarot, journal saves, paywall visits and core checkout/restore/backend outcomes now report their real categorical outcomes. Debug defaults off, paid retries and account cleanup retain their existing safeguards, and no private text/receipts/URLs are forwarded by the custom adapters. [Reporting continuation](docs/qa/ios-telemetry-2026-10-26.md) records native lifecycle/queue/privacy tests, all 55 accepted backend fixtures, regression/catalogue checks and the real-SDK generic iOS build. Remaining event coverage, console/device/symbol acceptance, privacy/release audit and broader platform work are unfinished. No reports or symbols were uploaded; emulator work remains cancelled. The unchanged broad acceptance checklist is 46/78 verified items (59%), not an estimate of code written.

## Code continuation — 27 October 2026

Added explicit Moon/event Live Activity controls, Lock Screen and Dynamic Island views, a Profile management page, local state/authorization observation and foreground refresh. Countdown data preserves the shared engine's UTC instants and rounded-minute Moon horizon precision; meteor peak nights retain date-only wording. Stale snapshots show their update time and refresh cue. Account/context/cancellation guards prevent old work or cleanup from affecting another session; activity links navigate without submitting Ask. [Live Activity verification](docs/qa/ios-live-activities-2026-10-27.md) records 96 shared tests, all 82 catalogue events, 112 native payload/lifecycle fixtures, link/chart/reporting regressions, host layout proofs and the app/widget build. Updated the old question tests to the current authored four free topics and six editions per topic, preserving seven-language Android parity and discovery deduplication. Device acceptance, remote activity delivery and the other platform/release work remain unfinished. Emulator work remains cancelled; no real activity or reports were started/uploaded.

## Code continuation — 28 October 2026

Matched Android where it was ahead: the onboarding depth transition, the chart reveal film and
Big Three, the astronomical birth-time dial, Tarot's landing and reading screen, Orba (night sky
video, breathing disc, one-line field), Journal's daily page and the Pro paywall (with Restore,
Terms and Privacy kept for App Review). Added the Vedic kundali beside the Western wheel and long
reads behind each compatibility number plus the free story of the two of you.

Fixed: pages pushed from a tab hid their bottom bar and last rows under the floating dock (the
dock's space now reaches each tab's navigation controller); the voice sheet in Ask closed itself
before it could listen (stale owner); onboarding questions now scroll instead of truncating;
the Birth chart bar can be closed. Removed instruction and disclaimer copy across the app.
Store art (10 App Store, 8 Play frames), the App Store preview and the YouTube film are in
`~/Downloads/Orbitara Store Assets`; generators live in `StoreArt/`.

## Native iOS continuation — 29 October 2026

Updated Ask to the current shared language editions: five daily opening questions, correct
Self/Work/Social display labels, a clear question-library link and native larger-text stacking.
Added an upright serif token for names/headings while retaining readable italic accents.
Today now has an explicit disclosure button instead of a tappable reading container; its
columns adapt to larger text, score values are individually accessible, and loading/press
animations honor Reduce Motion. [Native polish verification](docs/qa/ios-native-polish-2026-10-29.md)
records build/host evidence and remaining manual checks. Native iOS behavior takes precedence
over copying Android layouts. No recurring checks remain; emulator work remains cancelled.

Extended that pass to Explore, Profile and Pro: larger text gets stacked sky/placement rows,
list-like tool links, wider zodiac cards, wrapping profile names and a scrolling checkout area
with readable prices and full legal/Restore targets. Regular-size branded layouts remain.
Wellness/plan-selection motion responds to Reduce Motion while open. Verification and remaining
manual checks are in the same native polish report; no new acceptance boxes are ticked.

The owner has chosen Pro subscription plans without trials. Removed trial promises, trial-duration copy,
introductory-offer eligibility lookups and the associated temporary feature/tests. The iOS
paywall shows the regular live plan price, billing period and renewal terms. Any introductory
trial already configured in App Store Connect must also be removed there by the owner; client
copy cannot change the offer Apple's purchase sheet applies. No store configuration was changed.

## Native iOS continuation — 30 October 2026

Explore's missing birth-detail prompts now open Edit profile. The editor freezes its starting
account/profile and merges permitted changes into current data, rejecting conflicts and
preserving newer portraits/preferences. Profile/journal backup tasks retain their originating
account; the SDK adapter checks that identity before upload and before the following mirror
write. The compact dock gains an icon-only narrow-width fallback and native large-content
previews. [Profile/navigation verification](docs/qa/ios-profile-editing-2026-10-30.md) records
real-store host tests, SDK build evidence and remaining device/cloud acceptance. No emulator,
schedule, trial feature or production operation is introduced.

Added typed notification destinations (including all current backend template aliases),
Journal routing for the night reminder, draft-only question handoffs, stale-navigation cleanup
and account/permission-aware token registration. Added Apple alert payloads to the backend
campaign/referral source while retaining Android's data-message pipeline; these backend changes
are not deployed. [Push verification](docs/qa/ios-push-2026-10-30.md) records native/fake backend
checks and SDK builds. The following continuation adds logout token revocation; remaining
notification analytics, credentials/deployment and live device acceptance remain unfinished.

Added logout/account-transfer push revocation, startup owner-stamp checks and a persistent
cleanup barrier before the next account registers. Pending local reminder updates now retain
account/plan ownership and cannot erase a newer plan. Conditional server-token cleanup preserves
another device's replacement field and remains best effort when Auth/network access changes.
[Revocation verification](docs/qa/ios-push-revocation-2026-10-30.md) records injected lifecycle and
real-scheduler checks plus SDK builds. Backend delivery source remains undeployed; live APNs,
cloud/OS timing and release acceptance are still open. No emulator or automation was used.

Normal logout now waits for successful Firebase credential removal before clearing local data.
Profile reports a failed logout with a native alert and keeps the existing session usable;
changed-account requests cannot clear the new account. Permanent-deletion cleanup remains
separate. [Logout verification](docs/qa/ios-sign-out-2026-10-30.md) records the injected failure
checks, build status and remaining device acceptance. Ordinary logout may leave a stale server
token for backend pruning because its credentials are removed before local push cleanup.

Added optional notification reporting for native foreground receipts, default taps and explicit
morning/night switch changes, aligned with Android's event names. Notification content is
discarded; fixed categories and validated current Control Center campaign IDs pass through the
existing protected per-account reporting queue. Duplicate callbacks are bounded in memory.
[Reporting verification](docs/qa/ios-notification-reporting-2026-10-30.md) records host/privacy and
backend-parser checks, build status and remaining device acceptance. OS background delivery is
not inferred from scheduling. No emulator, analytics send, trial or automation was used.

Improved Auth/Journal accessibility in code: growing action labels, larger touch targets,
explicit field/heading semantics, error focus requests and Reduce Motion support. Journal uses
a native navigation toolbar and scrolling editor, with changed-writing discard confirmation
and an opening-account save guard. [Auth/Journal review](docs/qa/ios-auth-journal-accessibility-2026-10-30.md)
records the source findings, build status and device checks still required. The current Android
Journal's draft/resume and dedicated reader flows are tracked separately; these layout changes
do not implement them. No emulator, trial or automation was introduced.

## Journal continuation — 31 October 2026

Added new/edit draft recovery, local autosave/Done, atomic finished-save plus draft removal,
explicit discard and a native paged entry reader. Journals now use protected account-bound local
envelopes with legacy-array migration; finished-entry cloud JSON remains compatible. Logout
detaches rather than destroying that account's writing, and permanent deletion erases only the
requested account. Stale/conflicting drafts cannot overwrite a newer page; explicit save-copy
recovery keeps both. [Journal verification](docs/qa/ios-journal-drafts-reader-2026-10-31.md) records
real-file failure/migration/account checks, SDK builds and remaining manual device acceptance.
Current Android's newer per-entry cloud outbox remains separate work. No emulator, real journal,
cloud operation, trial or automation was used.

Added the versioned per-entry Journal outbox, immutable chunk/revision publication, paged
integrity-checked recovery, nanosecond checkpoints, migration and account/session cancellation.
Foreground/save/manual reconciliation uses the same Firestore protocol as Android; drafts stay
local, and a remotely removed original leaves a recoverable unfinished edit. Journal now shows
cloud status/retry, and deletion pauses reconciliation before cloud erasure. During the shared
audit, brought over Android's newer topic-specific Home questions, Sky articles and one-day
review eligibility. [Cloud/content verification](docs/qa/ios-journal-cloud-2026-10-31.md) records
98 passing shared tests, native real-store/fake-transport and backend protocol checks, rebuilt
framework/SDK builds and live acceptance still required. No emulator, production write, trial,
domain operation or recurring automation was used; these are code changes awaiting device checks.

Added native local Developer tools with verified/hash-configured Release access, bounded
account-scoped presentation previews, paywall/studio shortcuts, sample PDF checks and explicit
cache actions. Real balances, receipts and export licensing stay canonical; checkout is paused
during preview. Pro purchase/restore success now opens a native welcome screen, guarded against
account changes. Server grants and counts also hide immediately when their owner changes.
[Developer tools verification](docs/qa/ios-admin-tools-2026-10-31.md) records passing policy,
preview/account-isolation tests and the generic SDK build. Manual UI/store/Release acceptance
is still required; no acceptance checkbox was ticked from compilation alone.

Brought Today and its exported daily card up to Android's current focus, short-reading,
placement-note and Wear/Carry/Try/Not today presentation. Weekday traditions and pick rules
live in the shared core with parity checks against Android's actual functions. Native rows
stack for accessibility text and use scrolling explanation sheets; practice actions and
scores remain under More for today. [Today verification](docs/qa/ios-today-reading-2026-10-31.md)
records shared/native fixture and renderer evidence plus the remaining manual UI acceptance.
The remembered Sun/Moon/Rising selector remains separate work.

## Remembered reading choice — 1 November 2026

Added the saved Sun/Moon/Rising choice, native segmented/menu picker, missing-placement
fallback and selected-sign widget/preload/morning-reminder integration. Shared/native
preference and injected reminder checks pass. The native library also discovers new shared
categories and uses the shared catalogue's multiword, alias and article-text search.
[Reading-choice verification](docs/qa/ios-reading-choice-2026-11-01.md) records evidence and
manual checks. The expanded articles/practices are integrated, 104 shared tests pass and the
matching framework has rebuilt. Generic app/widget SDK builds pass for that verified bundled
revision. Android's later article corrections/published-library changes arrived during further
builds; the source guard rejected those outputs. Their integration remains active work, with
the previous verified framework retained. No concurrent content work was removed and no
acceptance checkbox was ticked.

Added native library shelves, subject/category filters, bookmarks, explicit read/unread,
last-opened navigation and all seven shared reading paths with completion counts. Explore now
uses the shared daily discovery rules and account-local progress instead of its earlier fixed
weekday/sign/house rotation. Added protected per-owner progress files and last-good published
article caching through the existing public feed; foreground/manual refresh is bounded and
does not create an Auth session. [Library verification](docs/qa/ios-library-2026-11-01.md) records
native file/failure/race and intercepted-transport checks, 113 passing shared tests, the rebuilt
framework and passing generic app/widget SDK build. Manual UI/live-feed/device acceptance
remains. No emulator or recurring automation was introduced.

## Profile ownership continuation — 6 November 2026

Bound the local profile and onboarding drafts to their account, added session receipts that
reject stale saves/restores across A/B/A switches, and moved coalesced cloud recovery/retry to
the root. Verified new signup may retain a guest journey; private account switches start a new
one. Host profile/edit/portrait and account sign-out/deletion checks pass with isolated fixtures.
[Profile ownership verification](docs/qa/ios-profile-ownership-2026-11-06.md) records evidence,
the legacy migration limitation and remaining manual provider/device checks. No acceptance
checkbox is ticked by this continuation alone.

Aligned Today with the newer Android single-action rule, added native selected-sign explanation
and full-guide navigation, exact birthday-aware question age and current Pro suggestions, and
bounded the reading width on iPad. Updated the shared/native offer counter to Android's daily
limit and three-day sales rest, preserving old visit/invitation history. The current shared JVM
suite passes 123 tests; native choice/guide, invitation migration and practice checks pass.
The device/simulator framework rebuilt with matching sources, and the generic app/widget SDK
build passes for that revision.
[Today alignment verification](docs/qa/ios-today-alignment-2026-11-06.md) records the original
offer-parity failure, fixes, evidence and remaining manual acceptance. No checklist box is
ticked from this pass alone.

Fixed the account boundary of Your person before continuing Ask's specific-person flow. The
person and change counters now share an owned record, old-session and stale-editor results are
rejected, and pending offline drafts upload only after this account's server confirms absence.
Guest handoff is tied to verified new signup; unclaimed private-session legacy data stays hidden.
[Your person verification](docs/qa/ios-your-person-2026-11-06.md) records the reproduced gap,
passing isolated store checks, migration limits and remaining Ask/device acceptance work.
The final store checks and generic app/widget SDK build pass for this continuation.

Connected Ask's specific-person continuation across native submission paths: general love
questions proceed, existing saved people are loaded first, confirmed absence opens the editor,
failed lookup offers retry, and saving resumes a held question once. Canceling preserves the
draft. Added session proofs for held/paid requests and voice/library/editor handoffs, a single
native input-sheet presentation, and single-question Deep reading. Native model/voice checks,
124 shared JVM tests and the generic app/widget SDK build pass. [Ask continuation verification](docs/qa/ios-ask-person-flow-2026-11-06.md)
records evidence and remaining native lifecycle, live identity/token and manual acceptance
work. No acceptance box is ticked by compilation or host fixtures.

Bound authenticated backend calls to coherent SDK/app identity, role and session proofs through
token/App Check lookup, send and 401 retry. Coalesced guest creation and serialized credential
mutations; public config no longer creates an Auth user while existing users retain targeted
flags. Added explicit streak send owners, invalid-body validation and typed deletion-response
handling after SDK sign-out. Token, sender/deletion, config and streak host checks pass.
[Backend session verification](docs/qa/ios-backend-session-2026-11-06.md) records the reproduced
SDK/publication gap, evidence and remaining live-SDK/cached-credential acceptance work.
Fixed Firebase-before-profile startup ordering and rejected stale queued Auth callbacks. The
final generic app/widget SDK build passes; cold-launch/provider acceptance remains manual.

Added durable cached-credential erasure barriers before deletion starts, enforced at Auth
publication and backend authorization. Confirmed deletion cannot reopen from a leftover SDK
credential; pending deletion requires fresh login after restart. Added native recovery and
protected the signed-out cleanup window from starting a new guest draft. Keychain adapter and
guard checks use injected storage only; profile, deletion/sender and token checks pass.
The generic app/widget SDK build passes with the recovery screen included.
[Cached sign-in verification](docs/qa/ios-credential-restoration-2026-11-06.md) records storage
lifetime, failure policy and remaining live-SDK/writer-sequencing acceptance. No acceptance
checkbox is ticked by this continuation alone.

## Typography and Explore continuation — 7 November 2026

Aligned with Android's real Cormorant italic, including the Medium reading-accent token,
while retaining upright headings and native Dynamic Type behavior. Added Explore's direct
Library tile, grouped Numerology under Your chart and matched the distinct feature engravings.
The production font-attribute checks pass for registration, weights and drawn italic outlines;
light/dark rendering was inspected. [Typography and Explore verification](docs/qa/ios-typeface-explore-2026-11-07.md)
records the Android reference, font license/proof and remaining manual native acceptance.
The generic app/widget build passes, with the new font and
its registration verified in the built app. No emulator was launched.

Added the free chart reading and full-chart studio actions directly beneath the wheel in
Profile and Birth chart, matching Android's current inline placement with native List rows
and large reader sheets. Removed the old fixed action area and its hide control. Existing
chart content/model checks pass; [inline chart verification](docs/qa/ios-inline-chart-actions-2026-11-07.md)
records the routes, accessibility behavior and remaining manual presentation checks.
The generic app/widget SDK build passes with both inline action hosts included.

Added protected question-pack recovery before checkout, retained pending/ambiguous attempts
across restart, and required a new verified pack transaction plus the expected server balance
before releasing new recovery holds. Migrated old completed receipts, preserved unreadable
metadata, and added native checking/support states with accurate conversion/error copy.
Production coordinator and atomic-file checks pass with fake store/history/balance inputs.
[Question checkout verification](docs/qa/ios-question-checkout-2026-11-07.md) records evidence
and the remaining store-test and server transaction-attribution limits.
The generic app/widget SDK build passes. The final fixture checks also reject an old balance
response after a newer question checkout has started.

Added the native question-wallet breakdown from Profile and Ask, with separate server-owned
Pro/day and bought/earned counts. Pack rows now select an option; an explicit buy button names
its quantity and store price. Pro readers can add packs after their daily allowance, matching
Android and the shared backend. Centralized the 10-question Pro claim and removed remaining
stale 15-question copy. Account parsing/isolation, administrator-preview and checkout checks
pass. [Question wallet verification](docs/qa/ios-question-wallet-2026-11-07.md) records source
alignment, evidence and remaining manual/store-test acceptance.
The generic app/widget SDK build passes with the wallet and Pro pack flow included.

Added first-party required-reason API manifests for the app and widget, verified Release
launch switches with a debug positive control, and added a shared-core configuration/revision/
binary guard to both targets. The optimized Kotlin device/simulator core and final Release
app/widget builds pass. Both guards run with exact declared inputs and Xcode script
restrictions enabled. All 38 packaged manifests pass local structure checks; the processed
core matches its recorded optimized binary. [Release foundation verification](docs/qa/ios-release-foundation-2026-11-07.md)
records the corrected input-access failure and final evidence. Full privacy collection/label
and distribution/device acceptance remain open.

Added source-backed collection declarations for account/profile details, user content, palm
photos/crease annotations, purchases, identifiers and reporting. The widget explicitly declares
no off-device collection; its App Group snapshot and sky calculations stay local. Usage and
diagnostics settings now distinguish reporting controls from reading/account data. Existing
reporting tests passed, including 72 fixtures through the actual local backend parser. The
Release build passes; both built declarations match source and all 38 bundled manifests pass
the tightened local structure checks.
[Data collection review](docs/qa/ios-data-collection-2026-11-08.md) records the data paths, provider
retention uncertainties and remaining production/archive/privacy-label acceptance. No public
policy, provider configuration or App Store declaration was changed; emulator work stays cancelled.

Aligned full-page navigation with Android's `0cbf893`: Explore, Journal and Profile report
explicit pushed/presented state, and the selected tab alone controls the custom bottom bar.
Profile now uses typed native navigation routes, including invite links, with per-account
cleanup; keyboard dismissal and Reduce Motion preserve the same visibility rules. Native
link/router checks and the Release SDK build pass. [Full-page navigation review](docs/qa/ios-full-page-navigation-2026-11-08.md)
records the implementation and remaining visual/back-gesture acceptance. Android's newer
`48f7220` contextual daily notifications and newest question-pack presentation remain separate
parity work. Emulator testing stays cancelled.

Updated Questions with serif pack rows, hairlines, a gold selection rule and a pinned native
purchase area. Kept explicit balance/Pro allowance details and the existing durable checkout
recovery. Per-question prices use the store's decimal amount and a copy of its currency
formatter; any lowest-price label requires comparable available prices and a unique winner.
Regional formatting, exact-decimal comparison, durable checkout and current Android/backend
catalogue checks pass. [Question-store design review](docs/qa/ios-question-store-design-2026-11-08.md)
records the component states, passing final Release SDK build and remaining manual UI/store acceptance. There is no trial or
new purchase/configuration action in this pass; emulator work stays cancelled.

Started the contextual DailyLoop port with a content-free native planning policy: source-matched
frequency/inactivity budgets, personal-reason weights, engagement sampling, repetition rest and
preferred/learned daily timing. It matches 1,600 fixtures generated by compiling the current
Android planning/sampling functions with fake platform/content inputs, including an optimized
Swift run. The new policy also compiles under default MainActor isolation and in the Release
SDK build. [DailyLoop policy verification](docs/qa/ios-daily-loop-policy-2026-11-08.md) records the
initial random-number mismatch and correction, evidence and the full remaining port scope.
The policy is not connected to delivery yet: owned facts/copy, preference migration, delivery
and cross-source budgets still need implementation. Existing reminder choices are unchanged;
no notification or recurring automation was started, and the broad checklist item stays open.

Added the contextual notification content layer for all sixteen Android beats, including
source-matched copy/prefill rules, hook shuffling, Big Three moment selection and typed draft-only
destinations. Discreet/minimal candidates remove supplied private text and Ask drafts; full
previews use bounded character-safe display text. All 4,096 source-derived content cases pass
(12,799 lines), with destination, privacy and external-copy checks; the planning regression and
Release SDK build also pass. [DailyLoop content verification](docs/qa/ios-daily-loop-content-2026-11-08.md)
records the fake shared-data boundaries and remaining real facts, preferences, routing and
delivery work. These layers are not wired into notifications yet; existing reminder choices
stay in effect and the broad checklist entry stays open. No emulator or notification was started.

Added owned, dated contextual notification snapshots and their real native/shared source bridge:
selected reading/cache, confirmed chart stories, actual library/events/sky and local person,
streak and journal-date context. Snapshots reject changed accounts/sessions/profiles/bases/config/
time zones and expire on capture-day/clock changes. Wrong-date/sign/general cached readings and
future-day practice reuse are rejected; incoming Moon signs are resolved for ingress wording.
Injected race/cache/DST/lifetime checks and the final Release build pass against the real SDK/core.
[Owned facts verification](docs/qa/ios-daily-loop-facts-2026-11-08.md) records data boundaries and
remaining signal storage, preferences, routing and delivery work. The new layers are not wired
into the old scheduler yet; no notification or emulator was started and no acceptance box closes.

Added [owned notification history](docs/qa/ios-daily-loop-signals-2026-11-09.md): bounded habit,
question and receipt records with account/consent checks, private file protection, expiry and
restart deduplication. Storage tests and the Release SDK build pass. The preference adapter still
needs a durable cleanup marker before it can safely enable live recording. Existing reminders are
unchanged and the contextual notification acceptance item remains open.

Added the [contextual preference and reset policy](docs/qa/ios-daily-loop-settings-2026-11-09.md).
Existing accounts stay on their original reminder switches until explicit opt-in. Quiet hours,
categories, preview, timing and frequency are represented in the native model. Failed history
erasure blocks recording across restarts, and Ask can be disabled independently. The strict
settings and signals checks and the Release SDK build pass. The live settings page, app events, routing and delivery still
need to use the new policy; no acceptance box closes from these checks.

The iOS Notifications page now exposes fixed reminders, personalized notifications and Off.
The app uses one scheduler for both daily modes. Existing accounts retain their fixed reminder
switches. Personalized planning uses owned facts and observed local deliveries, and foreground
activation refreshes the queue. Contextual taps check the account, preference revision and day
before opening the intended page or filling an Ask draft. Sign-out clears history, and account
deletion also clears preferences. The host checks cover mode changes, late callbacks, history
expiry and routing with fake delivery. The Release build passes.

The personalized scheduler now reserves each local slot in a protected device file before
adding the request. The file contains hashed identifiers and times. A dismissed notification
continues to count after a relaunch. A cancelled future slot is released after a later pending
list confirms its absence, with a two-minute margin before the trigger. The scheduler also
counts observed campaign pushes and rechecks the budget before each add. Host checks cover
restart, cancellation races, an observed push during planning and unreadable storage.

An APNs alert can arrive while the app is suspended. The combined cap for unseen campaigns
and local deliveries requires server coordination. DailyLoop acceptance still includes manual
device verification for delivery timing and presentation.

Custom buttons, rows and tabs now share press feedback and the Android motion timing scale.
Today, Ask, Journal, Explore, checkout and onboarding use the shared timings for the
interactions updated in this pass. Reduce Motion suppresses the affected scaling, slides and
staggered reveals. The tab selection haptic stays separate from press feedback. The Release
build and the app link and Tarot host checks pass. Manual verification still covers touch and haptic feel, VoiceOver
actions, the initial Moon link scroll and transitions with Reduce Motion enabled.

Today now presents the active Android Your Person behavior in a native card. A signed-in
reader with an empty local record checks for existing details before the add editor opens.
Tapping a saved person prepares a Love draft for review, and account changes clear pending
drafts. The Today streak mark also shows an available restoration and opens the existing
roadmap. Tonight's Moon and Last 7 nights use the same 9 p.m. local sample, and the history
sheet opens with its rows already prepared. The Release build passes. Host checks cover the draft and account gates,
and seven local evenings across daylight saving transitions. The announcement card remains
the active counterpart to Android's Control Center announcement. Android's insight and
mystery blessing cards are dormant. Device acceptance remains open.

Today and both birth chart views now open a native calculation method sheet. The chart
snapshot carries its real source and original calculation time through the cache. The sheet
labels the Western tropical and Vedic Lahiri frames separately, explains how the daily sign
reading differs from a birth chart, and links to JPL's approximate orbital data. The Vedic
view requires a valid birth place, time and time zone. Older snapshots without source
metadata still decode. The optimized framework and iOS Release build pass. Shared and host
checks cover chart positions, provenance, cache round-trips and the report boundary. Sheet
presentation and VoiceOver remain for device review.

Onboarding's Pro offer now uses the chart the reader just built and offers an explicit free
continuation. Verified Pro members can continue without checkout. The purchase and restore
requests stay bound to the profile session that opened the offer. A step visit owns its
callbacks, so duplicate taps and late results cannot skip ahead. The notification step has
separate permission and continue actions. Completing a new profile opens Ask, while recovering
an existing profile follows the normal entry path. Saved draft step numbers remain compatible.
The Release build passes. Host checks cover draft resume and ownership, step routing,
account recovery and checkout regressions. Device checks remain for StoreKit, the iOS
permission prompt and navigation.

Explore now has a separate info button for each of its eleven tools. The native guide
sheet describes what the reader can do in the current iPhone app and links to the same
destination as the tile. For Intimacy, the guide shows the Pro options or opens an
editable Love draft. The guide action waits for dismissal and rechecks the account
session and feature availability. Paused Orba and Sound links show a brief message
instead of opening a session. Paid Your 2027 reports retain access when new reports
are paused. Retrograde event pages already use the shared guide.

Manual acceptance still covers opening and closing a guide at each text size, VoiceOver
focus and button order, the dismissal-to-destination transition, and changing a feature
flag or account with a guide open. The Release SDK build and the link, router and
remote-config host checks pass.

Numerology now shows Life Path, Soul Urge and Destiny alongside the existing personal
year and day. Both apps compile the same calculations and original reading text.
The calculations keep master numbers and omit results that lack a valid birth date
or eligible name letters. Free readers see the opening and lore for each available
number. Pro readers also get the turning points, practices and the combined reading
when all three numbers are available. The iPhone uses a native list and disclosure
rows, and opens individual, combined and personal-year questions as editable drafts
in Ask’s Growth tab. Manual checks cover the largest text sizes, VoiceOver, account
changes, draft handoff and the free-to-Pro transition. All 127 shared JVM checks,
the Android compile and editorial checks, and the iOS Release SDK build pass.

Explore, the Home compatibility offer and match links now open a one-off check.
The form requires a name and explicit birth date confirmation. The result uses the
shared Sun-sign reading, story, facets and share card. Its full-report preview uses
the same name and civil birth date, with the existing allowance confirmation and
report library. The match does not change the saved person. Profile’s Your person
and contextual match links with a saved person retain the saved-person reading.
The entry and report handoff clear when the profile session changes.

Manual acceptance covers the date picker, large text, VoiceOver, back navigation,
checking a second match, and opening an existing or paid full report. The Release
SDK build and router, config, saved-person, report and share-card checks pass.
A host check also verified the confirmed leap date stays fixed across time zones,
with invalid dates and blank names rejected.

Streaks use Gregorian civil days in the phone’s current time zone for check-ins,
vacation holds, recovery offers and the month grid. The local streak records its
owner and clears its counters on account changes. An existing ownerless record is
adopted by the current profile on first load. Milestone claims stay retryable until
the server confirms the grant. Both roadmaps include the server’s 365-day reward.

Streak restoration confirms the original account, date and run. iOS rechecks the
offer immediately before sending, and applies only a matching receipt. A receipt
that returns after midnight is applied before the next day is counted. The backend
change rejects expired offers before charging and is awaiting deployment.
Manual acceptance covers the date grid, the confirmation sheet and the server-backed
claim and restore flows. The iOS Release build, Android compile, streak and sender
checks, and all 51 backend app tests pass.

For interrupted streak restores, the server now records the original run in the
same transaction as the charge, or records a zero-charge Pro receipt. The iPhone
saves the confirmed request in a protected account file before sending. It can
check the original day after relaunch or midnight without spending questions.
Receipts apply once, extend the run if it is still continuous, and preserve newer
breaks. Today and Days in tune surface the outstanding check. The new lookup
requires the backend release. Older charges whose ledger entries lack the run
length remain for support to review. The Release SDK build, host restart and account
checks, and all 455 backend tests pass. Manual acceptance covers interruption,
relaunch, the pending row, and a restore against the deployed service.

Journal now offers Spotlight and All entries. Spotlight snaps between saved pages,
with explicit previous and next buttons and a single-card layout at large text
sizes. The reader keeps its selected page through sync, and moves to a neighboring
page when that entry is removed. Saved Ask readings have a label in both views and
the reader. Read, edit and delete actions retain their opening profile session.

Talk it through opens an editable draft in Ask’s Growth tab. Long excerpts fit the
free-plan word limit and the server’s text limit while keeping complete characters
and paragraph breaks. Manual checks cover the carousel, large text, VoiceOver,
opening and sharing a preview, and reviewing the draft before sending. The iOS
Release build and the Journal storage and sync, Ask, router, and account ownership
checks pass.

Ask now separates preparing a request from waiting for its reply. The progress row
uses the chart and depth frozen into that request and changes to a slower-reply
message after twelve seconds. It clears when the reply is available, before local
history work completes. Retry retains the original request body and identity, and
the error copy reflects whether a reply is available.

The question library has a quiet animated sky in its header, a static version with
Reduce Motion, and search that matches separate words across question text. Search
keeps up to forty matching questions and shows an empty state. Manual checks cover
the progress row, large text, VoiceOver, Reduce Motion, and searching the library.
The iOS Release build and Ask model, answer, link and router checks pass.

Ask now records a distinct released outcome in the same server transaction that
returns a wallet question or a Pro allowance unit. Both apps preserve the original
request ID while its outcome is uncertain. After the server confirms release for
that ID, a reader can retry with a fresh ID and the original question and context.
The Android retry uses the existing chat message and checks the original account
before sending. Replies already written still replay from the original receipt.
The new release outcome needs backend deployment. The iOS Release build, Ask and
account checks, Android compile and notice tests, and all 460 backend tests pass.
Manual acceptance covers the original-reply and new-attempt flows against the
deployed service.

iPhone Ask keeps one protected recovery record per account, outside device backups.
It saves the original question, context and request ID before sending. After
reopening the app, the reader chooses when to continue or remove that recovery.
A server-confirmed release survives restart. The most recent completed reply
reopens with the same Journal save identity and omits the request's chart context.
Starting the next question replaces that saved reply. Sign-out and account
deletion remove the corresponding local copy. Android’s retry remains in memory.
The iOS Release build and Ask, routing and account checks pass. Manual acceptance
covers force-quitting before and after a reply, unlocking the device, and reopening
an outstanding request on the signed-in account.

Today and Ask keep Android's three daily prompts. Today uses the same local
Gregorian date for the reading, question selection and birthday-based age.
Ask's openers and its question library use the same day and language. Both tabs
recheck the date on foreground, at a local calendar-day change and after a
significant clock change. Today keeps direct submission on the suggested
questions and opens Ask without submitting from “Or ask your own.” That action
has a full-height touch target, and VoiceOver identifies the featured question
from its button.

Manual acceptance covers leaving Today or the Ask library open across midnight,
returning after midnight, switching Ask languages, and using VoiceOver to hear
the question before submitting it.

Android and iPhone now compile the same Vimshottari calculation, anchored to the
Lahiri sidereal birth Moon. The Vedic chart shows the current main and sub-periods
and the next main period, with month and year ranges. Ask gets the current dates
and Android's ten-year and eighteen-month timing windows. Both iPhone entry
points require a chart cast from the recorded birth time. The Western chart keeps
its own reference frame.

Manual acceptance covers the Vedic tab with and without a recorded birth time,
changing the birth details, reading the rows at large text sizes and with
VoiceOver, and asking about timing with a verified chart.

iPhone Ask now uses the shared engine for Jupiter and Saturn's current sign
stays and ten years of sign changes. The context labels the dates as sidereal,
distinguishes retrograde returns, and includes whole-sign transit houses only
when the natal ascendant is known. The phone calculates these dates off the main
thread. Ask checks the profile again after preparation and saves the full request
before sending. Recovery retries reuse those original timing facts, and a draft
typed during preparation stays in the composer.

Manual acceptance covers the preparation state, changing a profile during
preparation, and live timing readings with and without a verified birth chart.

Today now uses Android's twelve authored Moon readings when the published
forecast cannot be loaded. The selected sign and the current tropical Moon
choose the house. The card labels the result as an on-device reading and shows
the placement that supports it. An unknown sign gets a daily reflection instead.
Returning to Today, bringing the app to the foreground or tapping the forecast
button checks for the published reading again. A failed refresh keeps any
published reading already available for the same sign and date.

The iPhone keeps the on-device result out of the published cache, history,
forecast sharing, widgets and notification facts. Manual acceptance covers
offline launch, restoring the connection, changing the selected sign during a
refresh and checking the fallback label and forecast action with VoiceOver.

Today now separates the selected Sun, Moon or Rising forecast from its
practical picks. Wear, Try, Not today, the daily task, mood and number come from
the Sun reading. Carry still follows the date. The share card and widget use the selected headline
and Sun picks. Notification facts use the selected headline and Sun colour and
number. iPhone leaves the Sun picks unavailable when the Sun reading is missing
and offers an explicit retry while the selected forecast remains readable.

Manual acceptance covers switching among all three signs, cold-loading with
only one sign cached, marking the Sun task done, and comparing the share card,
widget and notification copy with Today.

iPhone now checks forecast text for the same raw JSON and generation
instructions rejected by Android and the backend. The check covers the live
response, previously cached forecasts, and the read-only archive. An invalid
body is skipped, while a valid body can still be read when an optional headline
or pick is invalid. Older history files stay intact, and a skipped past date
can still load the server's existing publication.

Welcome now scrolls on compact screens and at larger text sizes. VoiceOver,
Switch Control and accessibility text sizes get a native Begin button. The
introduction advances manually with assistive controls, and its automatic
rotation pauses while the app is inactive. The sky wheel identifies itself as
the current sky on Welcome. The appearance switch has a touch target of at least 44 points
and reports its current value. Reduce Motion also stops the starfield's tilt
when the setting changes while Welcome is open.

The slide completion waits only while its view remains visible. Manual checks
cover a small iPhone in portrait and landscape, all accessibility text sizes,
VoiceOver and Switch Control activation, and changing Reduce Motion while the
page is open.

The Release build for the ARM64 iOS Simulator and the app-link and navigation
checks pass. This build also includes the recent forecast validation changes.

The calculated birth chart now supplies the reader's Sun sign across Today,
Profile, Explore, compatibility, invitations, Ask sharing and the profile
backup. The birthday table remains the fallback until a chart is available.
The app prepares the chart when its main pages open, and views observe new cache
results for the current account and birth details. Today waits for its own
chart result before choosing the forecast. Its practical picks, widgets and
notification facts use that same Sun sign.

Manual acceptance covers a birthday near a sign change, opening through a
shortcut, editing birth details and switching accounts. Compare the Sun in the
birth chart with Today, compatibility and the exported cards.

The cache observation, account/input isolation, reading-choice and notification
fact checks pass, along with the final ARM64 Simulator Release build.

Tarot now names each face-down card by position for VoiceOver. After a reveal,
the card reads as text with its name and short meaning. Larger text sizes stack
the cards vertically and show their names and meanings beneath the artwork.
The artwork keeps its proportions while the captions use the selected text
size. The question field has a spoken label, and the reading's section titles
are headings.

A failed daily draw or save now shows the error and an explicit retry on the
reading page. A reading that is no longer available offers a return to Tarot.
Manual acceptance covers revealing cards in a different order, following the
reading with VoiceOver, all large text sizes and retrying after a protected-file
failure.

The Tarot session checks and ARM64 Simulator Release build pass.

The chart's written placement readings now follow Android's access rule through
one shared policy: Sun, Moon, Mercury, Venus, the Ascendant and houses 1–4 are
free; Pro or the independent natal-chart purchase opens the rest. Every
placement remains visible. Native previews explain the reading and offer both
purchase options, including when a reader is reached through a planet/house
link. Open readers use current entitlements and close with profile/account
changes. Pro's benefit inventory also names the full chart and numerology
readings, with downloadable reports explicitly separate.

[Chart reading access verification](docs/qa/ios-chart-reading-access-2026-11-11.md)
records the shared rule, passing chart/account checks, Android compilation,
Release framework and iOS SDK build. Manual acceptance covers both purchase
options, entitlement expiry/restore, linked routes, large text and VoiceOver.
No acceptance box closes from compilation alone.

The natal wheel now exposes native accessibility actions for its drawn planets
and known houses, with spoken placement facts, selection and paid-access values.
Profile and Welcome keep static summaries and no inactive wheel tap handler.
The reveal stops when Reduce Motion is enabled or the wheel disappears.
Placement rows stack their facts at XXL text sizes and above. Invalid
Ascendant values are treated as unavailable before geometry conversions.
The wheel facts/target checks, existing chart studio/export checks and final
ARM64 Release app build pass. The same
[chart verification notes](docs/qa/ios-chart-reading-access-2026-11-11.md)
record the initial stale-object link failure, successful app recompilation and
remaining manual accessibility/layout checks.

The wheel now draws aspect facts from the shared chart engine instead of a
second Swift angle/orb table. Profile, the current Welcome sky, natal cards and
poster/PDF rendering use those same facts, including the engine's orb limits.
The written reader retains its leading six angles while the wheel keeps every
drawable aspect. [Shared-wheel verification](docs/qa/ios-shared-wheel-aspects-2026-11-12.md)
records 750 comparisons against Android's active calculation, 16 passing shared
tests, native metadata/cache/export checks and the passing ARM64 Release build.
Code, framework, notes and build/test logs are saved locally; manual screen and
device acceptance remains open.

Completed Ask answers now offer native in-app reporting with Android's four
reasons and an optional note. The report includes the selected reply and its
original question, stays bound to the original account session, and waits for
server acknowledgement before showing success. Account changes close the form;
other Ask presentations wait for it. Customer-support data is declared in the
privacy manifest. A local Firestore rule update also fences report creation
when the account document is missing or marked deleted; publishing that rule
remains an owner action.

[Answer-reporting verification](docs/qa/ios-answer-reporting-2026-11-13.md)
records passing report/Ask-model checks, the fresh ARM64 Release build, built
privacy-resource checks and the remaining manual UI/offline/rules acceptance.
All source, notes and logs are saved locally. No report or real account action
was sent during verification.

Live Activity refreshes now serialize across calculation and SDK updates, preserve
queued permission revocations, and keep ending IDs out of the followed list through
account/permission round trips. Refreshing one activity also leaves the second
follow slot available. [Lifecycle verification](docs/qa/ios-live-lifecycle-2026-11-13.md)
records the reproduced permission race, passing native checks and remaining
device acceptance, plus the passing fresh ARM64 Release build. Existing context
refreshes retain their activity ID;
remote delivery remains unfinished. All work stays local.

Orba's 60-second exercise now stores its private thought in a session bound to
the original profile lease and clears it on close or account change. The foreground
timeline continues automatically when the reader returns from the background.
Orba has no pause or resume control. [Session verification](docs/qa/ios-orba-session-2026-11-14.md)
records the passing lifecycle checks and Release app/framework builds; manual
audio, accessibility and device checks remain open.

## Design discipline pass — 13–14 November 2026

Both apps now follow one set of rules (Android commits 9b56631 to c50c3f7). On iOS these are written but **not yet seen running in the Simulator and not committed**.

- **One type scale** (12, 13, 15, 16, 18, 21, 24, 30, 40, 44): `OrbitaraScale.snap` in `Theme/Typography.swift` applies it inside `OrbitaraFont.serif`, `OrbitaraFont.sans` and `OrbitaraTextStyle.size`. The named styles carry Android's new values. `OrbitaraFont.custom` takes a size as given and is for drawn pieces only (the tarot card faces and the reveal film use it).
- **Word tabs** (`WordTabs` in `Theme/TodayDesign.swift`, Android `TodayWordTabs`): Sun, Moon and Rising on Today are three serif words over a sliding gold rule. This replaces the native segmented picker; the `.menu` picker still serves the largest text sizes.
- **Daily picks**: the value is set in the serif (`.editorialTitle`), the same family as its italic label.
- **Today ends on a colophon** (`PageEnd`): the mark, "That's your day, {first name}." and "A new reading tomorrow". Android also shows the next Moon phase in that line and ends Explore, Journal and Profile on the mark; iOS does not yet.
- **Ask** opens on "Go on, {first name}. Ask it." at title size; the time-of-day greeting is Today's alone.
- **Birth place**: the popular-city chips are gone; the search field is the one way in.
- **Copy**: the unknown-birth-time note is an invitation; no "Tap to" in retry lines.

- **Word tabs elsewhere**: the birth chart's Western / Vedic switch and the Library shelf filter use `WordTabs` too (the Library keeps the `.menu` picker at the largest text sizes).
- **Every tab ends on the mark**: Explore, Journal and Profile close with `PageEnd` (Profile adds the version).
- **Reading face**: the Big Three reveal sets its paragraphs in `.todayReading`.
- **Birth time** asks its question at the same size as the other onboarding steps.

Still Android-only: the tab-jump dissolve, the next Moon phase in Today's closing line, reading paragraphs in the reading face on Numerology and the planet sheet.

To check in the Simulator (not done; the owner tests): the 9–11pt labels that are now 12pt (tab bar, Explore captions, paywall badges, Sound), the three word tabs at large text sizes, `WordTabs` inside List rows on the chart and Library pages, and the clear `PageEnd` rows at the end of the Journal and Profile lists.

## Intimacy and the question bank — 14 November 2026

Written, **not compiled** (the owner asked for no builds) and only partly committed: `Explore/IntimacyPage.swift` and the Today question shuffle are committed; the edits in `ExploreView.swift` and `AskView.swift` sit inside other uncommitted work and are not.

- The shared core was rebuilt (`scripts/build-core.sh`) so `AskQuestionBank` carries the 28 intimacy questions, `askTabsFor(adult:)`, `isAdult(age:)` and four more questions per door.
- **Explore > Intimacy**: free readers get the paywall; Pro readers are pushed to `IntimacyPage` (five questions, a new five each visit, "All questions" for the rest). Each goes to Ask with the `Intimacy` category.
- **Ask**: an Intimacy tab from `askTabsFor(adult:)`, with five shuffled questions in the empty state.
- **Adults only**: `UserProfile.isAdult` hides the Explore tile and the Ask tab under 18.
- **Today**: the featured question is reshuffled each time the page appears and when the app returns.
- **Report**: the labelled "Report this answer" button is now a small flag icon. It stays because Google Play requires in-app flagging of generated answers.

### Later on 14 November (also uncompiled)
- Intimacy is open to every adult: free readers can read the page and the Ask tab; tapping a question shows the paywall (Explore sets `paywall = .intimacy`; Ask does the same for a tapped question, and `AskModel` still refuses a typed one with its Pro notice).
- Under 18 the Explore tile is shown and opens `IntimacyAgeGate`: blurred placeholder lines with "18+" over them. The Ask tab stays hidden under 18.

## Ask recovery across iOS and Android

Android now saves one account-owned Ask request before sending it. The card lets
the reader resume it or remove the local copy. A pending request uses its original
ID, context, language and history. A server-confirmed return permits a new ID.
Both apps reopen the latest completed reading with its original depth. Android
uses its existing encrypted preferences and excludes the file from backup and
device transfer. Sign-out and deletion clear the local record for that account.

Targeted Android compilation and nine JVM checks passed, alongside the iOS Ask
model checks and 61 backend route tests. The replay test also covers an expired
Pro subscription. Device acceptance remains open for Android storage, process
restart and the recovery card.

## Tonight’s Moon across iOS and Android

Today and the history sheet now use the Moon at 9 p.m. in the phone’s local
calendar on both platforms. Android reuses the card’s snapshot for the first
history row and has an explicit Last 7 nights action. Its card shows available
rise and set times. On iOS, the card and closing line both discard a snapshot
from the previous day or time zone. Both apps now use the same bundled IANA
reference coordinates for the phone’s geographic time zone. The card names the
reference city when it shows rise or set times. Offset-only and unknown time
zones still get phase and sign without rise or set times. The Today calculation
uses no geocoding or birth coordinates. Run `scripts/update-moon-horizons.py`
with an unpacked IANA release to update the catalogs in both worktrees together.

## Explore live sky across iOS and Android

Explore uses the same horizon catalog as Today. Both apps cast the seven
classical bodies and two lunar nodes for the current UTC minute and show the
reference city for horizon estimates. The UTC cast distinguishes repeated local
minutes during daylight-saving transitions. Offset-only time zones keep the
celestial positions without horizon claims. Android uses its existing swipeable
planet sheet and iOS uses its native navigation pages. Host checks cover travel
between time zones, the repeated hour and stale rise and set labels.

Both apps make all nine live planet and node guides free and link the seven
classical bodies to their existing Library articles. The guide identifies its
house interpretation as counted from the reader’s Sun sign. A guide question
opens Ask as an editable draft and asks before replacing an existing draft. Pro
copy identifies full birth-chart interpretations as the subscription benefit.
Device presentation and the full guide-to-Ask flow remain open for verification.

The sign and event pages use the same editable Ask handoff as the planet
guides. Both platforms count down to the catalog’s timed full moons, eclipses
and equinoxes or solstices. Coarsely sampled stations, conjunctions and
oppositions use dates or ranges, as do the authored meteor nights. Android
retains each event’s UTC moment so a time-zone change updates its local date.
The iOS retrograde guide now links to the same Library articles as Android.

## Library discovery and continuation

Continue reading now reopens the most recently opened unfinished article.
Both apps persist the open order and fall back to recorded dates for older
local histories. Android keeps saved and read markers for temporarily
unpublished articles when other markers are edited.

iOS shows Latest additions and From your chart in native list sections.
Android supports pull-to-refresh on the Library and coalesces it with an
active published-feed read. Library questions opened from Explore go to
the protected, editable Ask composer. All 225 bundled records match by ID,
title, category and reading time. Device verification of these flows remains open.

## Tarot across iOS and Android

Both platforms store the daily card by account and civil date, so travel or
a clock change cannot replace an already drawn card for that date. Android
discards the old unowned receipt when the reader first saves a scoped draw.
Its three-card page checks Pro directly and restores the original cards,
question, Moon sign and reveal state after recreation. Both apps use the
position-specific readings and freeze the Moon sign used in the synthesis.
Daily reflections and Ask drafts are available on both platforms. Android
stacks the spread at larger text sizes and announces face-down positions.
Device presentation, rotation and Pro transitions remain open for verification.

## Numerology across iOS and Android

Both platforms offer Personal Year and Personal Day alongside the three
profile numbers. The free calendar readings follow the phone’s local date
and require a valid birth date. Each number and cycle opens an editable Ask
draft. Android keeps the reading’s chapter actions next to the chapter,
collapses its optional lore, and stacks number headings at large text sizes.
The native layout and account or Pro transitions still need device verification.

## Your Person across iOS and Android

Both platforms show the saved birth details, chart placements that can be derived
from those details, the Sun-sign match, a report preview and an editable Love
question. Android verifies an empty signed-in account before opening the editor.
Both editors check the original person and account before saving.

Offline first saves stay with the same account. The local server implementation
restores one only if the account is still empty. An existing person takes precedence
without spending a free or purchased change. Older servers leave the offline draft
on the phone until the restore endpoint is available. The server change has not
been deployed. Store, navigation, transaction and HTTP route checks used fake
accounts and storage. Live account switching and device presentation remain open.

## Western and Vedic birth charts across iOS and Android

The two chart tabs each carry their own placements, houses, calculation note
and reading links. Both show Vimshottari periods on the Vedic tab when the birth
moment is known. On iOS, the kundali can open a house by tapping its shape or its
list row. Android keeps its scrolling placements and native sheets.

Android falls back to date-based positions when it cannot resolve a birth
moment. The wheel, reading details and exports omit unsupported Rising and
houses. Without a recorded birth time, the Western Moon appears only if the
birth place's known time zone establishes the sign for the whole day. Chart
questions open as editable drafts and carry the selected chart system.

Focused checks cover missing inputs, the Moon moving signs within a day,
confirmed noon birth times, wheel geometry and Ask routing. Device presentation
and live comparison of the positions from the two calculation sources remain open.

## Finding journal entries across iOS and Android

All entries searches the words and prompt on the device. Its type filter can show
written pages or saved Ask readings, and the reader pages through the results.
Spotlight remains available with explicit previous and next actions. Saved Ask
readings can be shared or used to start an editable reflection in Ask.

Android keeps journal operations tied to the session that opened the page. New
unfinished edits retain the original entry version. If sync replaces or removes
that entry, the writer can save a copy or discard the draft after confirmation.
Older editing drafts establish their baseline when reopened. On-device layout
and real account sync remain open for verification.

## Ask discovery and deeper readings across iOS and Android

The question library, suggestions while typing and voice transcripts fill the
composer with an editable question. Library and voice picks ask before replacing
an existing draft. Both apps use the chosen question’s topic, and each keeps its
native library and microphone interface. Android opens a new conversation on the
profile’s focus and keeps older general conversations reachable.

Read this deeper applies to the latest completed brief answer. A reader can
request it while keeping a separate draft and its depth setting. A person lookup
preserves the original topic and one-time depth. Both apps keep topic history in
the current session and use the existing recovery record for the latest request.

Android’s admin horoscope check now uses the same sign-and-date cache as Today
and iOS. Overlapping reads share a request. An unpublished day can be checked again
after the existing delay, and a cached published reading stays steady during the day.
Device presentation and microphone permissions remain to be verified on hardware.

## Profile membership and Ask language across iOS and Android

Both profiles show one Pro card before the birth chart and offer Restore
purchases under Account. An existing member opens the subscription URL from
their store account when one is available. The app falls back to the device’s
native store controls. A restore also reconciles the shared account, with
separate messages for no purchase found, a restored purchase and a sync still
in progress. The Profile result stays with the session that started it.

Both apps use the same seven Ask languages and start new installations in
English. Readers can see their selection in Profile and change it there.
The language choice stays with the device and daily horoscopes stay in English.
Live subscription management and purchase restoration remain open for device
verification.

## Notification preferences across iOS and Android

Profile shows the personalized daily limit, Off, the system permission state or
all-day quiet hours. iOS also shows the number of enabled fixed reminders for
readers who use them. Both planners honor a chosen local time and offer usual
times as an alternative. Android now allows editing both quiet-hour endpoints
and defaults to two personalized reminders when there is no saved limit.

Android saves the Streak saver choice and clears Ask reminder history when Ask
or daily notifications are switched off. Ask questions and follow-ups used
for local reminders stay on the device. Tapping an eligible notification fills
an account-bound Ask draft. Older signed local reminders open Ask for review.
Native alarm delivery, push campaigns and permission transitions remain open
for device verification.

## Orba and Sound across iOS and Android

Orba starts with a quiet writing screen. The piano starts with the exercise,
and the minute advances in the foreground. Closing the page or changing
accounts clears the thought. Talk it through consumes it once and opens an
editable Ask draft.

Sound counts time after the audio starts. Changing the sleep timer preserves
the breathing rhythm, and playback pauses when the app loses audio or leaves
the foreground. Both apps keep the screen awake during an active session.
The piano and seven tones match byte for byte across the two apps. Physical
device checks for headphones, interruptions and screen locking remain open.

## Paid report readers across iOS and Android

Your 2027 and compatibility have chapter navigation in the reading view.
Android keeps the paper preview and adds selectable text with system text size.
iOS uses a native contents sheet for previews, current reports and saved copies.
The free text preview offers the first two chapters. The full Your 2027 PDF
becomes available once the personal writing is ready.

Android ties report writing, saved editions, and compatibility unlocks to the
signed-in account. An older copy without account ownership can be reopened
through the server. Your 2027 and compatibility downloads recheck the account
before publishing the file. Live checkout, receipt delivery, and the reading and
share interfaces still need verification on devices.

Both apps open the written birth-chart report from Profile and the chart
reading flow. Android keeps the PDF in the print studio and the chart's
download shortcut. The text reader offers two preview chapters and returns
to the report after checkout. The reader and PDF use the same chart facts,
including the same checks for uncertain Moon, Rising and house placements.

Profile now links to Saved reports on both apps. The library opens completed
birth-chart, Your 2027 and compatibility editions from the signed-in account
without recasting a chart. Android stores the original chapters, report frame
and tables after the server has delivered the writing. A preview or incomplete
edition stays out of the library. Android can reopen older reports through the
usual report screen to add them to the library.

The saved text works offline after it has been opened once on that device.
A refreshed edition replaces its existing copy. Each app uses its native share
sheet for PDFs from the library. On-device checks still cover large text,
screen readers, and PDF handoff.

## Birth chart reveal across iOS and Android

Onboarding uses the recorded birth time and resolved birthplace for exact
placements. With a date alone, the reveal checks the start and end of that
birthplace's local day before naming a Sun or Moon sign. The graphic centers
date-only markers in their signs, and the reading omits exact degrees and
Rising. An unavailable placement explains which birth details can resolve it.
A confirmed noon birth still counts as an exact time.

iOS asks readers to confirm a place with a known time zone, including when an
older draft is missing location details. Both flows can proceed after a chart
calculation failure. Focused verification covers days when the Sun or Moon
changes signs, a Moon that stays in one sign, and an exact noon birth. The
place picker and reveal animation still need checks on phones.

## Resuming onboarding across iOS and Android

A signed-in reader can resume the last unfinished step after the chart.
Existing Pro members go straight to the life rating when the offer is next.
Both platforms checkpoint navigation together with the collected answers.
Android also restores which birth-details question the reader was answering
and marks completion only after the final profile save. Guest drafts still
return through the chart, and older Android checkpoints still use that review
when their step numbering cannot be identified.

Focused checks cover signed-in and guest resume, the Pro skip, incomplete
birth details, and keeping the life rating when birth time is unknown.
Cold-launch behavior and store callbacks still need checks on phones.

## Shared links and notification destinations

Both apps understand the links used for Tonight’s Moon, Live sky, individual
events, Library articles, birth-chart chapters, the print studio, Orba and
Sound. Android’s Moon widget now opens the Moon card. Legacy sky-event links
still open the same destination. An event no longer in the catalogue opens
the events list.

Questions from links and reminders open in Ask and use the existing
confirmation before replacing a typed draft. Android ties that handoff to the
active account. Local tests cover the accepted routes, malformed links, draft
limits and notification account checks. Cold and warm opening from the system
tray, browser and widgets still need device verification.

## Sun opening and Ask retry behavior

The Sun reading starts with “Today may feel like” and uses the reader’s first
name when available. Both apps repair a repeated prefix in older published
copy locally. The sign and date cache still shares requests and serves the
same published reading on refresh. Backend cost tests cover one generation
per sign and date, including unsuccessful generation.

Ask shows the saved-question status in plain language when the service is
busy. Both apps respect the server’s retry interval when supplied and retry
the original request ID. The shared answer review also catches a reworded
version of a recent opening and repeated yes/no starts. Five fictional
consultations were checked against the review with fixed replies. Fresh model
generation still needs verification against the live provider.

## Question wallet and checkout across iOS and Android

Ask opens the question wallet from Add questions, including when a Pro reader
uses up the daily allowance. The pending Ask request can be continued from the
same conversation. The Android wallet shows available questions, today's Pro
allowance when confirmed, and bought and earned questions.

Both platforms save an account-specific checkout record before opening the
store. An uncertain checkout can be checked again after the app restarts.
The shared backend confirms the grant for the exact transaction and pack,
including when the reader has already spent some of the questions. An explicit
unconfirmed result leaves the checkout pending. Apps can still check the full
balance increase when connected to an older backend. While confirmation is
pending, the wallet offers a balance check and support. Local tests cover
restart, account isolation, repeat verification, refunds, and a late result
after a different checkout. Live Play and App Store purchases still need
verification.
