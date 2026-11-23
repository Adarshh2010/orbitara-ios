# Contextual notification planning — 8 November 2026

`Notifications/DailyLoopPolicy.swift` implements the content-free planning rules from Android's
current `DailyLoop` at `48f7220`. This is the first stage of the contextual notification port.
It is **not wired into reminder delivery yet**. The existing iOS reminder choices and schedules
remain in effect; this pass does not start a notification or alter device preferences.

## Implemented policy

- Four frequency modes, capped at 3, 2, 1 or 0 notes. After three days away, the budget is at
  most one; after fourteen days, one only on even day-of-year dates. Off remains off.
- One morning reading/win-back, one evening selection, and a possible third with an eligible
  personal reason or recent journal activity/streak. A third is not added merely to fill capacity.
- All sixteen beat identifiers and Android's exact evening candidate order. Availability
  checks cover Sunday, today/tomorrow events, tension, a person, recent/open questions, Tarot's
  feature flag and inactive-reader long reads. Caller-supplied eligibility additionally removes
  disabled categories or beats without valid copy/destinations.
- Reason weights, yesterday's repetition penalty and Thompson sampling from per-beat sent/open
  counts. The policy carries booleans/counters, not private question, journal or relationship text.
- Java-compatible UTF-16 name hashing and seeded 48-bit random generation, including cached
  Gaussian and Android's beta/gamma sampler. Singleton candidate lists do not consume a sample,
  matching Kotlin's `maxByOrNull` behavior.
- Preferred/learned morning/evening windows, bounded daily jitter, afternoon/late-night timing,
  sorted unique selections and no more than one note before noon. The date input uses explicit
  Gregorian UTC date arithmetic; these are local wall-clock minutes, not fire-time instants.
- Input date validation and conservative normalization of corrupt negative engagement counters.
  Current/future notification dates are supported from 1970 through 9999; this API does not
  calculate historical birth dates.

## Evidence and test boundaries

`scripts/daily-loop-android-fixtures.py` reads and compiles the **current production Kotlin
function bodies** for budget/cap, plan construction, slot timing, candidate pool and beta/gamma
sampling. It uses a cached Kotlin compiler and a temporary JVM harness. Android platform,
preferences, content, category gates and feature flags are replaced with explicit fake inputs.
No Android application, Android SDK runtime, emulator or real account/preferences are used.

The harness does not reimplement the planning algorithm in a second handwritten test oracle.
It generates 1,600 fixtures across 2024–2028, leap/year/Sunday boundaries, all frequency modes,
inactivity thresholds, eligibility masks, personal reasons, journal/streak context, custom and
learned times, prior beats and engagement histories. Fake names include non-ASCII and surrogate
pairs to exercise Java/Swift UTF-16 hashing. Output records a hash of the inspected Kotlin source.

The Swift checks compare **exact beat and minute arrays**, run each input twice for determinism,
and assert budget, uniqueness, before-noon and 90-minute minimum spacing invariants. Additional
cases check invalid dates, leap day, genuine third-note reasons, journal/streak eligibility,
inactive/off behavior and invalid engagement counters. Copy/destination correctness and real
category preferences are not established by their fake harness equivalents.

The first differential run failed at fixture 61: the afternoon/evening choices were swapped.
The native `nextDouble` used a 26-bit multiplier where Java requires a 27-bit shift. Corrected
it before any delivery integration. The final unoptimized check passes all 1,600 cases:
`/tmp/orbitara-daily-loop-policy-checks.log`.

The production policy separately compiles under Swift 6 with the app's default `MainActor`
isolation. The optimized (`-O`) fixture run also passes all 1,600 exact comparisons and native
invariants: `/tmp/orbitara-daily-loop-policy-optimized-checks.log`. Android source hashes were
rechecked after the run. The host checks execute only the pure policy and temporary JVM code.

The generic iOS Simulator **Release SDK build passes**, with the new policy included in the
app's compilation, zero errors and no warnings attributed to the policy file. Log:
`/tmp/orbitara-daily-loop-policy-sdk-build.log`. This establishes SDK integration/compilation,
not delivery integration or device runtime behavior. No emulator was launched.

## Still required for the full port

1. The following [content pass](ios-daily-loop-content-2026-11-08.md) adds authored wording,
   privacy-aware candidates and typed destination values. Gather owned, bounded daily facts
   and engagement history from the existing native models;
   clear them at account changes/deletion. Build safe authored copy and exact supported routes,
   including sensitive-question filtering and lock-screen privacy. Preserve reading basis and
   existing feature/entitlement rules. Do not put private writing into reporting adapters.
2. Integrate frequency/category/time/quiet-hour controls and migrate existing morning/night
   choices explicitly. Existing opt-outs must not be silently re-enabled by a new planner.
3. Connect planning to the injected notification client with profile/account/preference leases,
   idempotent per-day state and stale async cleanup. Apply quiet hours, local-calendar/DST rules,
   foreground/visit suppression, expiry, prior delivery and account ownership before requesting
   delivery. A future date must not contain an invented cached daily reading.
4. Reconcile local and remote sources and their budgets. Android can decide at alarm fire time;
   iOS local notifications can be delivered by the system without running the app then. Confirm
   the supported native/server strategy rather than claiming a guaranteed global cap from a
   precomputed local plan. The current pure policy does not enforce actual delivery budgets.
5. Integrate opened/dismissed outcomes and safe deep links, then verify the adapter with fake
   clients and account/persistence/cancellation failures. Finally perform the owner's real-device
   permission, background, DST/time-zone, privacy and notification acceptance checks.

The broad DailyLoop checklist entry remains open. This planning foundation is not a declaration
that contextual iOS notifications are complete, and no recurring Codex automation was created.
