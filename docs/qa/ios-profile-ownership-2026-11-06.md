# Profile ownership and recovery — 6 November 2026

## Change

The old local profile was an unowned `UserProfile` value. An isolated reproduction using
temporary preferences printed `Previous profile visible after A to B: true`. The native store
now persists a schema-versioned owner/profile envelope. Its getter immediately hides a profile
whose owner differs from the published account, and session epochs reject old saves/restores
even after an A → B → A round trip.

Auth publishes an immutable UID/guest snapshot and applies the profile transition synchronously.
Credential success returns a session receipt checked by the login flow. Only verified new-account
creation may adopt a guest profile/draft; a private account cannot donate its profile to another
account. Rejected or incomplete signup leaves recovery explicit. Clearing local state invalidates
the active authentication attempt and all old profile receipts.

Recovery is shared between the root and login sheet, coalesces concurrent reads, and keeps retry
available when a sheet disappears. Cloud reads recheck the expected UID/session after awaits;
queued profile backups check their owner, session and profile before starting. Onboarding drafts
are owner scoped. A guest signup retains its current journey; private account transitions reset
that journey. Malformed/future local records are preserved until explicit reset or recovery.

## Verification

- `bash scripts/check-profile-ownership.sh` passed with actual store/coordinator/draft types,
  fake identities/transport and temporary preferences. Cases cover one-time legacy migration,
  restart, immediate A/B isolation, A/B/A stale receipts, coalesced and late restores, failure,
  retry, missing profiles, interrupted reads, verified/rejected guest signup, same-UID anonymous
  linking, private-profile non-transfer, onboarding journey changes, canceled auth attempts,
  scoped drafts, and malformed/future-record preservation.
- `bash scripts/check-profile-edits.sh` passed: merging, immutable birth details, concurrent
  edits, cleared/stale accounts and rejecting an old owner's queued backup.
- `bash scripts/check-profile-portraits.sh` passed, including all 14 bundled portrait IDs.
- `bash scripts/check-account-sign-out.sh` passed credential-failure, retry, ordering and
  account-change fixtures.
- `bash scripts/check-account-deletion.sh` passed account-deletion and intercepted backend
  identity fixtures. No actual account was deleted or used.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0) in
  `/tmp/orbitara-profile-ownership-sdk-build.log`. Existing Separator asset-name, Firebase token
  deprecation and ChartReveal actor-isolation warnings remain; this is not a warning-free claim.

This pass changes native account/profile behavior. The SDK build uses the previously verified
bundled shared framework revision `d3d3d84a74ff7a061ca200d73fb2b008daf8f0fd124580b84302f5d2261dc6eb`.
The Android shared source now fingerprints as
`11ccd7223a57e53fa426596c64ccd1e6d93d346c128f470b332320fac9f25837`;
the subsequent [Today alignment pass](ios-today-alignment-2026-11-06.md) records their integration
and the refreshed framework's verification.

Logs: `/tmp/orbitara-profile-ownership-final-checks.log`,
`/tmp/orbitara-profile-owner-edit-final.log`, `/tmp/orbitara-profile-owner-portrait-final.log`,
`/tmp/orbitara-profile-account-signout.log`, `/tmp/orbitara-profile-account-deletion.log`,
`/tmp/orbitara-profile-ownership-sdk-build.log`.

## Limits and manual acceptance

The legacy bare profile has no historical ownership proof. Migration claims it once for the
session present at migration; it cannot recover an owner that was never recorded. Firebase
requests already issued cannot be recalled by these guards. The host fixtures establish the
local model and recovery rules, not actual provider/Firebase delivery or cancellation behavior.

Manually verify email/Apple/Google login and signup, anonymous linking, existing-account signup
rejection, offline restore/retry, no-cloud-profile onboarding, interrupted signup, restart,
A/B/A switching, logout and deletion using dedicated accounts. Check both themes, large text,
VoiceOver, back/dismissal behavior and that another account's chart/draft never flashes.

No emulator was booted or controlled. Tools did not contact a live cloud/account, send reset
email or analytics, make purchases, deploy, change domains or schedule recurring work. No
acceptance checkbox is ticked from these host checks or compilation alone.
