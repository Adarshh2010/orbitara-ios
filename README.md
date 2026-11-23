# Orbitara for iPhone

The native iOS app for Orbitara, built in SwiftUI. The Android app lives in its own
repo (`Adarshh2010/Orbitara`, checked out at `~/Downloads/Astrology 2`); the backend
(Firebase Functions) is shared and unchanged.

## Open and run

1. Build the shared Kotlin core once (and again after any change to `shared/` in the Android
   repo). It needs the Android repo beside this one and Java 21:

   ```bash
   scripts/build-core.sh
   ```

2. Open `Orbitara.xcodeproj` in Xcode 27.1 or newer.
3. Pick an iPhone simulator and press Run.

Command line:

```bash
xcodebuild -project Orbitara.xcodeproj -scheme Orbitara -destination 'generic/platform=iOS Simulator' build
```

Before a Release build, TestFlight archive or App Store archive, build the optimized core:

```bash
bash scripts/build-core.sh release
xcodebuild -project Orbitara.xcodeproj -scheme Orbitara -configuration Release -destination 'generic/platform=iOS Simulator' build
```

Both targets check the prebuilt core's configuration, source revision and binary hashes.
Release rejects a Debug or unrecorded core. Reusing the Release core in Debug is allowed.
`build-core.sh` records the named Gradle configuration after its source checks and validates
the complete staged copy before replacing the previous generated framework. A build command
does not launch an emulator or publish an app.
`Config/SharedCoreInputs.xcfilelist` declares the checker’s exact read inputs for both targets;
keep it aligned with the supported framework libraries when adding another Apple platform.

## Setup

| | |
|---|---|
| Bundle ID | `com.orbitara.astrology` (same as Android) |
| Minimum iOS | 17.0 |
| Devices | iPhone only, portrait |
| Signing | Automatic; set the team once the Apple Developer account is active |

## Layout

```
Orbitara/
  App/          entry, root, router, Siri and Spotlight shortcuts, debug launch switches
  Onboarding/   welcome, the four questions, the chart drawing itself, the big three, rating
  Auth/         sign up and log in (email, Sign in with Apple, Google)
  Home/         Today: the daily reading, the Moon, the question of the day
  Ask/          the astrologer chat on POST /ask
  Journal/      the journal and its writing page
  Explore/      tonight's sky, the tools, signs, long reads, Tarot, Numerology, the birth chart
  Profile/      Settings-style profile, notifications, account deletion
  Premium/      the Orbitara Pro purchase sheet (RevenueCat)
  Main/         the five tabs and Orbitara's floating dock
  Data/         accounts, backend, cloud backup, journal store, reminders, purchases, widgets
  Sky/ Chart/   the engraved sky and the natal wheel
  Theme/        type scale, Today primitives, day and night
OrbitaraWidgets/  WidgetKit: Today and Moon tonight (Home Screen, Lock Screen, StandBy)
Config/           Info.plist, entitlements, xcconfig (secrets in the uncommitted Secrets.xcconfig)
Frameworks/       OrbitaraCore.xcframework, built by scripts/build-core.sh (not committed)
```

PORTING.md is the checklist of what is ported and what differs from Android;
ANTIGRAVITY_FINAL.md lists what is left and the steps only the account owner can do.

## The shared core

`OrbitaraCore` is the Android repo's `shared/` module (Kotlin Multiplatform): the chart engine,
the Moon, the kundali layout, the chart types, the Ask question bank, the long reads, sign
readings, sky events, tarot and numerology. It is the same code as the Android app's,
checked value for value against it by that module's parity tests. Swift reaches it through
`Sky` (for example `Sky.shared.moon(...)`), which takes epoch milliseconds and zone ids.

Files dropped into `Orbitara/` are picked up by Xcode automatically (synchronized folder),
so there is no project file to edit when adding screens.

## Design rules

The same rules as the Android app: Today primitives, serif headlines, hairlines and the real
engravings; no gradients or glows; the logo is always the real image; colours come from the
asset tokens, never literals. Reader-facing copy follows the Android banned-words list.

## Plan

1. **Shared core.** The chart engine, interpretations, tarot and report builders (about 20k
   lines of pure Kotlin in the Android repo) move into a Kotlin Multiplatform module that
   this app uses as a framework, so both apps compute the same chart and show the same words.
   Done so far: see PORTING.md, "Shared core".
2. **Screens.** Every Android screen rebuilt in SwiftUI, matching the design.
3. **iPhone parts.** Sign in with Apple and Google, App Store subscriptions (RevenueCat),
   notifications (Firebase + APNs), palm-scan camera, WidgetKit widgets.
4. **Ship.** TestFlight, then App Review.

## Before launch

- [ ] Export a 1024 px master of the app icon (the current one is the 512 px Play icon scaled up).
- [x] Bundle variable font weights and Cormorant's drawn italic (see the typography verification in `docs/qa/`).
- [ ] Set the development team in Signing & Capabilities.

## Authentication email and checks

Password-reset emails use Firebase Authentication's email template and sender settings. The
account owner is configuring `support@myorbitara.app` and its domain manually; the iOS app does
not override the sender or require mailbox credentials. Failed delivery requests show an error
and can be retried, while unknown accounts receive the same generic confirmation.

Run `bash scripts/check-ask-answer.sh` for the Ask response-parser checks. They exercise the
production parser locally without sending questions or emails, or spending account credits.
