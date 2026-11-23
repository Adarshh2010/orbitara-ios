# Owned notification facts — 8 November 2026

The contextual notification port now has an injected `DailyLoopFactsProvider` and a live bridge
to existing native/shared app data. These prepare owned, dated snapshots for the planning and
content layers. The old reminder scheduler still does not call them: signals/preferences,
routing and delivery integration remain open. No real notification or recurring automation ran.

## Ownership and lifetime

The live capture requires a matching Firebase SDK/published identity, current profile/session,
no recovery/deletion/blocked credentials and no local admin presentation preview. Local-only
guest profiles remain valid when both SDK and publication are the local guest identity. Factory
creation only installs closures; it does not access Firebase or the profile until preparation.

Identity captures the owner, profile-session epoch, profile value, reading-basis preference,
remote-config revision and local time-zone identifier. Every chart suspension is followed by an
identity check **before** reading the later private/shared adapters. A local-data result also
carries an explicit owner stamp. Snapshots recheck identity on use; account/basis/profile/config/
time-zone changes, cancellation, local day rollover or clock reversal invalidate them. Invalid
timestamps cannot flow into integer age calculations. Snapshot validity does not depend on its
builder instance staying alive.

Only the local current day and following six days can be prepared. Day boundaries use an
explicit Gregorian calendar and the captured zone. A snapshot is invalid after its capture day
changes, including one prepared for a future day; it is not an indefinite cache of private facts.
Delivery code still needs its own request/permission/preference generation checks before adding
or retaining any system notification.

## Real source bridge

- **Reading basis:** the existing shared selection policy resolves Sun/Moon/Rising using the
  profile and awaited chart snapshot. It uses the same available-sign fallback behavior as Today.
- **Reading:** reads only the exact sign/date cache entry. The provider rejects a wrong sign/date
  or flagged general fallback and does not fetch/generate server copy. `DailyReading` now
  preserves `isGeneralGuidance` through decoding/encoding; old entries without the flag still
  decode. The change does not claim every older UI consumer now treats general guidance specially.
- **Chart stories:** confirmed Sun/Moon/Rising values come from the existing chart snapshot and
  real shared `SignReadings`. Missing charts/uncertain placements do not produce invented stories.
- **Library/curiosity:** the real shared weekday ruler, Sunday sign page and `Readables` catalogue
  supply the article. The authored question bank follows the current focus/topic/day choice.
- **Sky:** the public shared `tropicalLongitudeOf(name: "Moon", jd:)` export reaches the same
  underlying Moon calculation used on Android. Moon values are resolved at the actual render
  moment; ingress wording uses the incoming sign found across that local day's boundaries.
  Real `SkyTension` resolves the moment's hard aspects. A context eligibility pass calculates
  astronomy once rather than once for each of sixteen beats.
- **Events:** precise UTC event moments are converted to the captured local date; date-only
  catalogue events retain their authored date. Today/tomorrow use calendar boundaries.
- **Local context:** the owned saved person, actual streak and journal entry **dates** are read.
  No journal writing is copied. Recent-journal eligibility ages against the target day and
  rejects future-dated entries. Streak-loss wording is disabled while freezes/vacation protect it.
- **Practice:** only today's real owned practice may be resolved/cached through the existing
  practice store. Future dates never borrow today's choice. Preparing can use the existing chart
  cache/current-day practice cache; it is not a new private-question persistence mechanism.

The live bridge currently supplies no private recent-question/open-loop/engagement history or
invented last-open timestamp. Those require the following owned signals/storage stage. Forecast
inactivity is conservative for a future day; it does not claim alarm-time/global delivery caps.
Tarot and compatibility opportunities respect the existing remote feature flags.

## Verification and limits

- Optimized injected-source checks pass for owner/session/profile/basis/config/time-zone changes
  during chart loading, identity unavailability, cancellation and foreign local-data stamps.
  Stale completions do not reach later shared/private source adapters.
- Tests cover wrong-date/sign/general reading rejection, unknown chart suppression, incoming
  versus display-time Moon signs, day-end exclusion, past/horizon rejection, no future-day
  practice reuse, aging journal habits, future journal dates, malformed timestamps, capture-day
  expiry, clock reversal and builder-independent snapshot lifetime. New York's 23/25-hour DST
  days are checked with real Foundation calendar behavior. The real daily DTO's new/legacy JSON
  decoding is exercised. Log: `/tmp/orbitara-daily-loop-facts-final-checks.log`.
- The provider/domain sources compile under Swift 6 with the app's default MainActor isolation.
  Log: `/tmp/orbitara-daily-loop-facts-isolation.log`. Snapshot methods are explicitly MainActor,
  including host builds whose default isolation differs from the app.
- The live bridge is compiled against the actual iOS SDK and vendored shared framework. The
  injected host checks do not execute Firebase, the live bridge, actual ephemeris/library outputs,
  the notification center or app preferences. Their source adapters are deliberately fake.
- The final **Release SDK build passes**, with zero errors and no warnings attributed to the
  new fact-provider/bridge or changed daily DTO files. Both new files are in the app's actual
  compilation. Log: `/tmp/orbitara-daily-loop-facts-verified-sdk-build.log`. No emulator was used
  and no network/cloud account, provider configuration or store operation was performed.

## Next integration work

Add bounded protected per-account signal/history storage, privacy/frequency/category/time controls
and migration that preserves old opt-outs. Connect typed targets to native routing and the
notification client with permission/identity/preference leases, deduplication, expiry and cleanup.
Resolve local/remote delivery budgets and iOS background limitations explicitly. Then verify the
whole adapter with injected clients and leave the owner the requested real-device/manual checks.
The broad DailyLoop acceptance item remains open; these source/SDK checks do not accept delivery.
