# Push logout and account-transfer cleanup — 30 October 2026

## Implemented

Logout, deletion-session cleanup and UID changes now cancel pending token uploads, turn off
Firebase Messaging automatic initialization, unregister this app from APNs, clear delivered
app notifications and cancel planned local reminders before publishing the new session.
Both Firebase's Auth listener and the successful sign-in path use the same identity-transition
method, so either callback order applies cleanup once. Linking an anonymous account without
changing its UID retains the same identity.

A persistent cleanup flag blocks the next token lookup/upload/APNs activation until Messaging
revocation succeeds. Cleanup waits for any tracked token lookup already in flight. Concurrent
cleanup requests share the same SDK operation. Failure keeps the flag set; the next permitted
foreground/notification-setting reconciliation retries. The app remains usable while push is
blocked. No retry timer or Codex schedule is added. Cleanup does not get cancelled just because
the initiating view disappears.

A hashed last-registered-owner stamp is saved only after an upload completes for the same live
account and generation. Startup compares it with the restored account; a missing/mismatched
stamp forces cleanup before registration. This covers an account change interrupted by process
termination. Logout removes that stamp. The new persisted values are a Boolean and a hash;
raw registration tokens are kept in memory only by this app code.

The resolved SDK's `fcmToken` getter can request a token when none exists. Cleanup therefore
uses the last token already observed by the app instead of that getter. Delegate callbacks
capture their generation on the SDK's main-queue callback, with a fresh-lookup fallback for a
future off-main callback. Late supplied tokens are rejected/replaced. The SDK's public
`deleteData(completion:)` revokes Messaging registrations/check-in state, including the
no-existing-token case, without deleting the Firebase Auth account or Installations ID.
Automatic FCM initialization is off in the plist; it is enabled only for an authorized,
matching signed-in account after cleanup. First permission grants reconcile immediately.

The old user's server token is removed only in a transaction whose current field still equals
the device token already known to this app. A field replaced by another device is preserved.
This server cleanup is best effort: signing out/offline conditions may deny or interrupt the
transaction. SDK revocation/APNs unregistration and the durable barrier provide the client
cleanup; a stale invalid server field may remain until backend delivery pruning. The existing
single-token-per-account server schema is unchanged.

The [following logout fix](ios-sign-out-2026-10-30.md) now removes Firebase credentials before
ordinary logout's local cleanup, so that optional authenticated server transaction will normally
be skipped on that path. SDK revocation and the durable barrier still apply; the server field
may remain for delivery pruning. This ordering preserves local data when Keychain logout fails.

Foreground remote presentation/taps are suppressed while signed out or cleanup is pending.
Already delivered/in-flight Apple notifications cannot be promised recall by this code; live
OS behavior still needs device acceptance.

## Local reminders

The actual seven-day reminder scheduler now retains an account/profile/plan ticket across each
await. Logout cancels its generation. IDs include a hashed owner and unique plan ID, so a late
old add can remove only its own request, and a late pending-list response cannot clear a newer
account's reminders. Stale profile views return before affecting the current plan. Slot times,
defaults, authored content and seven-day planning stay unchanged. The night ID prefix still
routes to Journal. A system client wraps UserNotifications; tests inject a fake client before
any center operation.

## Verification

- `bash scripts/check-push-lifecycle.sh` passed against the real lifecycle/registration models.
  Injected SDK calls cover persisted failure/relaunch state, offline retry, lookup-before-delete
  ordering, coalescing, idempotent activation, stale delegate replacement and an account change
  during cleanup. No real registration, deletion or network call is made.
- `bash scripts/check-daily-reminders.sh` passed against the real scheduler with SDK content
  objects and fake delivery: plan replacement, late adds/pending-list callbacks, account changes,
  stale views, permission denial and cancellation. No system notification is scheduled/removed.
- `bash scripts/check-push.sh` passed with the current backend template fixtures and actual
  native routing/registration model. Existing draft-only routing and callback guards remain.
- The first generic app/widget build passed against real Firebase/UIKit/UserNotifications SDKs.
  The final build covering shared Auth transition handling and startup owner-stamp protection
  also passed: `/tmp/orbitara-push-revocation-final-build.log` (`BUILD SUCCEEDED`).
- The resolved SDK source was inspected for callback queue, token-getter behavior and no-token
  revocation behavior. Compatibility token-mode API deprecation remains intentional while the
  backend expects registration tokens. No backend, rules, provider credentials or deployment
  change is made by this continuation.

Logs: `/tmp/orbitara-push-lifecycle-checks.log`, `/tmp/orbitara-daily-reminder-checks.log`,
`/tmp/orbitara-push-revocation-regression.log`, `/tmp/orbitara-push-revocation-build.log` and
`/tmp/orbitara-push-revocation-final-build.log`.

## Manual acceptance still required

On a signed installation with configured APNs, test first install/first permission grant,
anonymous signup linking, sign-in/sign-out and direct account changes. Repeat logout offline,
relaunch with cleanup pending, then regain connectivity and return to the foreground. Verify a
new owner is not registered while revocation fails, and that normal registration resumes after
success. Interrupt sign-in/cleanup with process termination and verify the owner-stamp check.
Check late APNs/token callbacks, denied permission and SDK revocation without a cached token.

Using dedicated test accounts/devices, check the conditional server-token transaction when a
second device has replaced the field; it must preserve that device. Inspect behavior when Auth
has already changed and the old-user transaction is denied. Confirm local reminders and
notification-center entries are cleared at logout, that a new account's plan survives late old
callbacks, and that night reminders still open Journal.

These SDK/cloud/OS timing checks were not executed. The prior Apple alert backend source change
is still undeployed. Remote activity delivery, notification analytics and full device/release
acceptance remain open. Emulator work stays cancelled. No real account, notification, cloud
write, payment, trial offer or scheduled automation was used by verification, and no broad
acceptance boxes were ticked.
