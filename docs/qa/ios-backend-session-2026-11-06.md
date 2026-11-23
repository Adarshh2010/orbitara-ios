# Backend identity and token binding — 6 November 2026

## Reproduced gap

The old sender checked the app's published account key before/after constructing headers, but
the token lookup used Firebase's current SDK user independently. An isolated reproduction with
different fake SDK/published identities printed:
`Published reader body sent with a different SDK reader's token: true`.
All HTTP was intercepted at an invalid fixture hostname; no real token/account was used.

## Native change

`AuthSessionProof` binds SDK/published identity, anonymous/signed role and the profile session
epoch. `AuthTokenIssuer` checks that proof before/after token lookup and its bounded retry.
Receipts are memory-only; token text is not persisted or logged. Auth reconciles a lagging SDK
identity and rejects the old attempt instead of silently borrowing the next account's token.
Queued listener values that differ from Firebase's current user are ignored instead of
publishing an older account over the latest snapshot.

The sender requires a token receipt, checks it around normal/limited-use App Check, binds
`x-client-id` to the receipt UID, and rechecks before send/after response. A 401 refresh uses
the original proof and frozen encoded body. Changed sessions return no response/measurement
for the new account. Cancellation stops work before the next boundary. Invalid JSON is checked
before Foundation encoding; a NaN fixture exposed an Objective-C exception that `try?` alone
could not contain.

Guest creation is coalesced. Email, Google and Apple credential changes wait for an already-
issued anonymous creation before mutating Firebase. A canceled requester does not cancel the
shared SDK operation; canceled callers cannot use its result to send a request. Actual guest
publication uses the SDK's current user, not a stale completion object.

Streak restore/check-in now supply their captured owner explicitly; a queued check-in also
checks its owner/generation before starting. ClientID moved to its own native file so tests
can provide installation IDs without touching real preferences.

## Configuration and deletion semantics

The existing backend `src/admin/public.js` serves public `/app-config` defaults and optional
UID-targeted flags/paywall variants. Fresh installs now read defaults without creating an Auth
user. Existing coherent users retain their token and targeted configuration. Token failure or
an SDK/publication mismatch keeps the last good config rather than silently substituting
public defaults. Public and authenticated reads retain App Check and client/time-zone headers.

Only a typed `DELETE /account-data` success confirming both `success` and `authDeleted` may
return after the SDK user disappears, provided no different signed account is present. That
preserves the existing deletion coordinator's server-erasure completion path. Other late
responses and unconfirmed deletion responses are rejected; a new account cannot be borrowed.

## Verification

- `bash scripts/check-auth-tokens.sh` passed the production issuer with fake identities/tokens:
  normal/forced lookup, failed/empty tokens, retry-delay epoch changes, SDK-role mismatch,
  cancellation, malformed proofs, shared guest creation and credential-wait ordering.
  Log: `/tmp/orbitara-auth-token-proof-checks.log`.
- `bash scripts/check-account-deletion.sh` passed its deletion coordinator tests and the real
  issuer/sender with fake SDK and intercepted HTTP. Cases include separate SDK/published
  identities, A/B/A epochs, normal/limited App Check races, no token, cancellation, exact
  nonempty body bytes across 401, late responses/metrics, invalid JSON, public config without
  Auth, retained UID-targeted config, unavailable-token retention, guest receipts, and confirmed
  erasure before/after SDK sign-out. Log: `/tmp/orbitara-backend-session-verified-final.log`.
- `bash scripts/check-remote-config.sh` passed existing cache/coalescing/account/maintenance
  model checks. Log: `/tmp/orbitara-backend-config-checks.log`.
- `bash scripts/check-streak.sh` passed existing daily/freeze/recovery/vacation/grant/account
  fixtures. Log: `/tmp/orbitara-backend-streak-checks.log`.
- The test factory's lazy initializer hit a Swift concurrency diagnostic; the factory now
  initializes in its actor-isolated getter. A malformed-body test then exposed the Foundation
  exception above, fixed with explicit JSON validation rather than removing the case.
- Initial generic app/widget SDK build passed. Source inspection then found the ownership
  migration had introduced an early Auth read from `OrbitaraApp`'s default profile-state
  initializer, before `FirebaseApp.configure()`. App State initialization is now explicit after
  App Check installation and Firebase configuration. The installed Firebase Auth source
  explicitly rejects using default Auth before configuration; its listener documentation also
  confirms callbacks are asynchronous. The startup-order follow-up SDK build passed in
  `/tmp/orbitara-backend-session-startup-sdk-build.log`. Cold-launch runtime acceptance remains
  manual. The final app/widget SDK build including stale-listener rejection passed
  (`BUILD SUCCEEDED`, exit 0) in `/tmp/orbitara-backend-session-final-sdk-build.log`.
  Existing Separator asset-name and Firebase token deprecation warnings remain. Bundled/source
  shared revision still matched:
  `63530b233013fe0fc862f9e781ecc181c9648ba5e4e2cfb92aebcb17dec24942`.

## Remaining acceptance

Use dedicated accounts for real Firebase listener/token ordering, anonymous initialization
overlapping email/Google/Apple login/signup, canceled permission/provider UI, app foreground/
background, expired tokens/401, App Check failures and account deletion. Check public versus
UID-targeted flags/variants, legacy server deletion receipts, and SDK/Keychain sign-out failure.

These checks establish the native policy/sender against controlled boundaries, not actual
provider delivery. Coherent SDK identity alone is not proof that a cached credential still
represents a live server Auth user. The follow-on [cached sign-in restoration pass](ios-credential-restoration-2026-11-06.md)
adds a persistent erasure barrier and native recovery page, including when SDK sign-out fails.
Real SDK/Keychain/provider lifecycle acceptance remains manual.

No emulator, live API, real account/token, production preferences/journal, cloud write,
analytics, purchase, notification, domain, deployment or recurring automation was used by
verification tools. Manual SDK/service acceptance remains open; no checklist box was ticked.
