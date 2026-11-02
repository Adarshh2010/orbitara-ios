# Versioned Journal cloud sync and current Android content — 31 October 2026

## Implemented

iOS now uses Android's current `JournalCloudSync` protocol for finished entries, alongside the
older compatible whole-journal backup. A local entry save/delete and its immutable operation ID
commit in the same protected file replacement. Drafts never become upload operations. Exact
acknowledgements remove only the uploaded revision; a later local edit stays queued. Pending
operations, migration state, acknowledgements and nanosecond checkpoints survive reopening and
logout in their account-bound file. Version-one local envelopes remain readable and upgrade to
the version-two envelope before new writes.

The native Firestore adapter:

- Stores UTF-16-safe text chunks under the hashed entry's immutable revision, twenty chunks per
  batch, using the same 50,000-unit chunk boundary as Android.
- Publishes revision/head metadata in one transaction. Replay does not rewind a head. An old
  migration can supersede a legacy snapshot, but cannot replace an app-created head/tombstone.
- Reads canonical heads ordered by timestamp and document ID, continuing pages of 100 and using
  an inclusive timestamp checkpoint so tied updates are not skipped.
- Reads the exact named revision, verifies the complete UTF-8 SHA-256 and single-entry identity,
  and rejects malformed metadata, missing chunks, invalid dates or mismatched content. No current
  date is invented for a damaged payload. Checkpoints advance only after the complete pull.
- Keeps local pending edits ahead of a download that arrives while those edits are waiting to
  upload. Cloud deletion retains an unfinished edit as a visible Recover an unfinished edit
  action, with explicit Save as a new page recovery instead of silent resurrection.

Pure publication/chunk rules live in `JournalSyncPolicy` in the shared Kotlin core, with parity
tests against Android's actual `JournalMutation.kt`. Native transports own Firebase/CryptoKit
and platform lifecycle. The Swift transaction calls the shared policy on every SDK retry.

## Lifecycle and native UI

Saves, foreground opening and explicit Journal retry/pull-to-refresh request reconciliation.
Requests coalesce while a pass is running; new local work requests another pass. The coordinator
yields while draining large queues and retains unfinished work when its foreground budget ends.
There is no recurring timer or background-job guarantee. The current native implementation does
not duplicate Android's fifteen-minute WorkManager job. Closing the app can leave operations for
the next foreground/manual reconciliation; local finished entries and drafts remain available.

Account/session changes invalidate a thread-safe lease and cancel follow-on work. Delayed
responses cannot acknowledge another session's operations, including A → B → A. SDK requests
already in flight cannot be promised recall; paths remain bound to the originating account,
and subsequent chunks/transactions/local application check the lease and current identity.
Firestore owner/deletion rules remain required for server enforcement.

Account deletion suspends Journal reconciliation before cloud erasure. Separate attempt tokens
prevent a duplicate deletion attempt from resuming an already-running one. A failed cloud wipe
can resume reconciliation. A confirmed cloud wipe followed by an unfinished identity deletion
keeps Journal sync paused for that process, with an explanatory Journal message. Successful
erasure removes the original account's local journal and releases its pause without requesting
another upload. This pause is not a persisted whole-account deletion workflow; relaunch and the
legacy data-erased/recent-login path still require live deletion acceptance. Other in-flight
legacy backup behavior is outside this coordinator's cancellation guarantee.

The Journal toolbar exposes cloud status and a manual retry action. Local saving does not wait
for cloud success. Offline/permission/integrity failures keep the outbox and report a waiting
state, without logging the journal text. Existing usage/diagnostics settings remain unchanged.

## Android changes found during the shared audit

The first full shared test run found real drift in current Android, rather than a failure in the
new Journal policy. Updated shared Home recommendations now use each topic's newer question
pool/rotation, preserving the portable Java-compatible shuffle and the Swift-safe `you` enum
name. Added `ReadableSky` to the full Explore library. Review eligibility now matches Android's
one-day initial delay; the sixty-day gap, lifetime cap and supported engagement-only triggers
remain. Native StoreKit review presentation is still owned by iOS. No Android production source
was edited by this continuation; shared sources/tests and their generated framework changed.

## Verification

- Shared JVM suite: 98 tests, zero failures/errors/skips. Journal publication/replay and Unicode
  boundary tests compare Android's actual helper. Existing question, Explore-content, engagement
  and other domain checks also pass. Log: `/tmp/orbitara-journal-shared-verified-tests.log`.
- Rebuilt the device/simulator Kotlin framework and content fingerprint successfully:
  `/tmp/orbitara-journal-shared-verified-build.log`.
- `bash scripts/check-journal-sync.sh` passed against the real native store/coordinator with fake
  transport and temporary files: immutable retry IDs, atomic local failure, exact acknowledgements,
  draft exclusion, legacy migration, pagination/checkpoints, integrity/date failures, late local
  edits, cancelled A → B → A and orphan recovery. The actual backend decoder/hash/chunk functions
  accept native Unicode and a page larger than the older 700,000-byte backup limit.
- `bash scripts/check-journal-drafts.sh` passed, including version-one envelope upgrade, draft
  recovery, failures, conflict copies, account/logout/deletion isolation and legacy migration.
- `bash scripts/check-engagement.sh` passed using the regenerated actual shared rule fixtures.
- The backend's actual `journalService.test.js` suite passed nine tests with its fake database.
- Generic app/widget SDK builds passed through the shared-policy/native adapter integration.
  The final deletion-pause build also passed (`BUILD SUCCEEDED`):
  `/tmp/orbitara-journal-cloud-release-check-build.log`.

Native logs: `/tmp/orbitara-journal-cloud-verified-checks.log`,
`/tmp/orbitara-journal-cloud-final-draft-checks.log`,
`/tmp/orbitara-journal-shared-engagement-checks.log`,
`/tmp/orbitara-journal-backend-checks.log`, `/tmp/orbitara-journal-cloud-policy-build.log`.

## Remaining acceptance

No live Firebase calls, writes, accounts, notifications, journal/share/Photos operations, review
prompt, payment, trial, emulator, domain change, automation, commit or deployment was used.
Current journal Firestore rules/server support were inspected locally, not verified as deployed.
If those rules are unavailable in the running project, operations stay queued for retry.

Using dedicated accounts/devices, verify Android ↔ iOS create/edit/delete, offline save and
reconnect, logout/relogin/another account, interruptions during chunk upload/publication, tied
timestamps, large writing, local drafts during cloud edits/deletion and legacy recovery. Check
the native cloud-status and saved-page navigation with large text/VoiceOver. Verify pending
account deletion, duplicate attempts, recent-login failure, relaunch and successful erasure.
Validate runtime performance, Firestore permissions and actual delivery of both client versions.
The backend's earlier auth-deletion receipt and Apple-alert source changes remain separate
release work. These checks do not complete the app's broader device/store/accessibility acceptance,
and no broad acceptance boxes were ticked from builds or mock checks.
