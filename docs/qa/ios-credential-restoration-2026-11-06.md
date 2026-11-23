# Cached sign-in after deletion — 6 November 2026

## Gap and behavior

Confirmed deletion intentionally clears local account data even if Firebase's subsequent
Keychain sign-out throws. Previously a cached SDK user could then become the published account
again, including on the next launch. Token/session coherence does not by itself establish
that this cached user still exists on the server.

`CredentialRestoreGuard` now requires a durable pending marker before a deletion request may
begin. Confirmed erasure immediately blocks the requested identity; a failed confirmation
write leaves the earlier pending marker on disk. A failed deletion remains retryable in the
current session, but an ambiguous pending outcome cannot automatically restore after restart.

The live persistence adapter stores only SHA-256 UID keys and pending/deleted state in a
dedicated device-only, nonsynchronizing Keychain item. It uses the same
`AfterFirstUnlockThisDeviceOnly` accessibility as the installed Firebase cached-auth writer,
and a distinct service/account from Firebase. This avoids tying the marker's lifetime to
app-container files while the cached credential can survive app removal. Read/update/add
operations are injected for tests. No production Keychain calls are made by host checks.
The live reader rejects a locked/prewarmed launch instead of interpreting an iOS
item-not-found response as an absent marker while protected data is unavailable.

Auth publication, backend token proofs and the authentication mirror respect this barrier.
Queued SDK callbacks and token refreshes cannot clear it. Only an uncanceled, still-current
successful email/Google/Apple credential exchange can admit that identity. It removes only
that identity's marker. If persistence is temporarily unavailable, the fresh exchange admits
the current process; the unchanged marker conservatively requires login after restart.
Corrupt, oversized or newer-schema metadata is preserved and blocks automatic restoration.

The root displays a native recovery page with login, new-profile and unreadable-record retry
actions. Starting a new profile tries SDK sign-out; if it fails the cached credential remains
blocked and cannot authorize requests. Old widget/live content is cleared only while the
blocked identity is still the SDK identity and the visible account is local. This also runs
when maintenance covers the recovery screen. A signed-out deletion still awaiting its reply
shows progress, preventing a new guest draft from being started before old-account cleanup.
The existing deletion sheet stays mounted during ordinary signed-in deletion, preserving its
retry/recent-login error state.

## Evidence

- `bash scripts/check-credential-restore.sh` passed the production guard and persistence
  adapter using fake storage/Keychain operations only. Covers pending restart, confirmed
  deletion, listener A/B/A transitions, per-account fresh admission, initial/confirmation/
  fresh-write failure, corrupt/future/oversized records, unavailable reads and Keychain
  read/update/add/duplicate/error semantics. Log: `/tmp/orbitara-credential-restore-checks.log`.
- `bash scripts/check-profile-ownership.sh` passed, including current versus invalidated
  authentication-attempt checks used before admitting a fresh credential.
  Log: `/tmp/orbitara-credential-profile-checks.log`.
- `bash scripts/check-account-deletion.sh` passed the deletion coordinator and production
  sender/issuer with fake SDK state and intercepted HTTP, including new-account protection
  and typed erasure after SDK sign-out. Log: `/tmp/orbitara-credential-deletion-checks.log`.
- `bash scripts/check-auth-tokens.sh` passed token/session and guest-creation regressions.
  Log: `/tmp/orbitara-credential-token-checks.log`.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0) in
  `/tmp/orbitara-credential-restore-sdk-build.log`. All four new production files and the
  native recovery view compiled in the app target. Existing Separator asset-name and
  Firebase token deprecation warnings remain.

## Remaining acceptance and limits

Manually test dedicated accounts with real Firebase listener ordering, successful/failed
SDK Keychain cleanup, relaunch after pending and confirmed erasure, protected-data unlock,
provider cancellation and fresh login, and recovery-sheet presentation/dismissal. Confirm
widget/Live Activity erasure and that a different signed account remains untouched. A real
uninstall/reinstall Keychain-lifetime test remains manual; host reconstruction proves only
the adapter/model behavior with retained injected bytes.

This is a restoration barrier, not a distributed deletion transaction. Already-issued
Firestore/HTTP writes cannot be recalled. Journal suspension remains process-local, and an
ambiguous failed deletion may continue the current session until sign-out/restart; writer
and server-side erasure sequencing still need dedicated live-service acceptance. An
unreadable metadata record is never replaced with an empty record; if it cannot be reread,
preparing another deletion fails before remote erasure rather than dropping other barriers.

No emulator, real credential/Keychain, live API/account deletion, production preferences,
cloud/configuration, store, domain, deployment or recurring automation was touched by the
verification tools. Acceptance checklist boxes remain unchanged.
