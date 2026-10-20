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
- [x] Engraved sky (`ui/components/sky/`): star field, constellation lines, engravings, rotation
- [x] Root flow from `Navigation.kt`: onboarding until a profile exists, then the main app
- [x] Tab bar from `ui/main/` (Home, Ask, Journal, Explore, Profile)

## Onboarding (`ui/onboarding/`, in order)

- [x] Welcome: live sky wheel, "Astrology that shows its work.", slide to begin, day/night switch
- [x] Name, birthday and which describes you (`BirthDetailsScreen`)
- [ ] Birth time (`BirthTimeScreen`)
- [ ] Birth place (`BirthPlaceScreen`; place search)
- [ ] Focus (`CosmicFocusScreen`)
- [ ] Sky assembly (`CosmicProfileBuildingScreen`)
- [ ] Sign up (`ui/auth/SignupScreen`)
- [ ] Premium offer (`ui/premium/PremiumScreen`)
- [ ] Life rating (`SelfRatingScreen`)
- [ ] Notifications ask (`NotificationsAskScreen`)
- [ ] Check which of these are still reachable: BigThreeReveal, ChartReveal, TeaserReading, Passion,
      PastLives, History, OrbitaraStoryAndComparison, CinematicLaunch
- [ ] Login (`ui/auth/LoginScreen`)

## Home (`ui/home/`)

- [ ] Today page (`TodayHomeScreen`, `HomeScreen`) with header, backdrop, day/night toggle
- [ ] Horoscope card, Moon phase, Moon in the real world, daily question card
- [ ] On record, Moon history sheet, offer sheet and rotation, add-widget link
- [ ] Insight banner, mystery blessing card, announcement card

## Ask (`ui/ask/`)

- [ ] Ask screen, prompts, visuals, system notice card (`viewmodel/AskViewModel`)

## Journal (`ui/journal/`)

- [ ] Journal screen and prompts

## Explore (`ui/explore/`)

- [ ] Explore screen and sections: Western, orbit, live sky, long reads
- [ ] Planet sheet, event detail sheet, feature info sheet
- [ ] Sound sanctuary, soul metrics, and any remaining Explore screens

## Profile (`ui/profile/`)

- [ ] Profile screen, streak roadmap, notification settings, chart print studio
- [ ] Admin panel (admins only)

## Chart (`ui/natal/`)

- [ ] Natal wheel screen and wheel, big three intro, planet and house sheets

## Partner and compatibility (`ui/partner/`, `ui/compatibility/`)

- [ ] Set partner, your person, partner change paywall, compatibility result and matcher

## Tarot (`ui/tarot/`)

- [ ] Tarot screen, reading screen and body, card artwork

## Orba (`ui/void_/`)

- [ ] Void screen and experience, audio

## Premium (`ui/premium/`)

- [ ] Paywalls: Pro, natal chart unlock, compatibility report, year forecast, partner change
- [ ] Buy credits, welcome and celebration screens, purchase feedback

## Data and services (Swift side)

- [ ] Profile storage (`UserManager`), onboarding draft
- [ ] Backend client (`BackendApiClient`): Firebase ID token and App Check
- [ ] Sign in with Apple and Google (`AuthManager`), cloud backup (`CloudBackupManager`)
- [ ] Subscriptions and credits via RevenueCat (`SubscriptionManager`, `BillingManager`)
- [ ] Analytics and Crashlytics, remote config, streaks, journal, tarot history, chart cache
- [ ] Notifications: daily loop, push via Firebase and APNs
- [ ] Widgets in WidgetKit (`widget/`)
- [ ] Palm scan camera, sharing cards, review prompt, deep links, referral

## Shared core, still to move (`shared/` in the Android repo)

- [ ] Interpretations and readables, sign readings, aspect snippets, pre-generated content
- [ ] Tarot data and readings database, tarot synthesis
- [ ] Compatibility engines and poetry, report builders (natal, year 2027, compatibility)
- [ ] Numerology, Vimshottari dasha, local natal chart, Western charts, transits 2027

## Differences from Android

- Text uses the same variable fonts and axis values; italic Cormorant is slanted the same way
  Android fakes it, until a real italic file is bundled.
- The tab bar is the native iOS one (floating on iOS 26) in gold, not Android's drawn pill.
- The birthday is chosen on the native date wheel instead of three dropdowns; Continue stays off
  until the wheel has been moved (or a saved draft brings the date back), then the same read-back
  card confirms it.
- Day/night follows the same clock (parchment 7:00 to 18:59) and the same switch override.

## Needs the account owner

- [ ] Firebase: add the iOS app (bundle ID `com.orbitara.astrology`), download `GoogleService-Info.plist`
- [ ] Apple Developer membership; then Sign in with Apple, push notifications, in-app purchases
- [ ] RevenueCat: iOS app and App Store products matching the Play ones
- [ ] Google Sign-In iOS client ID; place-search key for iOS
