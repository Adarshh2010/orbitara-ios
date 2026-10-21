# Porting the Android app to iPhone

The iPhone app is the Android app, screen for screen: same flow, same words, same Orbitara look
(fonts, colour tokens, engravings, the design rules). It behaves like a native iPhone app, though:
NavigationStack with swipe-back, native sheets, Apple's date and time wheels, a native tab bar,
native alerts and haptics. Android-only chrome is not copied. Where the iPhone version
deliberately differs, note it under "Differences from Android" so the later Android redesign can
follow. This file is the checklist. Tick a box only when the screen builds, runs in the Simulator, and has been
compared side by side with Android (the Android `design_renders/` images where they exist, else
the Compose source).

Source of truth for every screen is the Compose code in `../Astrology 2/app/src/main/java/com/orbitara/astrology/`.

## How each screen is ported

1. Read the Compose screen and every component it uses.
2. Rebuild it in SwiftUI under `Orbitara/<Area>/`, using `Theme/` tokens and primitives only.
3. Same copy, word for word. Same order of sections. Same light and dark behaviour.
4. Logic that is pure Kotlin goes into `shared/` in the Android repo (with a parity test), not into Swift.
5. Build, run on the iPhone 18 Pro Simulator, screenshot light and dark, compare, commit.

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
- [x] Horoscope card: headline, paragraphs, Lean into / Let go of, today at a glance, why, one
      thing to do, mood, colour, number (info sheets, driver sheet, practice line, share: to do)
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
      with the day's question and mood words, edit and delete; stored in Android's JSON with iOS
      file protection, backed up and restored with the cloud backup
- [ ] Journal: saving readings from Ask into the journal ("ask:" entries display already)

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
- [ ] Push via Firebase and APNs (needs the developer account), Android's DailyLoop planning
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
  the other tabs show icons only. Icons: house, two speech bubbles, closed book, sparkles, person
  in a circle.
- The birthday is chosen on the native date wheel instead of three dropdowns; Continue stays off
  until the wheel has been moved (or a saved draft brings the date back), then the same read-back
  card confirms it.
- Day/night follows the same clock (parchment 7:00 to 18:59) and the same switch override.
- Every question page uses the same layout (OnboardingQuestion: optional gold label, 38pt serif
  question, one line under it); Android's older time and place pages use a smaller title.
- Birth time is chosen on the native time wheel instead of the drawn astrolabe dial; "I don't know
  my exact birth time" is a choice row and keeps the noon note.
- Birth place is searched with Apple Maps (no key; returns coordinates and time zone, stored on the
  profile as `timeZoneId`) and a picked place is confirmed on a small map. Popular cities are the
  same lists.
- Sign-up and log in use the onboarding look (serif title, one card, native fields with password
  autofill) instead of Android's dark glass panel, and add Sign in with Apple above Google.
- Ask opens on the topic of the reader's focus; Android opens with no topic chosen.
- Explore uses a native large title and pushes its deeper pages (sky table, planets, events, long
  reads, the chart, Tarot) instead of Android's bottom sheets; signs and the big three are sheets
  with detents. The sky now shows the bodies the phone computes (Sun to Saturn and the nodes).
- Tarot cards are drawn natively (frame, number, suit emblem, name) rather than Android's canvas art.
- Navigation bar titles use the serif; profile notifications open a native settings page.
- Profile is an iOS Settings-style grouped list (large title, SF Symbol rows, log out and delete
  at the end). Journal has a large title, a compose button and swipe to edit or delete. Ask has a
  native inline bar (questions left, the question library, day and night) and a Messages-style
  composer.
- The launch screen is the same deep-space colour as Android's splash (#0A0A12), not white.
- "Drawing your chart…" shows the reader's actual wheel drawing itself (cast on the phone by the
  shared LocalNatalChart) where Android shows a decorative astrolabe. Same step lines, badges and
  pacing. Android asks the backend for the chart first; the iPhone will too once Firebase and the
  backend are wired, with the same on-phone cast as the fallback.
- The Big Three pages swipe natively; the Sun is engraved line work rather than a glowing disc.
- The notifications step is only shown while iOS has not asked yet (iOS shows its prompt once).
- Life rating uses a tick ruler with a haptic at each whole number in place of the magnetic
  ruler; same eleven rungs, word for word.

The design here leads: the user will change Android to follow these.

## Apple features (App of the Day)

Built in Apple's own technologies, not only ported, because editorial featuring is the goal.

- [x] Sign in with Apple beside Google and email, held to the same log in / sign up rules
- [x] WidgetKit: Home Screen, Lock Screen and StandBy widgets (today's reading, the Moon)
- [ ] Live Activity and Dynamic Island for the Moon and big transits
- [x] App Intents: Siri, Shortcuts and Spotlight (Today, Ask Orbitara, Moon tonight)
- [ ] Full Dynamic Type and VoiceOver pass on every screen
- [ ] In-app events on the App Store (eclipses, retrogrades, new and full Moons)
- [ ] App Attest for App Check, StoreKit 2 purchases through RevenueCat, push via APNs
- [ ] Fast cold launch, no crashes, a minimal privacy label

## Needs the account owner

- [x] Firebase: add the iOS app (bundle ID `com.orbitara.astrology`), download `GoogleService-Info.plist`
- [x] Google Sign-In iOS client ID (comes in `GoogleService-Info.plist`); no place-search key
      needed (Apple Maps)
- [ ] Firebase console: turn on Apple under Authentication > Sign-in method
- [ ] Apple Developer membership; then Sign in with Apple on a device, App Attest, push
      notifications, in-app purchases
- [ ] RevenueCat: iOS app and App Store products matching the Play ones
