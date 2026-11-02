# Logout failure handling — 30 October 2026

## Reproduction and cause

The normal Profile logout called `endSession` first. That method cleared the local profile,
journal and account files, then ignored any error from Firebase's `signOut()`. The resolved
Firebase Auth implementation can throw when removing its Keychain session; on that failure it
retains the current user. Thus local data could disappear even though the account remained
signed in. This is a source-confirmed failure path, not a failure induced in a real account.

## Change

Normal logout now uses `AccountSignOutFlow`: capture and check the requested account, remove
the Firebase credential, confirm there is no current SDK account, then run existing local
cleanup. It performs no suspension between these steps. A failed credential removal leaves
local data and device registrations alone. Profile presents a native error alert explaining
that the account remains open and the reader can try again. Changed-account requests return
an error without clearing the new reader's data.

The resolved Auth source documents an asynchronous main-thread listener and performs Keychain
removal before replacing its current user. The app's synchronous cleanup therefore runs before
the listener can publish a later state to the main actor. The successful cleanup still cancels
pending push/local reminders and clears router, widgets and account-bound stores.

This changes ordinary logout's server-token cleanup opportunity: Firebase credentials have
already been removed, so the optional authenticated Firestore transaction will normally be
skipped. Messaging revocation and the persistent registration barrier remain in place. A stale
invalid server token can remain until backend pruning; this is not a guarantee that the cloud
field is deleted at logout. Another device's replacement token is preserved.

Account deletion remains separate: after confirmed permanent deletion, local erasure must
proceed even if removing a cached SDK credential fails. Its best-effort `signOut()` now lives
explicitly in the deletion-completion callback. Deletion's fixed-account/receipt checks are
unchanged. This pass does not audit every federated-signup rejection or deleted-credential
restoration scenario.

## Verification

- `bash scripts/check-account-sign-out.sh` passed against the production coordinator with
  injected credentials/cleanup. It checks Keychain failure, retry, credential-before-data
  ordering, duplicate attempts, changed accounts and a gateway retaining its credential.
- `bash scripts/check-account-deletion.sh` passed. Its backend host fixture was
  updated for the existing App Check dependency, using fake tokens and intercepted HTTP only;
  a new assertion covers an account switch during App Check lookup.
- Generic app/widget build passed (`BUILD SUCCEEDED` in
  `/tmp/orbitara-account-sign-out-build.log`).

Logs: `/tmp/orbitara-account-sign-out-checks.log`,
`/tmp/orbitara-account-sign-out-deletion-regression.log`,
`/tmp/orbitara-account-sign-out-build.log`.

## Manual acceptance

Verify successful Profile logout and the native alert presentation on an injected/controlled
Keychain failure. Confirm failed logout retains the profile/journal and permits retry; successful
logout clears app-local state and prevents old notification callbacks from registering. Check
account deletion separately on dedicated test accounts, including a backend-confirmed identity
deletion. Device/SDK/cloud timing remains unverified here.

No emulator, real account, actual Keychain mutation, cloud request, notification, purchase,
trial offer, domain change or automation was used. Existing broader release acceptance remains
open.
