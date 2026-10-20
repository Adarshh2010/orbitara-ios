# Orbitara for iPhone

The native iOS app for Orbitara, built in SwiftUI. The Android app lives in its own
repo (`Adarshh2010/Orbitara`, checked out at `~/Downloads/Astrology 2`); the backend
(Firebase Functions) is shared and unchanged.

## Open and run

1. Open `Orbitara.xcodeproj` in Xcode 27.1 or newer.
2. Pick an iPhone simulator and press Run.

Command line:

```bash
xcodebuild -project Orbitara.xcodeproj -scheme Orbitara -destination 'generic/platform=iOS Simulator' build
```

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
  OrbitaraApp.swift      app entry
  RootView.swift         first screen (stand-in until Today is ported)
  Theme/
    Typography.swift     the Android app's fonts (OrbitaraFont)
    TodayDesign.swift    Eyebrow, Hairline, PrimaryPill: ports of the Android Today primitives
  Assets.xcassets        colour tokens (light + dark), logo, app icon
  Resources/Fonts        same .ttf files as app/src/main/res/font on Android
Config/Info.plist        font registration and export-compliance flag
```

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
2. **Screens.** Every Android screen rebuilt in SwiftUI, matching the design.
3. **iPhone parts.** Sign in with Apple and Google, App Store subscriptions (RevenueCat),
   notifications (Firebase + APNs), palm-scan camera, WidgetKit widgets.
4. **Ship.** TestFlight, then App Review.

## Before launch

- [ ] Export a 1024 px master of the app icon (the current one is the 512 px Play icon scaled up).
- [ ] Bundle the full font families (Cormorant italic and weights, DM Sans weights).
- [ ] Set the development team in Signing & Capabilities.
