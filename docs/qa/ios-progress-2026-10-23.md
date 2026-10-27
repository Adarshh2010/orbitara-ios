# iOS code progress — 23 October 2026

Emulator work was stopped at the owner's request. The owner will do visual and interaction verification. No purchases, paid Ask requests, domain changes or account deletions were performed.

## Added since the previous report

- Orba: private in-memory thought, 400-character limit, 60-second breathing session, pause/resume, optional original piano audio, completion page and an explicit handoff to an Ask draft. Backgrounding pauses the session. Reduce Motion keeps the disc still without shortening the minute.
- Sound: seven original tracks and tone descriptions, two free tones and five Pro tones, timer choices, four-phase breathing guidance, pause on background/interruption, failure messages and cleanup when dismissed. Prices and Pro access use the existing purchase service.
- Moon history: seven evenings computed locally at 9 PM in the phone's time zone using the existing shared Moon engine; phase, illumination, sign and an Ask handoff.
- App links: Home, Moon section, Journal, Explore, Profile, Orba, Sound and an Ask draft. Incoming links cannot submit a paid question or trigger account operations. A link that changes tabs closes the old tab's modal.
- Reduce Motion: tab transitions, dock presses, onboarding transitions and Tarot card flips honor the system setting.
- Question packs: Profile and out-of-questions notices open a native pack store. Packages are found across all RevenueCat offerings, with live App Store prices and no invented fallback prices. The four IDs and quantities match the existing Android/backend catalogue.
- Purchase safeguards: checkout requires a matching Firebase/RevenueCat identity; account changes discard stale results. The backend's existing `/sync-purchases` endpoint reconciles receipts. The app never grants questions locally. A completed pack remains pending across restarts until the server wallet shows its increase; another pack cannot be bought through this screen while that receipt is pending.

## Build and checks

- Ask parser, streak behavior and app-link checks passed.
- Store catalogue parity passed against Android and the backend.
- Wellness copy and audio hashes match Android; all eight audio files decoded successfully with the platform audio utility.
- Orba's input page rendered in the simulator before the owner stopped emulator work. Other UI interaction, playback, purchasing and accessibility behavior remains for manual verification.
- Final code-only iOS build passed (generic simulator target, no emulator boot or launch). Latest source edits are included. Log: `/tmp/orbitara-code-only-build.log`.

## Owner's manual checks

1. Open Explore → Orba. Empty input must not begin. Enter a thought, begin, pause/resume and finish the minute. Backgrounding must pause it; closing must stop audio. “Talk it through” must fill Ask with the whole thought and wait for Send.
2. Open Explore → Sound. Check 432/528 Hz, pause/resume, timer completion and audio interruptions. The other five tones must require Pro. Closing or backgrounding must stop playback.
3. Open Home → Last 7 nights. Check all seven rows, light/dark appearance, scrolling and the Ask action.
4. Open Profile → Buy more questions. Without configured products, expect an unavailable message and retry. With App Store sandbox products, verify localized prices, cancellation, purchase, delayed confirmation and relaunch with a pending receipt.
5. Try a purchase with a second device using the same account, and switch accounts while a request is in flight. Balances and receipts must stay with their account. If a pending pack's questions were already spent on another device, balance-delta confirmation can remain pending; contact support rather than repurchasing it.
6. Try the app links. An `ask?question=…` link must only fill a draft; the Moon widget must scroll to the Moon section. iOS may show its own Open confirmation.
7. Check larger text, VoiceOver and Reduce Motion, especially Orba, the Sound controls, the Moon rows and store buttons.

## Store setup still required

Add the iOS RevenueCat public key and configure App Store consumable products with these identifiers, each available in a RevenueCat offering:

| Product ID | Questions |
| --- | ---: |
| `orbitara_questions_4_` | 4 |
| `orbitara_questions_12` | 12 |
| `orbitara_questions_20` | 20 |
| `orbitara_questions_40` | 40 |

The shared RevenueCat webhook and server secret must be configured so the existing backend can reconcile the iOS receipts. No server code or configuration was changed in this pass.

## Main work remaining

| Area | Remaining |
| --- | --- |
| Paid reports | Compatibility, natal, 2027, PDF export and purchase code are added; [personal report manual/store acceptance](ios-personal-reports-2026-10-24.md) remains |
| Explore | Palm, retrograde guides and [remote feature switches](ios-home-config-2026-10-24.md) are implemented, pending device/UI acceptance |
| Home and Ask | Compact title, tense-sky line, announcements, [dated timeline](ios-reading-timeline-2026-10-24.md), [Home offers](ios-invites-and-offers-2026-10-25.md), ideas/voice, Your person, safe retries, [invites/reviews](ios-engagement-2026-10-25.md), [image-card studios](ios-share-cards-2026-10-26.md) and [personalized practice](ios-daily-practice-2026-10-26.md) added; full visual acceptance remains. Backend history/reward recovery changes need release |
| Profile | Native invites/referral redemption, portraits, membership entry and chart print studio added; [Profile verification](ios-profile-2026-10-25.md), studio manual acceptance and admin-only tools remain |
| Chart | Introduction, placement readers, free story, print/share studios, wallpaper and completion review policy added; [chart reader verification](ios-chart-explorer-2026-10-25.md), [studio verification](ios-chart-studio-2026-10-25.md), manual acceptance and other share surfaces remain |
| Data | [Tarot daily/account session fixes](ios-tarot-session-2026-10-26.md), [account-specific chart cache](ios-chart-cache-2026-10-26.md) and [core analytics/crash-report wiring](ios-telemetry-2026-10-26.md) added; the older history entry needs final active-source/scope acceptance, plus remaining shared interpretation/report engines, event coverage and SDK/device acceptance |
| Apple features | [Local Moon/event Live Activities and Dynamic Island](ios-live-activities-2026-10-27.md) added; device acceptance, App Attest, APNs/push/remote activity delivery and App Store events remain |
| Acceptance/release | Full accessibility and device checks, purchase sandbox checks, privacy/release audit, signing and App Store submission |

Apple/Firebase provider activation, App Store/RevenueCat product setup, signing, push credentials and release submission still require the owner's accounts. Domain and password-reset sender setup remain with the owner as requested.
