# iOS continuation — Home announcements and remote features

Emulator work remains cancelled. Verification used builds, offline Swift/Kotlin checks and the backend's local tests. No production configuration, account, purchase, domain or notification setting was changed.

## Added

- The existing public `GET /app-config` endpoint now supplies the iOS app's feature switches, Home announcement and maintenance message. It refreshes at startup, on account changes, and every 30 minutes while active. Home pull-to-refresh and the paused/maintenance retry buttons can refresh immediately.
- The parser comes from Android's pure `AppConfig`, announcement and paywall contracts, moved into the shared Kotlin core. Unknown fields retain compatibility; absent flags keep their existing default-on behavior. The native adapter currently consumes flags, announcements, maintenance and support/legal metadata. Remote paywall-copy experiments are parsed and cached but are not applied to iOS paywalls yet.
- Each Firebase identity has its own last-good raw configuration cache, keyed by a hash. Missing, failed, oversized or malformed responses retain the last good configuration. Concurrent refreshes coalesce. Account changes cancel/ignore stale results and load only the next account's cache.
- Home's announcement shows **From Orbitara** or **Important**, the title/body, an optional **Learn more**, and a labelled dismiss button. Dismissal persists for the exact server ID, or Android's content hash when no ID is supplied. Edited content with a new ID/hash can appear again. Only supported app destinations and valid HTTPS pages can open; incoming Ask questions remain editable drafts.
- Native links now also support Tarot, palm/palmistry, compatibility/match, forecast2027/year2027, natal chart and numerology. These route to the corresponding Explore destination and respect its paused state.
- Explore filters switched-off tools. Existing open destinations and alternate entry points also have paused states for Tarot, palm, Orba, Sound, compatibility and the 2027 report. The Journal tab stays in the dock and shows its paused state when disabled. An already-unlocked 2027 report remains accessible, matching Android. Saved report archives retain their existing library paths.
- Closing a disabled tool stops its audio/capture and clears its pending camera/paywall presentation. A global maintenance window replaces app content with Android's **We'll be back shortly** copy and a retry action; cached maintenance remains in effect offline until a successful response ends it.
- Home's **A tense sky today** line uses Android's shared `SkyTension` calculation: real Moon/Mars/Saturn square/opposition positions and the same orbs/wording. It is absent on ordinary days. The Orba handoff is available only while that feature is enabled.

## Platform decisions and gaps

- The backend's current `minSupportedVersionCode` is an Android build number. It is parsed and preserved but **does not force an iOS update**. Applying it to iOS build 1 would incorrectly block supported users. A real iOS update gate needs a platform-specific server contract and an App Store destination.
- iOS maintenance removes the active navigation/view hierarchy so an existing camera, microphone or modal cannot remain interactive above the gate. Ending maintenance restores the normal app entry. Saved data remains on disk; unsaved view state/navigation can reset.
- Android's current `TodayHomeScreen` calls `ControlCenterAnnouncement` and `OfferHost`. The old `CosmicInsightBanner` and `DailyMysteryBlessingCard` have no call sites, so this pass does not introduce them into iOS Home.
- **Offer rotation and its invite destination remain unfinished.** Home's Journal placeholder was replaced in the [subsequent dated timeline continuation](ios-reading-timeline-2026-10-24.md); its new published-reading route still needs a backend release for missed-day retrieval.

## Verification

- Shared JVM suite: **54 tests, zero failures**. New tests compare the actual Android parser models with the shared parser across partial/invalid configs, flags, maintenance, announcements, Unicode content IDs, paywall overrides and experiments. `SkyTension` matches Android for 730 consecutive days, including both ordinary and tense days.
- Device and arm64 simulator shared frameworks assembled successfully. Log: `/tmp/orbitara-config-core-build.log`.
- `bash scripts/check-remote-config.sh`: production Swift cache/lifecycle with injected fake transport/parser. Covers last-good persistence, observed dismissal, editions, throttling, clock rollback, bad/oversized data, coalescing, account races and maintenance recovery. The native-to-Kotlin adapter compiles in the app; it was not executed on a device.
- App-link, voice, Ask model, palm photo/session/lifecycle and backend account-identity regressions pass. These use fake network/microphone boundaries and consume no questions.
- Existing backend Control Center tests: **4 pass** for configuration/flag/public response and paywall contracts, using local fixtures. No deployment or real console writes.
- Final generic iOS Simulator **build only** succeeds, including the widgets. Log: `/tmp/orbitara-config-final-ios-build.log`. No emulator boot, install or launch. Existing generated asset-name and older actor-isolation warnings remain; no new config source errors.
- Whitespace validation passes in both repositories for the changed code.

## Manual review

Use a test backend or an authorized Control Center test environment for configuration changes.

1. With no configuration/backend, check the app retains its normal tools and Home layout. Pull to refresh on Home.
2. Send a test announcement with title/body, warning/critical levels and a supported link. Check its type, large text, light/dark theme and VoiceOver dismiss label. Dismiss, relaunch, then use a new ID/content version; only the new edition should reappear.
3. Try HTTPS, `orbitara://tarot`, `orbitara://palmistry`, `orbitara://match`, and an Ask draft. Unsupported or credential-bearing links must not open. No announcement link should submit a paid question.
4. Turn each feature off in the test environment, refresh and verify both its Explore tile and alternate Profile/Home/deep-link entry. Keep the Journal tab visible with its paused message. Confirm an owned 2027 report remains accessible.
5. While Sound/Orba, palm capture or a gated paywall is open, refresh the test config from another authorized client. Confirm the feature closes/stops, no camera/paywall reopens automatically, and the app stays usable. Some in-flight server operations may already have completed; the backend remains authoritative.
6. Switch between two accounts with different test rollouts, including while a refresh is pending. Reopen offline: each account should see only its own last good feature state. A late response must not replace the next account's settings.
7. Set a test maintenance message, refresh, then background/reopen offline. The maintenance page should persist and hide active tools. End maintenance, retry and verify the saved profile/journal/reports remain available. Check VoiceOver cannot reach the old page.
8. Compare Home's tense-sky line against Android on the same date/time, including an ordinary day; use its Orba link. It must not show a fabricated fallback line.

The runtime/visual acceptance boxes in `PORTING.md` remain open pending the owner's manual review.
