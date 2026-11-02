# Live Activities continuation — 27 October 2026

Emulator work remains cancelled. This pass implements local Moon/event Live Activities and builds both app/widget code. Real ActivityKit presentation, system delivery and device accessibility acceptance remain with the owner.

## Implemented

- Today's Moon card has an explicit **Follow on Lock Screen** / **Stop Live Activity** control. Event detail pages have the same control, plus the catalogue's local peak/start/end clock values where those UTC instants are known. Profile → Preferences → Live Activities lists the followed updates and lets the owner stop them.
- The existing widget extension now has a Lock Screen card and compact, minimal and expanded Dynamic Island presentations. It shares the exact attributes/payload definitions with the app, the existing widget palette and semantic system typography.
- A timed event can be started within eight hours of its start or while its window remains open. Multi-day retrogrades show their actual ending date; they do not become a multi-week activity. Meteor showers retain their authored peak-night dates and explicitly say that an exact peak time is unavailable. No midnight is invented as a meteor peak.
- Moon phase, illumination and tropical sign come from the existing shared Moon engine. A rise/set countdown is offered only with valid saved coordinates and a calculated crossing inside the watch. The next local day's crossing is considered when necessary. Without coordinates, the activity says that the horizon is unavailable and shows the global phase facts only. Real zero coordinates remain valid.
- Moonrise/set calculations now retain their UTC instants before formatting their existing local clock values. This preserves the engine's rounded-minute precision and distinguishes repeated daylight-saving clock times. The event catalogue retains its authored UTC instants too; its date getters now follow a changed phone time zone without a process restart. Date-only meteor nights retain their authored dates.
- Countdown clocks use calculated instants. Every card shows its snapshot update time. Stale cards replace countdowns with the event's clock time and a refresh cue; compact/minimal island presentations also indicate refresh. Older snapshot text is not represented as a newly fetched reading.

## Lifecycle and privacy

Opening a screen, opening a link, cold launch and foreground reconciliation never start a new activity. Starts require an explicit button, foreground app, system authorization and matching account/context. Duplicate starts share the pending operation; the app allows at most two followed sky updates.

The app observes ActivityKit authorization/activity state changes, refreshes existing activities on foreground entry and significant clock changes, and reconciles them every five minutes while active. Opening a recognized app link also refreshes existing activities. Dismissed or expired updates are not automatically restarted.

This is a local ActivityKit integration with `pushType: nil`. It does not claim periodic background execution, scheduled custom-deadline removal, server push or continuously recalculated Moon facts while the app is closed. Logical event/watch expiry is reconciled when the app runs. iOS controls stale/ended-card retention and its own activity lifetime. Remote refresh/end delivery remains part of future APNs/server work. See [Apple's Live Activity lifecycle and stale-content guidance](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities).

Logout/deletion invalidates pending work synchronously and captures the old activity IDs before asynchronous cleanup. Cleanup cannot stop a newly created activity, even on a quick return to the same account. Foreground updates reject old accounts, changed coordinates/time zones and cancelled jobs. Revoking system authorization clears the app's followed list and ends the old records.

Payloads contain public sky facts, timestamps, a time-zone identifier, target ID and a hashed account ownership tag. They contain no profile name, birth date/time, coordinates, question, journal entry, palm photo, Firebase UID or token. The UI explains that horizon times use saved birth-place coordinates and this phone's clock; it does not label the birth place as the phone's current location.

Activity links only navigate to Moon or an existing catalogue event. The new event route rejects extra/duplicate query fields, paths and malformed IDs. Recognized external links clear any pending automatic Ask submission; a question link still fills a draft. A successful activity start can emit the existing categorical usage event; SDK start failures can emit a fixed nonfatal code under the user's existing reporting choices. Neither reporting path receives the activity payload.

## Verification

- Full shared JVM suite: **96 tests, zero failures/errors/skips**. New cases preserve Android's Moon clock/phase values across 64 combinations of four zones, DST-boundary dates and polar/equatorial latitudes; check exact-event UTC countdowns, missing horizon, multi-day windows, peak-night honesty, all 82 catalogue events/types and changed system time zones.
- `bash scripts/check-sky-live.sh`: **112 real shared snapshots** decode and satisfy native timing, target, payload-size, privacy-field and app-link bounds. Injected native clients check explicit starts, authorization/foreground gates, duplicate taps, the two-activity limit, refresh, OS dismissal, retry, expiry, cancellation, account/location/time-zone changes and delayed cleanup. Combined real attributes/content stay below 4 KB. These are model/client fakes, not real ActivityKit execution.
- `bash scripts/check-app-links.sh`: parser and actual router checks pass for activity destinations, route replacement, invalid inputs, draft-only questions and existing invite capture.
- `bash scripts/check-chart.sh`: real shared chart/model regressions pass after the engine change.
- `bash scripts/check-telemetry.sh`: reporting regressions and all **56** current backend event fixtures pass, including the new categorical feature use. All HTTP parsing and SDK reporting adapters are local/fake; no events or crash symbols were uploaded.
- Both app and widget compile against the real ActivityKit/WidgetKit SDK. The final framework revision is bundled with the app. No simulator/emulator was booted, installed, launched or controlled, and no real activity was requested.
- Five SwiftUI component host renders fit a 160-point height budget at 320/393-point widths. The stale peak layout was visually reviewed and corrected to show a clock time instead of a finished countdown. macOS host rendering does not reproduce iOS Dynamic Type, Dynamic Island layout or ActivityKit lifecycle; its requested accessibility-size environment rendered with unchanged host font metrics and is **not** a large-text acceptance result.

Selected host fixture proofs: [Moon](previews/live-activities-2026-10-27/moon.png), [stale peak](previews/live-activities-2026-10-27/stale-peak.png), [date-only meteor night](previews/live-activities-2026-10-27/meteor-night.png). These use fixed test fixtures, not current live observations.

Logs: `/tmp/orbitara-sky-live-final-shared.log`, `/tmp/orbitara-sky-live-native.log`, `/tmp/orbitara-sky-live-links.log`, `/tmp/orbitara-sky-live-chart-regression.log`, `/tmp/orbitara-sky-live-telemetry-regression.log`, `/tmp/orbitara-sky-live-render.log`, `/tmp/orbitara-sky-live-final-core.log` and `/tmp/orbitara-sky-live-final-ios-build.log`.

## Owner's manual checks

1. On a signed test installation, start the Moon activity explicitly. Check Lock Screen and every island presentation, opening the Moon page, stopping it and dismissing it in the system. Relaunching must not restart a dismissed update.
2. Test coordinates present/missing/zero, a crossing near midnight and a DST change. Compare the countdown clock to the Moon card's saved-horizon rise/set value. Check the update-time label, stale cue, permission denial/revocation, foreground refresh and expired-watch cleanup. No location permission or current-location tracking is added by this feature.
3. Open a timed event within eight hours, a long retrograde window, a meteor night, a far-future event and an expired event. Check the stated eligibility, real local peak/start/end clocks and date-only wording. Meteor cards must have no invented precise peak countdown.
4. Start two updates, attempt a third, stop one and retry. Switch test accounts and edit the saved place/time zone during preparation/refresh. Old records must disappear without affecting the next account. Actual logout/deletion and account switching were not executed here.
5. Leave the app closed through stale/event deadlines and test iOS retention, then reopen. The feature must not imply that snapshot facts were refreshed in the background. Verify the real SDK's state/authorization observers; the host tests cover the client contract, not OS callback delivery.
6. Check every iPhone size, maximum Dynamic Type, VoiceOver, Reduce Motion, Display Zoom and island truncation on device. Verify the existing Today/Moon widgets after the palette extraction. Those runtime/visual checks remain open.

## Remaining

Admin tools, remaining analytics event coverage, APNs/App Attest and remote activity delivery, full accessibility/performance checks, store/provider/signing configuration and broader release acceptance remain unfinished. No production configuration or deployment was changed. Domain/sender work remains with the owner. The broad Live Activity acceptance box stays open until device verification; checklist acceptance remains 46/78 (59%) and does not measure code written.
