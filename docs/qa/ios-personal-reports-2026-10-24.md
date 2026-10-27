# iOS continuation — natal and 2027 reports

This continues the compatibility-report pass. Emulator work remains cancelled. This pass uses code-only builds, automated tests and host-side PDF checks; the owner will verify iOS interactions and sandbox purchases. No real purchase, paid report-writing request, email/domain change or backend deployment was performed.

## Added

- **Your Birth Chart reading** from Profile → Library and the Birth chart page. The shared core calculates facts and uses Android's full natal builder and placement/house/aspect libraries. The reader includes the chart overview, Big Three, balance, strengths/growing edges, each computed planet, life areas, aspects, optional houses/rising and closing letter.
- **Your 2027** from Profile → Library and Explore → Your chart. The shared core calculates the year's sky and personal contacts, then uses Android's 22-section builder: overview, key dates, opening, threads, twelve months, four life areas, priorities and closing letter.
- Report calculations run on a background worker. Only immutable inputs and calculated facts cross back to the UI. Closing the screen or changing accounts discards stale results.
- A shared reader/state machine now handles all three report kinds. Opening previews only checks status. Personal reports require their server unlock; a compatibility allowance cannot unlock natal or 2027 writing. Failed writing can be retried without another purchase, and writing limits direct the reader to saved reports/support.
- Live-price purchase and **Restore purchases** controls for the existing non-consumables `orbitara_natal_chart_lifetime` and `orbitara_forecast_2027`. Firebase/RevenueCat identities must match. Delivery is confirmed by the existing backend, and uncertain checkouts stay pending to prevent repeat purchase attempts.
- Saved reports and PDF export support each report kind, including older saved editions after profile details change. Files remain account scoped/protected, and sign-out clears local reports/exports. A locked preview cannot export a full PDF.

Missing details are handled explicitly. Natal reports omit houses and rising unless both time and place are valid, and omit the Moon and its aspects if its sign is uncertain that day. The year report uses **solar houses**, labelled as counted from the Sun, until a real rising sign can be calculated. It does not present solar houses as exact natal houses.

The Android-only JVM `NatalSigns` placeholder was removed because the real shared implementation now supplies it. Android UI/resource code was left outside the shared libraries. The existing dirty Android application/backend work was preserved.

## Verification

- Shared JVM suite: **48 tests pass**, including compatibility checks plus natal/year parity, missing-data and prose/export tests. Natal builder output matches Android word for word across 24 date/time-known cases. Year facts and full template output match Android across four date-only charts and an exact-time chart.
- The actual local backend validators accept generated natal, exact-time natal, solar-house year and rising-house year facts. This uses no network or paid generation.
- Existing backend report tests pass (24 tests using fake storage/model calls).
- Native state-machine checks cover all report routes, locked previews, explicit compatibility spending, personal-report gating, confirmed unlocks, free reopens/retries, 402/409 errors, offline copies, account changes and cancellation.
- The real native PDF writer preserves every exported block in natal and year fixtures, including all 22 year sections. The existing compatibility and 900-sentence pagination tests also pass. Representative natal and year pages were rendered and inspected on the host.
- Question/report product identifiers match the Android/backend catalogue. Ask parser, streak and app-link regression checks pass.
- Shared device/simulator XCFramework compilation and the iOS build pass. The iOS build uses a generic simulator destination; it does not boot or launch an emulator.

Logs:

- `/tmp/orbitara-personal-final-core-tests.log`
- `/tmp/orbitara-personal-final-ios-build.log`
- `/tmp/orbitara-personal-ui-checks.log`
- `/tmp/orbitara-personal-backend-tests.log`

## Owner's manual checks

1. Open Profile → Library → Your Birth Chart reading. Check the free preview in light/dark mode, large text and VoiceOver. Repeat after adding/removing birth time/place; unknown time must not show natal houses or rising. A date with an uncertain Moon must not invent a Moon placement.
2. Open Your 2027 from Profile and Explore. Check all twelve months, dates, text wrapping and the note stating whether houses are counted from the Sun or rising sign. Missing/invalid birth details must show an actionable message rather than a spinner or purchase offer.
3. Configure the two App Store non-consumables in RevenueCat offerings. Verify live localized prices, cancellation, successful sandbox purchase and Restore purchases using the intended Apple/Orbitara accounts. A Pro flag or compatibility allowance alone must not bypass the server's report decision.
4. Open a previously unlocked report. Check that it opens without checkout and retries writing without purchasing again. Test writing unavailable, delayed confirmation and the report-writing limit message.
5. Complete a report, reopen it offline and share its PDF. Check long names and long personal writing. Use Saved reports to open an older edition after changing profile details. Sign out or switch accounts while requests are pending; old reports/export links must disappear.

App Store product availability, RevenueCat configuration, real StoreKit delivery, restoring across devices and iOS visual/accessibility acceptance remain unverified here. Consumable confirmation still has the conservative balance-delta limitation documented in the compatibility continuation; durable report access is verified against server unlock flags.

## Main work still remaining

- Palm capture/reading and retrograde guide code was added in the [next continuation](ios-palm-and-guides-2026-10-24.md); manual/device acceptance and remote feature flags remain.
- Remaining Home banners, offers and compact header; Ask voice/composer/motion polish.
- Referrals/invites, avatars, membership/print tools, admin-only tools, tarot history and chart caching.
- Analytics/Crashlytics, full accessibility/device checks, Live Activities/Dynamic Island, App Attest and APNs.
- Purchase sandbox acceptance, privacy/release review, signing and App Store delivery.

The inherited acceptance checklist remains **46/78 (59%)** because its boxes require manual runtime/visual acceptance. The new report code is implemented and checked; it is not counted as manually accepted. Domain/password-reset sender setup remains with the owner.
