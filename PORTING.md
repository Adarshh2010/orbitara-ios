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
      reader, and falls back to `PreGeneratedContent.dailyHoroscopeForSign` offline.
- [ ] On record, Moon history sheet, offer sheet and rotation, add-widget link
- [ ] Insight banner, mystery blessing card, announcement card

## Ask (`ui/ask/`)

- [x] Ask: topics, openers, Surprise me, the question library, POST /ask with the same body as
      Android, follow-ups, "what this reading draws on", notice cards with Android's titles
- [ ] Ask: AskVisuals (living sky, orbit while writing), composer ideas and voice, deep reading
      pill, question meter, your-person prompt, Ask language, purchases from notices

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
- [ ] Numerology, Vimshottari dasha, Western charts, transits 2027

## Differences from Android

- Text uses the same variable fonts and axis values; italic Cormorant is slanted the same way
  Android fakes it, until a real italic file is bundled.
- The tab bar is Orbitara's floating dock, identical on both phones: a glass capsule with a fine
  metallic rim (gold at the top fading into the hairline) and a deep soft shadow; the chosen tab
  is a jewel (espresso by day, gold by night) holding its icon and name and gliding between tabs;
  the other tabs show icons only. Icons follow Android's own set: house, message bubble, book, a
  compass for Explore, person.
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
- [ ] Live Activity and Dynamic Island for the Moon and big transits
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
