# Notification reporting — 30 October 2026

## Android reference and native behavior

Current Android `MainActivity.handleNotificationAttribution`, `AnalyticsManager`,
`NotificationAnalytics` and `OpsTelemetry` record notification opens, received callbacks and
slot changes. iOS now adds the observations its native notification delegate can actually
provide through the existing optional usage-reporting pipeline:

- `willPresent`: `notification_received` for a permitted foreground notification.
- Default tap: `notification_opened` after the same account/revocation guards and native router
  handoff. Question payloads remain drafts. Dismiss/custom actions do not become opens.
- An explicit Morning reading/Night reflection switch change: Firebase's
  `notification_slot_toggled`, with fixed slot and enabled state. Initial rendering and assigning
  the same value do not record a toggle. The backend does not accept that event name, so no
  unsupported ops event is queued for a switch change.

Scheduling a local notification is not reported as a delivery. iOS can display a background
notification without running this delegate; this pass does not invent background receipt or
dismissal events. An open does not synthesize a client receipt. The existing backend campaign
hook independently infers delivered from opened and makes campaign counters idempotent.

## Privacy and lifecycle

`NotificationAttribution` strips title, body, question, URL and other arbitrary payload fields.
The reporting boundary retains fixed source/slot categories. Only `type=campaign` may carry a
campaign identifier, and only the current Control Center generator's exact `cmp_` plus twelve
lowercase letters format is accepted. This identifier goes to the existing ops campaign hook;
it is not attached to the Firebase event. Camel/snake campaign aliases are supported. Unknown
or legacy identifiers are omitted while the generic interaction can still be counted. Admin
`campaign_test` payloads are excluded from reporting, without changing navigation.

FCM message IDs (falling back to the native request identifier) are bounded, hashed and kept
only in a 256-entry process-local duplicate ledger. Receipt/open observations are independent.
The ledger is cleared on account/usage-setting changes and local session cleanup; it is not a
persistent delivery history. Duplicate suppression across process launches is not promised.

The actual `TelemetryStore` enforces its current usage setting and originating-account guard
before accepting a receipt or open. Disabled reporting saves neither the event nor its receipt
identity. Opt-out clears queued usage records. Existing protected, bounded per-account queues,
retry/rate limits and no-recursion transport remain in use. Usage settings now mention
notification interactions. No raw notification text, message identity or registration token is
written to reporting storage.

## Verification

- `bash scripts/check-telemetry.sh` passed: actual production factories, attribution, ledger,
  queue and store; opt-out, duplicate kinds, eviction, owner changes, malformed/private metadata,
  message aliases and campaign queue round-trip. Current backend `parseBody` accepted all 72
  event fixtures in two batches and preserved validated campaign IDs. The check also verifies
  the server's real `newId("cmp")` shape. Crash-symbol upload guards used a fake SDK only.
- `bash scripts/check-push.sh` passed: actual draft-only routing, native reminder destinations,
  payload aliases, account/permission/token generation guards and cancellation remain covered.
- Generic app/widget build passed (`BUILD SUCCEEDED` in
  `/tmp/orbitara-notification-telemetry-build.log`).
- Whitespace checks passed for edited/new sources and scripts.

Logs: `/tmp/orbitara-notification-telemetry-checks.log`,
`/tmp/orbitara-notification-telemetry-final-checks.log` (final contract checks),
`/tmp/orbitara-notification-telemetry-push-regression.log`,
`/tmp/orbitara-notification-telemetry-build.log`.

## Remaining acceptance

On a configured signed device, verify foreground receipt/default-tap/open destinations, local
morning/night taps, actual switch changes and usage opt-out. Check a real Control Center campaign
on dedicated test accounts for its existing receipt/open hook and confirm test campaigns do not
pollute reports. Verify cold-launch timing and session transitions. Metrics remain observations
available to the app, not a complete measure of OS background delivery or banners seen.

No emulator, actual notification, analytics send, account change, purchase, trial, domain change,
schedule or production operation was performed by verification. This pass changes iOS code and
host checks only; the earlier backend Apple-alert changes are still undeployed. Remote Live
Activity delivery and broader accessibility/release acceptance remain open. No acceptance boxes
were ticked from these checks.
