# Ask: specific-person continuation — 6 November 2026

## Behavior and native flow

Compared Android's active `AskScreen.submitQuestion`, `openLove`, person-save continuation and
the shared `AskQuestionBank.isAboutSpecificPerson` classifier. General love questions such as
“When will I get married?” continue using the reader's chart. Partner/Compatibility categories
and questions classified as specific-person questions require a saved person.

The native model owns the gate for all submission paths: typed text, bank/library choices,
suggestions, follow-ups, Surprise me, voice text and routed prefills. A person cached for the
current account lets the question proceed. Otherwise Ask reads this account's saved person
first. An existing server person resumes without an editor. Confirmed absence opens the native
person editor with the held question and “Save and ask”.

Failed lookup stays separate from confirmed absence: Ask offers retry or returning to the
draft. No Ask request, history turn or Ask started/completed measurement is created while
details are missing. Saving resumes exactly once; canceling retains the draft. The held
intent retains language/depth while current profile/Pro eligibility is rechecked and person
facts are built after saving. Deep reading resets after one sent question and on leaving Ask.

Library, voice and person inputs share one native sheet presentation. Person presentation
waits for the prior sheet's dismissal callback. Editor results carry their creation session
and request ID; an older sheet cannot resume/cancel a newer intent. Backgrounding or leaving
Ask cancels preparation and preserves the draft. No new recurring job or transition timer.

## Session boundaries

Drafts, histories, notices and completed-reading receipts hide when the profile session lease
changes. Paid requests retain their lease across token lookup, send, response and retry.
A/B/A invalidates the old receipt even when the UID returns to the same value. Paid retries
keep the exact request ID/body for backend idempotency. Voice/library sheets capture their
own session and reject stale handoffs.

These are native model/publication guards. Tools did not exercise real Firebase provider
transitions, token issuance or live delivery. Coherence between the SDK identity/token and
the separately published app snapshot remains an explicit backend-boundary verification item;
host UID-switch fixtures alone do not prove that SDK boundary. The subsequent
[backend session pass](ios-backend-session-2026-11-06.md) adds separate SDK/publication proof
checks and intercepted sender evidence; real provider acceptance remains open.

## Verification

- `bash scripts/check-ask-model.sh` passed production model/answer code with fake account,
  profile-session, person-access and backend boundaries: unchanged paid retries, duplicate
  sends, single-question depth, solo love, lookup/hold/resume without premature metering,
  failed lookup/retry, cancellation/replacement, wrong editor IDs, profile changes during
  lookup/editor, revoked Pro access, A/B/A responses, hidden old drafts/history/notices,
  allowance gates and bounded topic histories. Log: `/tmp/orbitara-ask-person-accepted-checks.log`.
- An added profile-change fixture initially overlapped a previous held continuation. Its
  ordering was corrected; fixtures now require no leftover continuations before reset.
- `bash scripts/check-voice.sh` passed injected permission, transcript, review-only handoff,
  cancellation, stale callback, interruption and duration checks. No microphone or OS permission
  used. Log: `/tmp/orbitara-ask-person-voice-checks.log`.
- Shared JVM suite passed **124 tests**, zero failures/errors/skips. The new classifier test
  compares 14 specific/solo cases with Android's actual compiled question-bank function.
  Log: `/tmp/orbitara-ask-person-shared-tests.log`.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0) in
  `/tmp/orbitara-ask-person-final-sdk-build.log`. An initial Section header/footer overload error
  was corrected. Existing Separator asset-name and Firebase token deprecation warnings remain.
  Bundled/source shared revision matched:
  `63530b233013fe0fc862f9e781ecc181c9648ba5e4e2cfb92aebcb17dec24942`.

## Manual acceptance

Check every submission source with solo and specific-person questions. Verify server-existing,
confirmed-none and offline/failed lookup; save/cancel/validation/change-limit/purchase paths;
library → editor dismissal; voice → draft → editor; swipe dismissal; keyboard focus;
tab/background changes; and A/B/A switching. Confirm no question is spent before details are
ready and retry retains one paid request ID. Review both themes, large text, VoiceOver and the
held-question preview. Test real Firebase callback/token ordering with dedicated accounts.
Native sheet lifecycle and live-provider acceptance remain unproven by host fixtures/builds.

No emulator, real account, live API, production preferences/journal, cloud write, analytics,
microphone, purchase, notification, domain, deployment or recurring automation was used by
verification tools. No acceptance box is ticked from these checks alone.
